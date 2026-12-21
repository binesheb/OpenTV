# Roadmap
- P0: Build and run parser tests; install APK on physical Android; verify authorized HLS playback, failure recovery, persistence and rapid channel switching.
- P0: Review stream authorization, network security, dependency vulnerabilities and release signing. Verify platform configuration and privacy disclosures.
- P1: Add category filters, logos, EPG and alternate stream matching; test malformed data and offline recovery.
- P1: Android TV D-pad focus, landscape and remote control; PiP and Chromecast.
- P2: iOS build, signing and physical device testing.
- Release gate: passing CI, signed package, documented device tests and no unresolved critical security issues. All gates currently OPEN.

## Cross-platform expansion
Android build #2 passed CI; user reports it works on device (detailed playback and security gates remain open).
- P0: Preserve Android regression coverage; stable signing and versioned release artifacts.
- P1: iOS and iPadOS, macOS and web: build CI, platform playback compatibility, adaptive layout, keyboard navigation, HTTPS/CORS handling, lifecycle and accessibility tests. Apple signing and provisioning required for distribution.
- P1: Windows and Linux: evaluate a maintained desktop playback backend (media_kit or equivalent), package native runtime dependencies, test HLS, keyboard, resize and sleep/resume; produce installer and AppImage/DEB.
- P1: Android TV, Google TV and Fire TV: launcher metadata, D-pad focus, back navigation, no touch dependency, ten-foot UI, physical remote tests.
- P2: Apple TV native tvOS client; Samsung Tizen and LG webOS clients using shared catalogue contract. Verify SDK, device compatibility and store requirements separately.
- Each target remains OPEN until CI, installable artifact, signature checks where applicable, and physical-device playback evidence pass. Track platform-specific codec, DRM, CORS and authorized-stream restrictions; never bypass them.

## PRD traceability
Canonical requirements: [OpenTV PRD](PRD.md). M0: rebrand display name while preserving application ID; repository rename pending. M1: TV-02, TV-04, TV-05, TV-06. M2: TV-01, TV-03, TV-08, TV-10, TV-11. M3: TV-09. M4: TV-07, TV-12–TV-16. M5: native TV clients. M6: security and release gates. All milestones remain open pending verification.

## PRD 1.1 competitive expansion
TV-17/18: playlist and track controls; TV-19/20/21: programme overlay, authorized connectors and catch-up; TV-22/23: DVR and multiview; TV-24/25: playback tuning and health; TV-26/27/28: profiles, integrations and appliance mode. All OPEN. Every change must update affected README, PRD, roadmap, troubleshooting, release guidelines and security guidance as applicable; record evidence and residual risk. See [release guidelines](RELEASE-GUIDELINES.md).

## Security verification — 2026-12-21
- SEC-01 (medium): public playlist parser accepted URL userinfo, which could expose credentials through cached playlist or preferences. Reject userinfo in parsed channels (f5fb242); regression test e2ed2d1. Status VERIFIED for parser regression only: Android job 156413141152 and iOS/web/macOS jobs 156413141697, 156413142060, 156413142194 passed on 0b37987. Raw catalogue cache, query tokens, redirects and logo URLs still require review; this fix does not establish stream authorization.
- Baseline 03f5ff0: Android run 50666531119 and cross-platform run 50666531167 succeeded; APK artifact 17382922131 unexpired. Signature, independent archive verification and physical-device tests remain OPEN.

- 2026-12-21: Android run 50689474697 produced app-release.apk (51.4 MB), artifact 17392156293, archive digest sha256:3b70919caf486772dcfa609f945d14e0fab52915efdc6a5a476bf3053bbe1f41 matches upload log and metadata. Independent byte and signature verification remain OPEN; no new device evidence.

- 2026-12-21: independently rechecked extracted APK (51,364,662 bytes), SHA-256 9dbd0ab30a214b3851f5e65dfb600c1894ffef06226515467e998671800036b9; ZIP integrity passed. SIGN-01: Android CI now requires SDK apksigner verify and prints certificate and APK digest before upload (4698c50). IMPLEMENTED, pending CI; production key identity and device installation remain OPEN. CI-01: Node 20 deprecation confirmed in job 156413141152; upgrade actions after compatibility review. SEC-02: lib/main.dart caches raw playlist response and persists stream URLs as favorites/last; HTTPS logo check alone does not validate userinfo or redirects. OPEN: sanitize persisted data and validate network boundaries with regression tests; authorization provenance remains separate.

- 2026-12-21: CI-02 (high, release blocker): runs 50715420259 and 50715420291 on 4698c50 failed across Android, iOS, macOS and web. All four job step lists empty; log retrieval returned 404 BlobNotFound. Root cause UNKNOWN; inspect run annotations, runner availability and Actions account limits before changing code or retrying. Acceptance: jobs execute with accessible logs and pass; Android signature step succeeds and artifact is uploaded. SIGN-01 remains unverified. Existing artifact 17392156293 predates signing gate. No duplicate build requested.

- REL-01 (2026-12-21, high): first private Android preview v0.1.0 planned from source 0b37987878d27f78a4a7213d9c1a661ed4c4a250 / artifact 17392156293. Release workflow commit c67ed157fb708c59c5cd24514aaa622d3f7e0add checks exact archive and APK checksums, signature and source provenance, refuses overwrite, and publishes a prerelease with APK, checksum and certificate report. Run 50758048718 / job 156630329581 failed with no steps and logs 404 BlobNotFound; Android and cross-platform runs on this commit also failed. Status BLOCKED by CI-02; publication and signature gate not verified. Acceptance: workflow succeeds, release tag points at artifact source commit, APK and checksum/signature reports attached, and release is visible in private repository. Do not claim release published or bypass signing checks. No manual retry until CI is restored.


### UPD-01 — In-app Android updates (IMPLEMENTED IN SOURCE; VERIFICATION OPEN)
- Check official binesheb/OpenTV GitHub Releases on startup and periodically, with opt-out and manual check; support preview channel explicitly.
- Compare installed version/build with release metadata; reject downgrades and unrelated assets. Display release notes and download progress/cancel.
- Download APK directly over HTTPS to private temporary storage; require published SHA-256 and validate APK package, version and signing certificate against installed application before invoking Android package installer via content URI. Never silently install or request broad storage access.
- Release signing continuity is a blocker: v0.1.0 uses a debug certificate; establish a persistent protected release key and migration plan. Do not promise in-place upgrades from incompatible signatures.
- Acceptance: tests for version ordering, malformed metadata, checksum mismatch, wrong signer/package, network failure, cancellation and successful installation on Android; CI APK verification and device upgrade test required. Source implementation: Android-only update controller, foreground/startup checks, preview filter, bounded metadata/download, checksum, package/version/signer verification, cancellation and consent-driven installer. Metadata unit tests added; native verification and device upgrade test remain OPEN. Release version candidate 0.2.0+2; no APK publication claimed. SIGN-02: persistent signing secrets and verification of release fingerprint required; debug artifacts are for internal testing only. CI-02 still requires successful jobs and retrievable logs.

- REL-01 follow-up: GitHub release API confirms v0.1.0 published with APK size 51,364,662 and SHA-256 9dbd0ab30a214b3851f5e65dfb600c1894ffef06226515467e998671800036b9. This verifies the published asset digest, not a controlled physical-device test. v0.2.0 release remains blocked until signing, CI, and device gates pass.

- 2026-12-21 — UPD-01 CI verification: initial Android run 50766745512 failed one nullable asset fixture test (5 passed); fixed in 595f8416718b159b7a89ddbb630068c8827d0b1f. Android run 50767020989/job 156660153145 succeeded with all six Flutter tests, compilation and apksigner v2 verification, uploaded artifact 17422982796. Archive SHA-256 0d58a3db3cf3111924b97aa0a6ee8d518bee54582e02c5b979b94598781ad7b3; APK SHA-256 3b82d7340995f377fbb6e686cbc0b4f884ffff21304d5f2fd69be9564687e87e. Debug certificate e409308c8387c42d0856f0ab4e21941a03e247d38c30967a9f1a1741921f0854 differs from v0.1.0; test only, no in-place upgrade. CI-02 resolved for Android (steps/logs accessible and successful). SIGN-02 remains BLOCKED: secrets and pinned fingerprint absent. Current apksigner 37 outputs 'V2 Signer' rather than older 'Signer #1' format; both signing workflows now support both formats, reject debug DNs and require one signer. Publication and actual device upgrade remain OPEN. iOS unsigned and web candidate builds passed; macOS still pending at observation.
- Independent local artifact verification: downloaded ZIP sha256 and APK sha256 matched runner/log and artifact metadata; ZIP and APK ZIP integrity passed, APK size 52,381,274 bytes. No physical-device verification. Android candidate download: https://github.com/binesheb/OpenTV/actions/runs/50767020989/artifacts/17422982796 (test only).
