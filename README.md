# OpenTV
Flutter live television client using IPTV-org public playlists. Use only authorized streams. No content is hosted or retransmitted.

Build: `bash bootstrap.sh` with Flutter and Android SDK installed. Prototype; compilation and device verification pending.

## Documentation
- [Product requirements](docs/PRD.md)
- [Implementation roadmap](docs/IMPLEMENTATION-ROADMAP.md)
- [Contributing](CONTRIBUTING.md)
- [Troubleshooting](docs/TROUBLESHOOTING.md)
- [Release guidelines](docs/RELEASE-GUIDELINES.md)
- [Security policy](SECURITY.md)

Android baseline user-confirmed; iOS unsigned, macOS and web compilation verified for initial builds only. Desktop and native TV targets pending. Download test artifacts from Actions; production release gates remain open.

## Android releases and updates
The first published APK is on [GitHub Releases](https://github.com/binesheb/OpenTV/releases). The v0.2.0 candidate adds an Android-only update control (top-right of the player). It checks at startup and daily while running, alerts when a newer eligible release exists, and offers a manual check, preview opt-in/out, direct APK download, cancellation, and Android installer confirmation. See the roadmap for verification status. Updates require a GitHub SHA-256 asset digest, a strictly newer version/build, and the same package and signing certificate. The first debug-signed installation may require a one-time clean install when migrating to a persistent release key; preserve settings before removing the old app. No updater is enabled on web, iOS or desktop.
