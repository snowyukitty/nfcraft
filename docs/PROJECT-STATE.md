# nfcraft — current project state

Updated: 2026-12-27 (Asia/Tokyo). Desktop version: **0.2.2**; Android version: **0.7.0**. Treat this file as the index for the next agent, not as evidence in place of test logs.

## iPhone app — 2026-12-27

`ios/` now holds a complete iPhone app beside the core: Core NFC reader, all
screens, labels, three languages. See [ios/README](../ios/README.md) and the
[session report](../reports/2026-12-27-ios-app/REPORT.md).

- `simulated`: core tests, a release build for iPhone without signing, and visits
  through every screen in the Simulator, all on a hosted Mac (`ios-core`,
  `ios-app`, `ios-walk` in CI).
- `NOT_RUN`: any iPhone, any real card, Core NFC itself, a printed label,
  VoiceOver by ear.
- Next: an iPhone with NFC and an Apple Developer membership, both the owner's to
  decide, then the read-only steps of the device spike.
  [The way to the App Store](../ios/store/app-store-guide.md) lists the rest.

The review found one more case that Android shares: after a lost first page, a
clean read of it and a refused retry, the record still counts that page as
possibly written. Port `writeInDoubt = false` after such a read to `Tag21x.java`
in the next Android version. It needs another writer to stop on the same shared
header, so 0.7.0 is not held back for it.

## Android 0.7.0 release candidate — 2026-12-26

Every link has its own lantern face, and labels can be printed to match; see
[link faces](LINK-FACES.md) and the
[session report](../reports/2026-12-26-android-0.7/REPORT.md). This replaces 0.6.0
as the candidate.

- `locally_verified`: 94 Android tests, simulator suites, desktop checks, lint
  without errors, printing to a PDF preview on an Android 15 emulator.
- `NOT_RUN`: physical cards, paper labels, TalkBack by ear.
- The owner holds the upload key and signed 0.7.0 / code 10 from `c3d1a02`.
  Signature, certificate and contents checked; installed over 0.6.0 on the test
  phone. APK SHA-256
  `683a513b7a7119abcfa9f75d1ea5eab485d41e669d2c07d3a08b48d4f01c516b`, AAB
  `962cce062073282a3f780121e496514b3e98b8b4fe8234e305c42de85fc3f637`. Not published.
- Next: the owner unlocks the phone for `android/store/TESTING.md` and creates the
  Play app record.

## Android 0.6.0 release candidate — 2026-12-25

The interface is rebuilt and the write engine hardened; see the
[changelog](../CHANGELOG.md) and the
[session report](../reports/2026-12-25-android-0.6/REPORT.md). This supersedes the
0.5.1 checkpoints below for Android.

- `locally_verified`: 75 Android tests, simulator suites, desktop checks, lint
  without errors, artifact check.
- `NOT_RUN`: any physical card or phone with 0.6.0; TalkBack by ear.
- Not signed, not uploaded, not released. The application ID is `app.nfcraft`,
  chosen by the owner.
- Owner decisions open: the owner creates the upload key; public
  developer name, countries, audience, trader status.

## Session checkpoint — 2026-11-01

Android source/artifacts remain **0.5.1 / code 8**, with exact NTAG213/215/216
profiles and the reviewed IconFlow Halloween sleeve. Final local verification
passes: 118 Python / 16 Worker tests, 44 Android tests, lint 0 errors / 5 warnings,
APK/AAB checks, encoder parity, 1,087 plans, ten link behaviours, 621 model
safety assertions and the source-bound IconFlow ship gate. No runtime change
was needed during this checkpoint.

ADB now reports no attached device. The successful authorized clean install
and installed-APK comparison below remain historical evidence, not a current
phone probe. Foreground UI, real tag rewriting/recovery and recipient-phone QA
are still pending. Preserve the installed 0.5.1 data; reconnect/unlock and start
with Inspect only. Public Android ID, release signing, store upload and cloud
publication remain separate gates.

The owner-requested GitHub checkpoint is on `work/android-multi-tag`.
Code revision `7818c66` was pushed and its existing hosted workflow passed all
five jobs (Windows/Linux Python 3.11/3.13 plus Android encoder/model checks).
See the [successful run](https://github.com/snowyukitty/nfcraft/actions/runs/41270588873) and
[final checkpoint report](../reports/2026-11-01-session-checkpoint/REPORT.md) for
publication status, exact commands, remaining work and continuation. Root entry
points and store drafts now describe the current tag support and limitations.

## Halloween icon and authorized phone reinstall — 2026-10-31

The owner explicitly authorized removal of the old phone app/data and requested
an IconFlow Halloween identity before installing the new version. The reviewed
lantern card sleeve now ships as Android adaptive/themed/legacy icons and local
store artwork. Master, monochrome source, source-bound receipt, reproducible
copy script and case record are retained. The superseded mark is archived.
IconFlow check/ship pass without warnings; scores 4/4/4/5/4/5, headless review.

Android **0.5.1 / code 8** was installed successfully after the authorized
uninstall. Package manager confirms the version; the installed APK SHA-256
matches the tested local APK exactly. The former 0.2.0 preferences were removed
by uninstall; no preserved-data migration is claimed. NFC is on. App launch
creates a process without an AndroidRuntime crash, but the phone remains
keyguard-locked and the Activity is stopped, so foreground UI acceptance is
BLOCKED pending the owner's unlock. No PIN, unlock bypass or tag write was used.

Local checks: 44 Android tests, lint 0 errors / 5 warnings, APK/AAB and artifact
checks, 118 Python / 16 Worker tests, parity, 1,087 plan states, ten link
behaviours and 621 multi-model safety assertions pass. AAB is unsigned; no store
upload or physical NFC/recipient-phone acceptance. See
[session report](../reports/2026-10-31-halloween-install/REPORT.md).

## Android multi-model rewriting — 2026-10-31

Android now recognises exact NTAG213/215/216 vectors, checks model-specific CC,
locks/configuration and UID BCC, and enforces each advertised NDEF page fence.
NTAG213 factory Lock Control TLV is preserved, including its unaligned NDEF
length commit. Existing layouts stay in place; oversized links refuse before
writing. Full target/preserved-tail readback and identity comparison remain
required. No generic NDEF fallback, lock/password command or desktop expansion.
See [profile contract](ANDROID-TAGS.md).

Local verification: 44 Android tests, lint 0 errors / 17 warnings, APK/AAB,
legacy encoder parity, 1,087 plan states, ten link behaviours and 621 simulated
multi-model safety assertions pass; 118 Python / 16 Worker tests pass.
The debug APK is 0.5.0 / code 7; release AAB remains unsigned.

At this earlier checkpoint, the attached NFC-enabled Android 11 phone had 0.2.0 / code 2,
which differs from the historical installation checkpoint below. Its signer
also differs; `adb install -r` was refused with
`INSTALL_FAILED_UPDATE_INCOMPATIBLE`. Old app/data remained intact until the later authorized reinstall above. Removal and
fresh installation required a new explicit owner decision for this device;
prior permission for another checkpoint is not assumed. Physical NFC and
recipient-phone acceptance are NOT_RUN. See the
[session report](../reports/2026-10-31-android-multi-tag/REPORT.md).

## Phone installation checkpoint — 2026-10-09

Android 0.4.2 / code 6 is installed on the connected test phone. An initial
in-place update from 0.2.0 was refused because signing certificates differed.
The owner then explicitly authorized removal of the old app and its data.
Uninstall and fresh install both succeeded; package-manager inspection confirmed
the new version. This is **clean-install evidence**, not preserved-data update,
UI acceptance, physical NFC qualification or store signing approval.
The previous phone installation/data is no longer available for migration tests.
Preserve the new installation for subsequent updates; use disposable fixtures
for old-version migration rehearsals. See the
[installation report](../reports/2026-10-09-phone-install/REPORT.md).

## Portable links checkpoint — 2026-10-09

Recent → Transfer links now supports manual plain-text export and confirmed
import. All entries validate before preview; merge preserves existing order,
deduplicates exact destinations and refuses capacity overflow without eviction.
Import leaves current input unchanged, enables Inspect only and clears overwrite
permission. No automatic clipboard read/write, network, new permission or SDK.
Privacy copy and the physical transfer checklist are updated.

Application ID remains the legacy test ID. No owner identity choice, Console
availability, real side-by-side migration or physical NFC result is established.
See the [checkpoint report](../reports/2026-10-09-transfer-checkpoint/REPORT.md).

## Prelaunch identity and interaction refinement — 2026-10-09

**Hold Play app creation.** The owner questioned the legacy test-site identity
`best.tgs.cardwriter`. `app.nfcraft` is a proposed replacement, not selected or
verified available. The current build retains the old ID for local testing;
it is not the proposed public identity. See [identity decision](ANDROID-IDENTITY.md).
Changing ID creates separate app storage; an explicit link-transfer path and
side-by-side phone verification are still pending. No data migration occurred.

Android 0.4.1 restores native tap/cancel/drag-out behavior, refines the brand
header and forest-green primary action, reduces visual weight, and hides empty
receipt/session details. Local verification passes: 29 Android tests, including
24 screen/font/API layout scenarios, 118 Python tests, 16 Worker tests, parity,
lint (0 errors / 17 warnings), APK/AAB builds and artifact checks. Engineering
renders were reviewed; physical NFC and store approval are not established.
No new payment, runtime SDK, permission or NFC write behavior was introduced.
See [session evidence](../reports/2026-10-09-identity-polish/REPORT.md).

## Google Play preparation and Android quality — 2026-10-08

Owner decisions: free download, with voluntary income options desired. The
Google Personal account is verified (owner report), Create app is available;
creation/upload are not confirmed. Public support email is approved as dokoii@proton.me. Public developer identity,
merchant country, markets/audience and a connected NFC test phone remain
unresolved. The Google login address stays separate from public contact data.

Android 0.4.0 adds confirmed browser sharing, read-only mode after import,
modal/foreground scan admission and one operation across Activity recreation.
Unknown-content overwrite now requires confirmation and is never persisted.
There is a local guide, an unsent support-email composer, settings shortcut,
more accessible responsive controls,
locale-independent URL validation and explicit backup/device-transfer exclusions.
Package ID, stored destinations/history and the deterministic write plan stay
compatible. No third-party runtime SDK, Internet permission or payment feature
has been added.

Local checks: 118 Python / 16 Worker tests, 23 Android tests, encoder parity,
1,087 plan states and 10 link behaviors pass. Lint has 0 errors / 17 warnings.
Synthetic UI and the 1024 x 500 feature graphic were visually reviewed.
No Android device was attached to adb. The APK is debug-signed; AAB is unsigned.
Physical NFC/update acceptance, signed upload, privacy hosting, real screenshots
and Play testing/production access remain outstanding.

[Console worksheet](../android/store/play-console-guide.md),
[income proposal](MONETIZATION.md), and
[session evidence](../reports/2026-10-08-play-quality/REPORT.md) are the current
handoff. The recommended first income product is an optional one-time cosmetic
pack through Play Billing, followed by validated label tools/physical services;
these are designed, not implemented or activated. Apple remains a separate
unimplemented iOS project prerequisite within this repository.

## iPhone writer core — 2026-10-04

`ios/NfcraftKit` is a Swift package holding the iPhone writer's encoder,
NTAG215 command layer, per-tap decision logic and history, ported from the
Android writer and pinned byte for byte to `nfcraft/ndef.py`. It imports no
Core NFC, so `ios/tools/check.sh` runs it on Windows through Docker: 63 Swift
tests and a 114-line parity diff pass after an independent Codex review and
three focused re-reviews (twelve findings, all fixed with regression tests;
the last re-review found no path to a false verified write). Command CRC framing is established per
tag by a read-only GET_VERSION probe, because Apple's current reference says
the app must append the CRC and that is unverified on hardware. **No iOS app
target, Xcode build, iPhone or card has been involved.** Android validation was
found to diverge from `ndef.py` on port edge cases (unchanged), and two review
findings (staged-header resume, unchecked reconnect) also apply to the Android
writer's design; porting those fixes is an open owner decision. The owner has
deferred Apple membership payment and enrollment to a later session. This
branch starts from `work/mobile-history-brand-release` and does not yet contain
`origin/main`'s b65c6da; reconcile before merging. See
[session report](../reports/2026-10-04-ios-core/REPORT.md).

## Mobile history, identity and store preparation — 2026-09-29

The Android launcher/store name is now **nfcraft**, as selected by the owner.
`best.tgs.cardwriter` and existing preferences are retained. The app keeps up
to ten valid, distinct recent destinations; Save link / keyboard Done / a
validated write-mode card operation remembers a URL, and selecting a history
entry moves it to the front. Clear history is confirmed and persists across
restart, while current input remains. Existing valid input is imported once.
No web content is fetched and history is not a write receipt.

The Android build now targets API 36, includes scrollable UI and local privacy
information, and has a reviewed pocket-card logo with native adaptive/themed
assets. Robolectric tests cover API 28/36 activity and preference behavior;
native graphics are inspected as simulated UI evidence. Physical QA remains
outstanding. Android 0.3.0 APK is debug-signed; its preparation AAB is unsigned.

At this September checkpoint the owner chose **individual** Apple/Google
accounts; neither account, Mac nor iPhone was ready. October's Google verification
supersedes that account status. [Store preparation and enrollment guide](STORE-RELEASE.md)
and `android/store/` contain local drafts and exact remaining gates. No account
was created, fee paid, key generated or app uploaded. There is no iOS app yet.
See [session report](../reports/2026-09-29-mobile-history-brand-release/REPORT.md).

## Phone writer hardware verification — Card Writer 0.2.0 (2026-09-17)

The 2026-09-16 reliability fix below had never met a phone. This session built
`51f5c18`, installed it on two phones, and closed both items that report left
`NOT_RUN`: real `link N retries, M reconnect` lines appeared on a genuinely
weak link and every write still finished; and tapping a written card with the
app backgrounded opened the destination in the phone's browser on its own.
Dozens of cards were written across both phones with no unrecovered failure.
One real, device-specific finding: the two phones' NFC antennas sit in
different spots on the back panel, so a card position calibrated on one did
not work on the other until recalibrated — a hardware fact, not a defect.

See the [phone writer hardware verification report](../reports/2026-09-17-phone-writer-hardware-verification/REPORT.md).

Still open: the refusal paths (locked/protected/foreign card) and the
torn-write resume path have not met real hardware — every card written so far
started blank or already carrying this app's own record. PC/SC desktop
hardware writing remains untouched.

## Phone writer reliability — Card Writer 0.2.0 (2026-09-16)

`android/` holds Card Writer, a native single-card rewrite tool that needs no PC. It shares `nfcraft/ndef.py`'s encoder through a Java port, and `android/tools/parity.sh` diffs the two byte for byte on every run.

The bench problem it was written to fix was **write reliability, not correctness**. One presentation issues around thirty radio exchanges and the first build attempted each exactly once, so a weakly coupled wooden card failed roughly half of all taps and the operator had to nudge it until a pass survived. Every exchange is now retried with reconnection, writes are retried safely and confirmed by read-back, NAK codes are separated into transient and final, FAST_READ steps down before falling back to plain READ, and only pages that would change are written. The screen says "weak contact" while it is happening and the receipt records what the link cost.

See the [phone writer reliability report](../reports/2026-09-16-phone-writer-reliability/REPORT.md).

**This is checked, not qualified.** 1,087 pruned-plan states and 10 link behaviours pass on a desktop JVM against a simulated misbehaving card, alongside the encoder parity check. None of it has met a wooden card since the change, and the recipient-facing check — tapping a written card on a *different* phone — remains NOT_RUN. See `android/README.md` for the full list of what is and is not proved.

## Desktop launch repair — 0.2.2

The prior shortcut hid/minimized the native window. A dedicated GUI executable now opens directly, while the console entry remains compatible. The actual installed shortcut is verified visible and non-minimized at 1320x920; the app was left open for the owner. No owner UI approval or card write was automated. **118 Python / 16 Worker** checks pass, with packaged library, native lifecycle and real ShellExecute shortcut acceptance. Current portable ZIP: `dist/nfcraft-0.2.2-windows-unsigned.zip`.

See [desktop repair report](../reports/2026-09-06-desktop-launch/REPORT.md). The normal startup target is `dist/nfcraft/nfcraft-desktop.exe`; the PowerShell installer only creates/configures shortcuts. Do not restore the old hidden launcher or assume IsWindowVisible alone means a usable window; require non-minimized dimensions too.

## Identity and guide checkpoint — 0.2.1

Reviewed IconFlow assets now serve the executable, native window, tray, app sidebar and browser. The offline English / Traditional Chinese guide is `nfcraft/web/guide.html`, linked from the app. Two content-addressed desktop shortcuts open the native app and guide. **114 Python / 16 Worker** tests pass; packaged bilingual guide, 56-card workflow and native lifecycle checks pass. No recipient service or physical acceptance claim changed.

Original source staging is preserved as the root commit of the owner's working repository. The explicit GitHub checkpoint request resolved source backup: a verified account, a repository-local GitHub noreply identity, and a remote for the working history. The session report records final checks and push confirmation. Initial hosted Windows runs exposed an 8.3 TEMP-alias test assumption; the test now verifies filesystem identity, and failed verification output is visible in CI. See the latest GitHub run for cross-platform status. Current package: `dist/nfcraft-0.2.1-windows-unsigned.zip`; old ZIPs remain available. See [checkpoint report](../reports/2026-09-06-checkpoint/REPORT.md).

## Card workshop milestone — 0.2.0

Implemented searchable inventory (batch/label/URL/UID), combined filters, 25-row UI pagination, matching CSV, quarantine shortcut, and per-card evidence details. Public profile edits have a live preview sharing the public Worker renderer, explicit saved/unsaved state and restore. Public export now has a review step with exact saved content, destinations, included/excluded counts, shared-profile impact and checksum-based stale-content refusal. Export records preparation only, never remote availability.

**113 Python and 16 Worker tests pass.** The 56-card synthetic browser acceptance covers pagination, filter/export parity, empty/review states, shared-profile warning, cross-window stale review, safe preview, focus stability and narrow layout. Real local Worker/D1 and 375px recipient-page/vCard browser checks pass. No journal or public manifest schema changed. Source, packaged workflows and native lifecycle evidence are indexed in [the current report](../reports/2026-09-06-library/REPORT.md).

The new unsigned package is `dist/nfcraft`; `dist/nfcraft-0.2.0-windows-unsigned.zip` was the 0.2.0 local ZIP. The prior 0.1.1 ZIP is retained. Remote publication, physical NFC and phone/printed-QR QA remain blocked on the already documented inputs. Git author identity was unresolved at this earlier milestone; see 0.2.1 above. Publication receipts, workspace namespace/equal-revision conflict handling, and automated sync remain **unimplemented**.

## Historical Windows bootstrap result

Native Windows 11, Python 3.12.10 in `.venv`, Node 24.18.0. **101 Python tests and 13 Worker tests pass**, together with compilation, syntax and daemon/CLI/MCP checks. Initial Windows failures were reproduced and fixed: byte-lock contention, locale-dependent JSON/startup output, and smoke-test child cleanup. A separate startup-error shutdown deadlock regression is fixed. Approval now exposes a bounded attempt cap and 15–600 second expiry; recovery remains one identity.

Source and unsigned packaged app passed isolated Edge workflow acceptance with ten simulated cards, duplicate/foreign/locked/wrong-chip refusal, interruption/recovery, expiry, exports/QR, backup, Unicode profile and restart without re-arming. Native desktop and packaged desktop/tray launch/close passed. Package and workspace paths containing spaces/Chinese characters passed. Backup/restore with recovery passed on synthetic copies.

Real **local** Wrangler 4.129.0 + D1 integration passed, including repeated and older-revision imports, exact card paths, vCard, 404/410/405, HEAD, escaping and security headers. Tooling has an npm lockfile; Windows Python resolution is captured in `requirements-windows.lock`.

Artifacts: `dist/nfcraft/nfcraft.exe` and `dist/nfcraft-0.1.1-local-windows-unsigned.zip` (ignored local output). **Not signed; not clean-machine-qualified.** See [session report](../reports/2026-09-06-bootstrap/REPORT.md) for evidence, reproduction and remaining gates.

Read-only discovery found no connected Windows smart-card reader; PC/SC reports unavailable and the Smart Card service is stopped. No service/driver changes or physical commands were attempted. Physical NFC and phone/print QA are **BLOCKED**. Cloud account/hostname/profile approval is unresolved; remote preview and production are **BLOCKED**. No remote resources or DNS were changed.

No `.git` existed in the handoff. A local `work/local-bootstrap` branch was initialized; the original source is staged and preserved in an ignored binary patch. At bootstrap, commits awaited author identity and no remote existed; 0.2.1 supersedes that blocker. No owner journal was opened or migrated.

## Confirmed decisions

- Product/repo/package: `nfcraft`. Local operator app for NTAG215 wooden cards, with CLI/MCP automation and a separate public contact-page service.
- Existing implementation is retained: Python, SQLite, plain HTML/CSS/JavaScript, optional pyscard and desktop extras, Cloudflare Worker/D1 source.
- Owner's primary environment: Windows 11 with WSL available. Detect the actual session; do not assume the container used to generate this bundle is the target environment.
- One unique durable public URL per card; private UID mapping; no AI call per card; no irreversible tag writes.
- USB PC/SC is the main intended workstation. ACR1552U PICC is an experimental qualification target, not certified support. Android/Web NFC are future capability-specific adapters.

## State of the delivered implementation

| Surface | State |
|---|---|
| Brand/imports/package/launchers/version | Renamed to nfcraft 0.1.1; consistency tests added |
| Mock engine, durable identity, bounded approval, readback, quarantine/recovery | Implemented; hardware-independent tests pass |
| Guard for hidden nonzero bytes under an empty TLV | Added in 0.1.1; refuses a planned overwrite |
| Public export validation | Added strict fields/types/checksum/UID-exclusion/URL-slug/duplicate checks |
| Legacy workspace recognition and opt-in copy | Implemented and unit tested; actual owner's Windows data not migrated here |
| CLI + newline-delimited MCP stdio | Loopback client disables proxies/redirects; implemented; child-process smoke passed; real agent-client integration remains to be checked |
| App UI | Windows source/packaged browser workflow passed; configurable bounded approval added |
| Windows .cmd/.ps1 setup/packaging | Unsigned local build and source/native packaged startup/restart checks passed; clean-machine and tray-menu visual QA outstanding |
| Hardware adapter | Experimental and read-only by default; no physical command trace or write evidence |
| Public Worker and vCard | Handler tests pass using a D1 mock; not deployed |
| Local Wrangler D1 integration | PASS on Windows using real local Wrangler/D1 with synthetic exports |
| Automatic sync/publication receipt | Not implemented; export/import is manual and reviewed |
| Search, filters, card details, live recipient preview | Implemented in 0.2.0; browser acceptance passed |
| Public export review | Implemented with stale-content refusal and shared-profile warning; not deployment/receipt tracking |
| Multiple profiles, advanced labels, multilingual UI | Backlog, not shipped |
| Android writing app | Native standalone nfcraft 0.5.0 in `android/`; NTAG213/215/216 profiles and local tests pass; installation signer and physical acceptance gates remain open |
| iPhone writing app | App in `ios/`, compiled and walked through in a Simulator only; no iPhone or card yet |

| Android writing app | Native standalone nfcraft 0.3.0 in `android/`; local history/build tests pass; physical release acceptance outstanding |
| Signed installer, auto-update, physical write protection | Not implemented |

`docs/TEST-REPORT.md` is the current evidence summary. Original prototype screenshots/results live in `docs/history/v0.1.0/`; they are explicitly historical, not fresh nfcraft UI or hardware results.

## Unresolved material inputs

Exact NFC reader/model/firmware, NFC-capable phone available for QA, approved long-lived public hostname, approved public profile fields, intended Cloudflare account and preview/production resource IDs. No purchase, ownership, account selection or publication permission is inferred from earlier proposed examples.

## First local objectives

Run the supplied checks in a local venv; exercise the app in a real browser; resolve target-OS startup and packaging problems; inspect attached hardware read-only if available. Prepare/test the public site locally even if hardware is absent. Move through `QUALITY-GATES.md`, marking independent blockers rather than stopping all development.

## Deliberate compatibility

`nfcctl.py`, installed `nfcctl`, and MCP names such as `nfc_status` remain supported aliases. Canonical CLI is `nfcraftctl.py` / `nfcraftctl`; MCP server name is `nfcraft`. SQLite/public manifest schema remains **1**. Slugs, card URLs and existing assignment formats are unchanged.

The default data root changed from `NfcCardOps` to `nfcraft`. A legacy journal blocks silent creation of a fresh default workspace. Explicit `--data-dir` and the opt-in importer are documented in `MIGRATION.md`.
