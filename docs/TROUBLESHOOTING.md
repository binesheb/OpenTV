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

- Updates: Android player top-right update icon → Check now. Preview releases can be included/excluded. No compatible update means no newer published canonical APK with a GitHub SHA-256 digest was found. GitHub rate limits or network failures can cause checks to fail; retry later.
- Download error: check network/storage and retry. Checksum, package, version or signature mismatch blocks installation; do not bypass verification.
- Android installation prompts: allow installs from OpenTV only if you trust the verified release, then return and tap Install. Android always requires confirmation. An old debug-signed build cannot upgrade to a different certificate; a one-time clean install may erase favorites and settings. Do not uninstall until ready to migrate.
