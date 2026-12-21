#!/usr/bin/env python3
"""Provision OpenTV signing from the repository owner's trusted computer.

Requires Python 3, a JDK (keytool on PATH) and an authenticated GitHub CLI.
Never commits credentials or prints secret values. Keep the encrypted keystore
and its password in separate secure backups. Run interactively, not in CI.
"""
import base64
import getpass
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

REPO = "binesheb/OpenTV"
ALIAS = "opentv-release"
PIN = "OPENTV_SIGNER_SHA256"
SECRET_NAMES = {
    "OPENTV_KEYSTORE_BASE64", "OPENTV_KEYSTORE_PASSWORD",
    "OPENTV_KEY_ALIAS", "OPENTV_KEY_PASSWORD",
}
DEFAULT_KEY = Path.home() / ".opentv-signing" / "opentv-release.p12"


def run(args, *, data=None, env=None):
    result = subprocess.run(args, input=data, capture_output=True, env=env, check=False)
    if result.returncode:
        # Errors from external tools can include sensitive inputs. Never echo them.
        raise RuntimeError(f"{args[0]} operation failed. Check authorization or configuration; no secret output shown.")
    return result.stdout


def gh(*args, data=None):
    # Do not let optional verbose CLI debugging expose request bodies.
    env = dict(os.environ)
    env.pop("GH_DEBUG", None)
    env["GH_PROMPT_DISABLED"] = "1"
    env["GH_HOST"] = "github.com"
    return run(["gh", *args], data=data, env=env)


def remote_state():
    variables = json.loads(gh("variable", "list", "--repo", REPO, "--json", "name,value"))
    secrets = json.loads(gh("secret", "list", "--app", "actions", "--repo", REPO, "--json", "name"))
    values = {v["name"]: v["value"] for v in variables}
    return values.get(PIN), {s["name"] for s in secrets} & SECRET_NAMES


def normalize_pin(value):
    if value is None:
        return None
    value = value.replace(":", "").strip().lower()
    if not re.fullmatch(r"[0-9a-f]{64}", value):
        raise RuntimeError("Existing signing fingerprint is malformed; refusing to change it.")
    return value


def key_password():
    password = getpass.getpass("Keystore password (use a password manager, at least 24 characters): ")
    if len(password) < 24 or any(c.isspace() for c in password):
        raise RuntimeError("Password must contain at least 24 characters and no whitespace.")
    return password


def public_cert(key, password):
    env = dict(os.environ, OPENTV_LOCAL_KEY_PASSWORD=password)
    return run(["keytool", "-exportcert", "-alias", ALIAS, "-keystore", str(key),
                "-storetype", "PKCS12", "-storepass:env", "OPENTV_LOCAL_KEY_PASSWORD"], env=env)


def generate(key, password):
    if key.exists() or key.is_symlink():
        raise RuntimeError("Refusing to overwrite an existing keystore.")
    key.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    if os.name != "nt":
        key.parent.chmod(0o700)
    old_umask = os.umask(0o077)
    try:
        env = dict(os.environ, OPENTV_LOCAL_KEY_PASSWORD=password)
        run(["keytool", "-genkeypair", "-alias", ALIAS, "-keyalg", "RSA",
             "-keysize", "3072", "-sigalg", "SHA256withRSA", "-validity", "10000",
             "-dname", "CN=OpenTV Release, O=OpenTV", "-storetype", "PKCS12",
             "-keystore", str(key), "-storepass:env", "OPENTV_LOCAL_KEY_PASSWORD",
             "-keypass:env", "OPENTV_LOCAL_KEY_PASSWORD"], env=env)
        if os.name != "nt":
            key.chmod(0o600)
    finally:
        os.umask(old_umask)


def main():
    if not sys.stdin.isatty():
        raise RuntimeError("Run interactively in your own terminal, not in a redirected or recorded session.")
    for exe in ("gh", "keytool"):
        if not shutil.which(exe):
            raise RuntimeError(f"{exe} is missing from PATH.")
    login = gh("api", "user", "--jq", ".login").decode().strip()
    if login.lower() != "binesheb":
        raise RuntimeError("Authenticate GitHub CLI as binesheb before proceeding.")
    admin = gh("api", f"repos/{REPO}", "--jq", ".permissions.admin").decode().strip()
    if admin != "true":
        raise RuntimeError("Repository admin permission is required for signing setup.")
    pinned, existing = remote_state()
    pinned = normalize_pin(pinned)
    key = DEFAULT_KEY
    if key.is_symlink() or key.parent.is_symlink():
        raise RuntimeError("Refusing symlinked signing storage.")
    if not key.exists() and (pinned or existing):
        raise RuntimeError("Remote signing setup already exists. Restore the original keystore at the local path; never rotate the key automatically.")
    if existing and not pinned:
        raise RuntimeError("Unpinned remote signing secrets already exist. Inspect those credentials before changing them.")
    print(f"Local encrypted keystore: {key}")
    password = key_password()
    if not key.exists():
        if getpass.getpass("Confirm the password: ") != password:
            raise RuntimeError("Passwords did not match.")
        generate(key, password)
    cert = public_cert(key, password)
    fingerprint = hashlib.sha256(cert).hexdigest()
    if pinned and pinned != fingerprint:
        raise RuntimeError("Local certificate differs from the existing repository pin. No remote secrets were changed.")
    if not cert or key.stat().st_size > 30_000:
        raise RuntimeError("Unexpected keystore size or missing certificate.")
    print("Public certificate SHA-256:", fingerprint)
    print("Back up the encrypted keystore offline and save its password separately in your password manager.")
    if input("Type BACKED UP to confirm the backups are safe: ").strip() != "BACKED UP":
        raise RuntimeError("Stopped before changing GitHub. Keep this local keystore for the next attempt.")
    # Recheck just before mutation; reject unexpected identities or unpinned credentials.
    remote_pin, remote_secrets = remote_state()
    if normalize_pin(remote_pin) != pinned or remote_secrets != existing:
        raise RuntimeError("Remote signing configuration changed during setup; stop and inspect.")
    if not pinned:
        gh("variable", "set", PIN, "--repo", REPO, data=fingerprint.encode())
    payloads = {
        "OPENTV_KEYSTORE_BASE64": base64.b64encode(key.read_bytes()),
        "OPENTV_KEYSTORE_PASSWORD": password.encode(),
        "OPENTV_KEY_ALIAS": ALIAS.encode(),
        "OPENTV_KEY_PASSWORD": password.encode(),
    }
    for name, value in payloads.items():
        gh("secret", "set", name, "--app", "actions", "--repo", REPO, data=value)
        print(f"Configured {name}")
    del password, payloads
    verified_pin, configured = remote_state()
    if normalize_pin(verified_pin) != fingerprint or configured != SECRET_NAMES:
        raise RuntimeError("Remote signing configuration was not verified; do not build.")
    print("Signing secret names and certificate pin verified. Secret contents are not readable from GitHub.")
    if input("Type BUILD to dispatch one signed Android build on main (or Enter to stop): ").strip() != "BUILD":
        return
    jobs = json.loads(gh("run", "list", "--repo", REPO, "--workflow", "android.yml",
                         "--branch", "main", "--limit", "30", "--json",
                         "status,databaseId,conclusion,headSha"))
    if any(j["status"] != "completed" for j in jobs):
        raise RuntimeError("An Android build is already active; no duplicate was dispatched.")
    gh("workflow", "run", "android.yml", "--repo", REPO, "--ref", "main")
    print(f"Signed build requested: https://github.com/{REPO}/actions")
    print("Do not publish before signature verification and actual device tests.")


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, OSError, ValueError, KeyboardInterrupt, EOFError) as exc:
        # Never display arbitrary exception values potentially containing secrets.
        print(str(exc) if isinstance(exc, RuntimeError) else "Setup stopped. Check local configuration.", file=sys.stderr)
        sys.exit(1)
