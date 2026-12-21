#!/usr/bin/env python3
"""Owner-only recovery if the verified Android publication job hits HTTP 403.

Uses the exact verified CI APK; no rebuilding, no private key access, no overwrite.
Run from a trusted terminal with GitHub CLI authenticated as the repository owner.
"""
import argparse
import hashlib
import io
import json
from pathlib import Path
import re
import subprocess
import tempfile
import zipfile

REPO = "binesheb/OpenTV"
PIN = "OPENTV_SIGNER_SHA256"


def gh(*args):
    return subprocess.check_output(["gh", *args], stderr=subprocess.DEVNULL)


def api(path):
    return json.loads(gh("api", path))


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--run-id", required=True, type=int)
    p.add_argument("--publish-job", required=True, type=int)
    p.add_argument("--confirm-device-tested", action="store_true")
    args = p.parse_args()
    require(args.confirm_device_tested, "Only continue after actual device testing.")
    require(api("user")["login"].lower() == "binesheb", "Authenticate gh as binesheb.")
    root = f"repos/{REPO}"
    require(api(root)["permissions"]["admin"], "Repository admin access required.")
    run = api(f"{root}/actions/runs/{args.run_id}")
    require(run["conclusion"] == "success" and run["head_branch"] == "main"
            and run["path"] == ".github/workflows/android.yml", "Build run is not eligible.")
    job = api(f"{root}/actions/jobs/{args.publish_job}")
    pub = api(f"{root}/actions/runs/{job['run_id']}")
    require(job["name"] == "publish" and job["conclusion"] == "failure"
            and pub["head_branch"] == "main" and pub["path"] == ".github/workflows/android-release.yml",
            "Not an eligible failed publication job.")
    log = gh("api", f"{root}/actions/jobs/{args.publish_job}/logs").decode("utf-8", errors="replace")
    log = re.sub(r"\x1b\[[0-9;]*m", "", log)
    # Remove GitHub log timestamps; exact output lines, not echoed shell commands.
    lines = [re.sub(r"^\d{4}-\d{2}-\d{2}T\S+Z\s*", "", ln).strip() for ln in log.splitlines()]
    require(f"RUN_ID: {args.run_id}" in lines and "PRERELEASE: false" in lines
            and "artifact.zip: OK" in lines and "Verifies" in lines
            and "Verified using v2 scheme (APK Signature Scheme v2): true" in lines
            and "Number of signers: 1" in lines
            and any(ln.startswith("HTTP 403: Resource not accessible by integration") for ln in lines),
            "Publication log does not prove the expected verification and permission failure.")
    expected = json.loads(gh("variable", "list", "--repo", REPO, "--json", "name,value"))
    pin = next((x["value"].lower().replace(":", "") for x in expected if x["name"] == PIN), "")
    require(re.fullmatch(r"[0-9a-f]{64}", pin) is not None, "Missing signing pin.")
    signer = [ln for ln in lines if ln.startswith("V2 Signer: certificate SHA-256 digest: ")
              or re.match(r"^Signer #\d+ certificate SHA-256 digest: ", ln)]
    require(len(set(signer)) == 1 and signer[0].endswith(pin), "Certificate pin mismatch.")
    source = run["head_sha"]
    require(re.fullmatch(r"[0-9a-f]{40}", source) is not None, "Invalid source commit.")
    import base64
    spec = base64.b64decode(api(f"{root}/contents/pubspec.yaml?ref={source}")["content"]).decode()
    match = re.search(r"^version: (\d+\.\d+\.\d+)\+(\d+)$", spec, re.M)
    require(match is not None, "Invalid source version.")
    version, build = match.groups()
    tag = f"v{version}"
    package = [ln for ln in lines if ln.startswith("package: name=")]
    require(len(package) == 1 and
            f"name='tech.bnsh.bnsh_tv' versionCode='{build}' versionName='{version}'" in package[0],
            "Package identity/version mismatch.")
    require(not api(f"{root}/git/matching-refs/tags/{tag}"), "Tag exists; refusing to overwrite.")
    artifacts = api(f"{root}/actions/runs/{args.run_id}/artifacts")["artifacts"]
    candidates = [a for a in artifacts if a["name"] == "bnsh-tv-apk" and not a["expired"]]
    require(len(candidates) == 1, "Expected exactly one APK artifact.")
    a = candidates[0]
    raw = gh("api", f"{root}/actions/artifacts/{a['id']}/zip")
    require("sha256:" + digest(raw) == a["digest"], "Archive digest mismatch.")
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        require(z.namelist().count("app-release.apk") == 1 and z.testzip() is None, "Invalid archive.")
        apk = z.read("app-release.apk")
    require(0 < len(apk) <= 300 * 1024 * 1024, "Invalid APK size.")
    with tempfile.TemporaryDirectory(prefix="opentv-release-") as tmp:
        out = Path(tmp)
        apkfile = out / f"OpenTV-Android-{tag}.apk"
        apkfile.write_bytes(apk)
        (out / "SHA256SUMS.txt").write_text(f"{digest(apk)}  {apkfile.name}\n")
        # Preserve the verified signer output, including its verification source.
        report = [ln for ln in lines if ln == "Verifies" or ln.startswith("Verified using ")
                  or ln.startswith("Verified for ") or ln == "Number of signers: 1"
                  or ln.startswith("V2 Signer:") or re.match(r"^Signer #\d+ ", ln)]
        (out / "APK-SIGNATURE.txt").write_text("\n".join(report) + "\n")
        (out / "APK-PACKAGE.txt").write_text(package[0] + "\n")
        notes = (f"Android release {tag}\n\nSource: {source}. Android workflow run: {args.run_id}. "
                 f"APK signature and package verified in publication job {args.publish_job}; "
                 "owner confirmed device testing. The original workflow received HTTP 403 at publication; "
                 "published using owner CLI after validating the original artifact digest. "
                 "Use authorized streams only. Earlier debug-signed versions may require a clean install.\n")
        (out / "RELEASE-NOTES.md").write_text(notes)
        print(f"Verified {tag} build {build}, APK SHA-256 {digest(apk)}", flush=True)
        subprocess.run(["gh", "release", "create", tag, str(apkfile),
                        str(out / "SHA256SUMS.txt"), str(out / "APK-SIGNATURE.txt"),
                        str(out / "APK-PACKAGE.txt"), "--repo", REPO, "--target", source,
                        "--title", f"OpenTV {tag} — Android", "--notes-file", str(out / "RELEASE-NOTES.md"),
                        "--latest"], check=True)
        subprocess.run(["gh", "release", "view", tag, "--repo", REPO, "--json",
                        "url,isPrerelease,assets"], check=True)


if __name__ == "__main__":
    main()
