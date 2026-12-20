# OpenTV — Product Requirements Document
Version 1.0.0 | Product owner: BNSH Technologies | Status: approved name, proposed technical requirements
## Vision
One television experience across every screen. Free local-first player for authorized public and user-provided streams. No mandatory account, advertising or telemetry. No retransmission, DRM bypass or geographic restriction circumvention. Public availability does not establish authorization.
## Platform scope
P0 Android phone/tablet; P1 Android TV, Google TV, Fire TV, iOS/iPadOS, macOS, Windows, Linux and web/PWA; P2 native tvOS, Samsung Tizen and LG webOS. Maintain a platform capability matrix; unsupported features must be clearly disclosed.
## Functional requirements
| ID | Requirement | Acceptance criteria |
|---|---|---|
| TV-01 | First launch and catalogue | Select country/language, browse and tune without account; clear rights notice |
| TV-02 | Playlist ingestion | Import authorized M3U/M3U8 via URL/file; validate schemes, size, malformed entries; cache last good catalogue |
| TV-03 | Search and discovery | Search name/group/language; filters compose; empty and loading states |
| TV-04 | Playback | HLS and supported native formats; play/pause, mute, aspect ratio, fullscreen, channel up/down; no stale playback on rapid switching |
| TV-05 | Channel identity | Stable IDs, logos, channel numbers, duplicate detection; preserve user preferences across refresh |
| TV-06 | Recovery | Bounded retries and verified alternate streams for same channel; cancel on navigation; explain failure |
| TV-07 | EPG | XMLTV ingestion, timezone-aware now/next and grid; missing data clearly labeled |
| TV-08 | Personalization | Favorites, recent channels, last channel, local preferences, export/import |
| TV-09 | TV experience | D-pad focus, select/back, numeric tuning, ten-foot layout; all core flows without touch |
| TV-10 | Desktop | Resizable sidebar/player, keyboard shortcuts, fullscreen, multi-DPI support |
| TV-11 | Mobile | Portrait/landscape, lifecycle recovery, PiP where supported |
| TV-12 | Casting | Chromecast/AirPlay where supported; authorized content only; disclose compatibility |
| TV-13 | Accessibility | Screen reader labels, visible focus, scalable text, contrast and reduced motion |
| TV-14 | Parental controls | Optional local PIN and channel restrictions; no claim of tamper-proof enforcement |
| TV-15 | Diagnostics | Redacted error codes, codec/network status and user-controlled export |
| TV-16 | Reminders | Optional local programme notifications with permission and timezone handling |
## Architecture
Shared Flutter presentation/domain/catalogue layers; repository interfaces for local storage and source ingestion; playback adapter interface for native/web/desktop backends; native TV clients where Flutter is unsupported. Versioned catalogue contract and capability registry. Avoid forced backend service; optional sync requires separate consent and threat model. Evaluate maintained desktop playback libraries and licensing before adoption.
## Security and privacy
HTTPS preferred; explicit warnings for insecure user sources; bounded downloads, parsing and retries; reject unsafe schemes and XML external entities; protect secrets in platform storage; redact credentials and URLs from diagnostics. No analytics by default. Dependency audit, SBOM, license inventory, signed releases, least-privilege CI and reproducible build inputs. Document CORS, codec, DRM and region limitations without bypassing them.
## UX
Mobile touch-first; desktop sidebar and player; TV remote-first; web responsive. Consistent OpenTV design tokens, dark/light accessibility, loading/error/offline states. Preserve existing Android application ID and signing identity for upgrades.
## Performance targets (measure on documented reference devices)
Cold launch <=3 seconds to usable cached UI; cached search p95 <=150 ms for 10k channels; playback start p95 <=5 seconds on controlled healthy HLS fixtures; bounded memory during 100 channel switches; 60-minute playback soak without crash. Network-dependent live streams measured separately, not guaranteed.
## Testing and release
Unit tests for parsers, identity, EPG, retries and persistence; widget tests for navigation and accessibility; integration tests using authorized deterministic fixtures; physical device tests for playback, remote, lifecycle and installation. CI matrix per platform; versioned APK/AAB, signed IPA/TestFlight, DMG, Windows installer, AppImage/DEB, web bundle and TV packages as applicable. Publish checksums, SBOM, release notes, rollback instructions and known limitations. No production release with unresolved critical security findings or missing required signing/device evidence.
## Milestones
M0 preserve Android baseline and rebrand; M1 shared playback/catalogue architecture and regression suite; M2 mobile/desktop/web builds and adaptive UI; M3 TV remote experience; M4 EPG/recovery/casting/accessibility; M5 native TV clients; M6 security and distribution readiness. Each milestone requires linked roadmap issues, owner if known, acceptance evidence and residual risk.
## Governance
Canonical implementation roadmap: docs/IMPLEMENTATION-ROADMAP.md. Track stable requirement IDs, issue severity, evidence, remediation, dependencies, status, verification and reviewer/date. Commit directly to main per owner preference. Never mark a platform ready based solely on CI. Preserve Android user-confirmed baseline. Naming conflict: OpenTV is used by existing television products; obtain trademark clearance before public distribution. Select open-source license after dependency and ownership review. Repository rename and automation migration require coordinated execution.
