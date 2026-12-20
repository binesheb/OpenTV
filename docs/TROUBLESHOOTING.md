# Troubleshooting
- APK missing: open GitHub Actions, select a successful Android run, download artifact ZIP and extract app-release.apk. Private repository requires login.
- Installation fails: check Android compatibility, available storage and signing identity. Do not uninstall without backing up preferences.
- No channels: check connectivity, refresh catalogue and verify source availability. Cached catalogue may be stale.
- Stream fails: retry or select another authorized channel. Codec, regional rights and source outages may prevent playback.
- Web playback: browser codec and CORS restrictions apply; do not bypass them.
- macOS: extract bundle preserving permissions; verify signing before distribution. Do not disable system security.
- iOS: unsigned CI bundle cannot be installed normally; use properly signed provisioning/TestFlight.
- Windows/Linux: support pending verified builds.
- Report: platform, OS, app version, build ID, reproduction steps and redacted error. Never include credentials or private stream URLs.
