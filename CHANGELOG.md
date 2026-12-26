# Changelog

## iPhone app 0.1.0 — unreleased

- The iPhone app exists: the same card, lantern, faces and three languages as
  Android, drawn for a phone that reads at its top edge and only when asked.
- NTAG213, NTAG215 and NTAG216, with the same exact profiles as Android.
- After an interrupted write the reader stays on for that one card. No other card
  is written, and a permission to replace that ran out is asked for again.
- Labels print through iOS. Links move between iPhone and Android as text.
- It compiles for iPhone and is walked through in a Simulator with a pretend card.
  It has never run on an iPhone or touched a real card.

## Android 0.7.0 — 2026-12-26

- Every link has its own lantern face, the same on every phone, so cards that
  look alike can be told apart. It shows before writing, on a finished card, on a
  card you read, in Recent, and on the string of finished cards. See
  [the face rules](docs/LINK-FACES.md).
- ⋯ → Print labels lays out cut-out labels through Android's own print screen,
  which can also save a PDF. No new permission and no library.
- Light still means proof: faces on labels, in lists and on cards that were only
  read are always unlit. A refused card keeps the plain face.
- The privacy text now says that finished cards' IDs and links are held in memory
  for the count. The IDs already were; the links are new.
- A finished card whose rewriting fails leaves the string of finished cards until
  it is proven again. Earlier versions kept counting it.
- 94 Android tests and the simulator suites pass, and an independent review
  approved the change. No physical card or paper label has been made with it yet.

## Android 0.6.0 — 2026-12-25

- New interface built around one idea: the card on screen is the card in your
  hand, and its lantern lights only after a full readback. Each outcome has its
  own colour, drawing, sound and vibration; landscape, 200% text and TalkBack
  labels are covered. Adds 繁體中文 and 日本語.
- Read mode can open, copy and share the link found on a card.
- A job is bound to the card that started it. Permission to replace unfamiliar
  content covers one card and its exact bytes, once.
- An interrupted write is followed page by page, so only this app's own pages can
  be resumed. A card that fails its check stays failed for the session.
- "Already there" now needs the same proof as a write.
- The application ID is now `app.nfcraft`. An older test build stays a separate
  app; move its links with Recent → Move links.
- Adds the public privacy policy, a store listing in three languages, and
  `android/tools/pictures.py`, which reproduces the app pictures.
- 75 Android tests and the simulator suites pass. Three rounds of independent
  review found nine defects, seven of them high severity. All are fixed; the last
  fix was made after the final round and has not been reviewed again. No physical card has been written with this version.

## Session checkpoint — 2026-11-01

- Reverify Android 0.5.1, desktop/Worker checks, encoder/model safety and the
  IconFlow source-bound ship gate; no runtime change after the installed build.
- Refresh root entry points, store drafts, identity/release notes and the
  continuation handoff for NTAG213/215/216 and the Halloween icon.
- Record the disconnected-phone prerequisite and preserve the previous clean
  installation evidence without claiming foreground UI or physical NFC QA.
- Push the owner-requested reviewed GitHub branch checkpoint; hosted workflow
  on code revision `7818c66` passes all five jobs. Main and release state stay
  unchanged; the session report records exact evidence and continuation.

## Android 0.5.1 — 2026-10-31

- Add the owner-requested IconFlow Halloween card-sleeve identity, preserving
  forest/paper branding with pumpkin-orange negative-space lantern features.
- Ship generated Android adaptive/themed/legacy layers and store artwork from
  reviewed sources; replace hand-maintained vector duplication with exact
  generated-resource copies. Preserve the superseded source and design record.
- Owner-authorized uninstall of differently signed 0.2.0 and clean install of
  0.5.1 / code 8 succeeded. Installed APK hash matches the tested build.
- 44 Android tests pass; lint 0 errors / 5 warnings. Physical NFC remains
  unqualified; phone foreground UI verification waits for owner unlock.

## Android 0.5.0 — 2026-10-31

- Support exact NTAG213/215/216 profiles with model-specific capacity and
  NDEF page fences; keep the desktop NTAG215 contract unchanged.
- Preserve NTAG213 factory Lock Control TLV and existing NDEF placement;
  refuse links too large for the inspected card before mutation.
- Validate UID block-check bytes, require safe inspection before NDEF access,
  and reject malformed ACK framing. Keep retries and complete readback.
- Add profile/command-simulator and layout-rewrite regressions.
- Attached phone has a differently signed 0.2.0; in-place installation was
  refused. Preserve its data pending explicit removal approval.


## Android 0.4.2 — 2026-10-09

- Installation evidence: owner-authorized clean install on the test phone
  succeeded after an in-place update was refused for a signing mismatch.
  Package manager confirms 0.4.2 / code 6. Old local app data was removed;
  data-preserving updates and physical NFC remain unverified.

- Add Recent → Transfer links: manually selectable export, bounded text import,
  complete validation, merged-list preview and explicit save confirmation.
- Preserve existing order/current destination; deduplicate exact links and
  reject capacity overflow instead of evicting saved entries. Confirmed import
  enables Inspect only and clears overwrite permission.
- Cover hostile input, no-loss merge, restart, cancellation, recreation,
  modal NFC exclusion and export without automatic clipboard changes.
- Update privacy copy, migration acceptance, project entry points and handoff.
  Application ID remains a test identity; no store upload or physical QA claim.

## Android 0.4.1 — 2026-10-09

- Restore native View gesture handling: cancelled or dragged-out touches no
  longer click controls; retain decorative press feedback.
- Refine the nfcraft header, forest-green primary action, borders, spacing and
  neutral unavailable-NFC state; hide empty receipt/session details.
- Add gesture regression tests and a 24-case screen/font/API layout matrix.
- Pause store creation pending a product-centered application ID decision.
  Keep the old ID only for this test build; document explicit transfer needs.
- Local tests/builds pass. Physical NFC, identity migration, release signing
  and Play submission remain incomplete.

## Android 0.4.0 — 2026-10-08

- Add browser share import with strict HTTPS validation, confirmation, and
  read-only mode after acceptance. Reject ambiguous/malformed shares without
  changing the current destination; restore pending confirmation on recreation.
- Pause new NFC scans behind dialogs and outside the foreground. Serialize
  operations across Activity recreation; let admitted writes close normally.
  Unknown-content overwrite requires confirmation and resets on background or
  restart, including previously persisted permission.
- Add Quick guide, a support composer for the approved public email, an NFC
  settings shortcut, switch accessibility semantics,
  readable dialog accents and automatic stacked controls for small/large-text
  layouts. Fix ASCII hostname validation under Turkish device locales.
- Explicitly exclude Android 12+ app backup/device transfer. Keep package ID,
  destination/history, minSdk 21 and offline permission scope unchanged.
- Prepare a feature graphic, Console worksheet, voluntary-support product
  design and repeatable artifact/signature checks. Free download is confirmed;
  Google account verification is owner-reported. Payments are not implemented.
- Physical NFC/update QA, release signing, public privacy/support pages,
  screenshots and Play testing/submission remain separate gates.

## iOS core (unreleased) — 2026-10-04

- Add `ios/NfcraftKit`: Swift ports of the encoder, NTAG215 command layer,
  history and per-tap decision logic, with no Core NFC dependency.
- Establish command CRC framing with a read-only GET_VERSION probe, bare frame
  first, before any read of the user area or write.
- Resume a torn write only with a recovery record bound to the card, the
  previous area and the destination; gate reads/writes on inspection; run one
  presentation at a time; refuse writes when the probe result is ambiguous.
- Treat every reconnect as a new connection: send nothing but identity reads
  until the inspected card is proven present again, and restart an
  inspection a reconnect interrupted.
- Add `ios/tools/check.sh`: 63 Swift tests and byte parity with
  `nfcraft/ndef.py`, including port and length edge cases.
- Record that Android URL validation differs from `ndef.py` on port edge cases.
  No iOS app, build or device test exists yet.

## Android 0.3.0 — 2026-09-29

- Add ten device-local recent HTTPS destinations with explicit saving, reuse,
  MRU ordering, exact-string deduplication and confirmed clearing. Import the
  previous destination once; preserve current input when clearing history.
- Rename the Android launcher to nfcraft, retaining application ID/preferences.
  Replace the press icon with a reviewed pocket-card identity; include native
  adaptive/themed layers and opaque store artwork.
- Target Android API 36 with AGP 8.10.1. Add scrollable controls, local privacy
  information and optional environment-based upload signing. Fresh installs
  begin with an empty destination instead of a preselected external website.
- Fix API 21 compatibility in pressed-state fill handling and system-bar themes.
  Capture destination/switches at card discovery so later UI changes apply to
  the next presentation; prevent pre-clear history callbacks restoring entries.
- Add pure JVM history checks and Robolectric API 28/36 preference/dialog tests.
  Prepare individual developer enrollment instructions and store listing,
  privacy and physical-testing drafts. No store submission or iOS app yet.

Desktop remains 0.2.2; journal/public schemas and issued URLs are unchanged.

## 2026-09-17 — the phone writer meets real hardware

No code change. `51f5c18` was built and installed on two phones, closing both
items the 09-16 reliability fix left `NOT_RUN`:

- A real weak link produced the `link N retries, M reconnect` receipt line for
  the first time, matching a `Tag lost, restarting polling loop` event in the
  platform's own log at the same moment. Dozens of cards were written across
  both phones with every write still reaching `Written`, none lost to `Card
  moved` or `Write interrupted`.
- The recipient-facing check passed: with the app backgrounded, tapping a
  written card opened its destination in the phone's browser unassisted.
- One real finding, not a defect: the two phones' NFC antennas sit in
  different spots on their back panels, so a card position calibrated on one
  needed recalibrating on the other. The retry budget did not mask a
  genuinely absent link — a misplaced card still returned `Card moved` until
  repositioned.

See [phone writer hardware verification report](reports/2026-09-17-phone-writer-hardware-verification/REPORT.md).

## 2026-09-16 — the phone writer joins the repository, and stops giving up on a weak card

Card Writer (`android/`) 0.2.0, versionCode 2:

- Retry every radio exchange instead of failing the whole card presentation on
  the first one that stutters. Around thirty exchanges ran per tap with no
  second attempt, so a link that dropped two per cent of them failed roughly
  half of all taps — which is what the bench saw.
- Re-establish the connection between attempts, so a presence check or a hand
  movement landing between two commands no longer needs the card lifted.
- Retry the first connect, which used to turn away a card resting slightly off
  the antenna before anything had been read.
- Treat a wrong-length answer as a failed exchange rather than as a card with
  something different to say.
- Read a WRITE acknowledgement for what it is: NAK `1h` and `5h` are retried,
  `0h` and `4h` stop the run, and a swallowed answer is settled by reading the
  page back.
- Walk FAST_READ down from 16 pages to 8 to 4 before falling back to plain
  `READ`, and name the path that answered on the receipt.
- Write only the pages that would change, so resuming a torn card is short.
- Say "weak contact, hold still" while the link is struggling, and put what it
  cost on the receipt afterwards.
- Add `PlanTest` and `LinkTest` to `tools/parity.sh`: 1,087 pruned-plan states
  and 10 link behaviours, all on a desktop JVM against a simulated misbehaving
  card. No safety check was loosened to get any of it.

Repository:

- Publish the desktop workshop and the phone writer together. They share one
  encoder, and the parity check proves it on every run.
- Make `tools/ref.py` and `tools/parity.sh` find the Python reference by
  relative path or `NFCRAFT_ROOT` instead of a hard-coded one.


## 0.2.2 — 2026-09-06 desktop launch repair

- Replace hidden-script startup with a dedicated Windows GUI executable and normal-window desktop shortcut.
- Preserve console/browser/CLI behavior and share packaged dependencies.
- Show native startup errors without logging operator capabilities.
- Add startup-error regressions and real ShellExecute shortcut acceptance, including non-minimized dimensions.


## 0.2.1 — 2026-09-06 local checkpoint

- Ship reviewed IconFlow card identity across Windows executable/window/tray and web UI.
- Add responsive offline English / Traditional Chinese app guide, linked in-app and on the desktop.
- Add static allowlist regression, guide syntax and desktop/mobile bilingual browser acceptance.
- Preserve original source in a separate root commit and prepare the authorized GitHub checkpoint.
- Keep card identities, schemas and safety boundaries unchanged; physical and remote acceptance remain separate.
- Expose hosted verification failures and compare Windows short/long workspace aliases by filesystem identity.


## 0.2.0 — Card workshop (local milestone) — 2026-09-06

### Added

Searchable card library with combined batch/write-result/route-intent filters, 25-row UI pages, matching CSV export and a quarantine shortcut. Per-card details distinguish simulated/local verification, public export eligibility, unchecked availability and unrecorded phone QA; private UID and verification evidence are progressively disclosed.

Live recipient preview shares its escaped markup/styles with the public Worker. Drafts show saved/unsaved state and can restore the saved local profile. Preview actions remain inert. Public export review shows exact saved fields, encoded origins, enabled/suspended counts, excluded unverified matches, route entries and checksum. It warns that shared profile imports affect other routes. Download refuses content changed since review and records export preparation without claiming publication.

### Validation and compatibility

113 Python tests and 16 Worker tests; source/packaged browser flows, dedicated 56-card library acceptance, native lifecycle and real local Worker/D1 with a 375px recipient-browser check. Schema 1, URLs, assignments and CLI/MCP aliases remain compatible. The agent manifest endpoint remains available. No remote publication, physical qualification, schema migration or signing is claimed.

## Windows bootstrap foundation (included in 0.2.0) — 2026-09-06

### Fixed

Windows workspace-lock contention now returns `WORKSPACE_BUSY` and closes the contender's handle. CLI/MCP and startup output use UTF-8 independently of the Windows code page. Startup cleanup does not call blocking server shutdown before its serving thread starts. The disposable smoke test terminates Windows venv child processes and tests Unicode/space-containing paths. Windows launchers now forward explicit arguments.

### Added

Operator controls for maximum attempts and a 15–600 second approval window; recovery stays limited to one identity. Native Windows lock/startup regressions. Repeatable source/packaged browser, native desktop, packaged Windows, backup/restore and real local Wrangler/D1 smoke scripts. Pinned Wrangler 4.129.0 with generated npm lockfile; resolved Windows optional/build dependencies in `requirements-windows.lock`.

### Verified locally

101 Python and 13 Worker handler tests; source/unsigned executable browser workflows; native desktop and packaged desktop/tray start/close/restart; local Worker/D1 route/vCard/security and stale-revision checks; synthetic backup/restore. An unsigned portable folder and ZIP were produced. Physical NFC, phone/print QA, clean-machine distribution and remote publication remain unqualified. See `reports/2026-09-06-bootstrap/REPORT.md`.

## 0.1.1 — nfcraft local-agent handoff — 2026-09-05

### Changed

Renamed product, Python package/imports, UI, package/distribution metadata and MCP server to **nfcraft**. Added canonical `nfcraftctl` entry point and retained `nfcctl` / `nfc_*` MCP compatibility. Centralized runtime version metadata. Schema 1 and card URL/identity formats are unchanged.

### Fixed

Prevent initialization from overwriting nonzero bytes hidden inside the planned write region behind an empty NDEF TLV; untouched nonzero tail data remains preserved. Tightened public manifest validation before SQL generation: exact schema/fields, explicit simulation marker, checksum, duplicate IDs, revisions, URL-to-slug consistency and rejection of UID/private fields. SQL output no longer silently replaces an existing reviewed output file. The agent CLI ignores ambient HTTP proxies and refuses redirects so loopback capability tokens are not forwarded through those paths.

### Added

Legacy workspace detection; explicit, non-destructive schema-1 importer with source locking, backup-copy verification and no runtime-token transfer. Windows launchers prefer the repo venv. Added preflight, a unified hardware-free verification runner, child-process daemon/CLI/MCP smoke, migration/manifest/regression tests, CI configuration, preview/production templates and no-dependency public-site test scripts.

Comprehensive local-agent bootstrap/continuation prompts; project state, product brief, task plan, UI direction, deployment/quality gates, migration/rollback/release docs. Original prototype test report/screenshots retained under `docs/history/v0.1.0` as historical evidence.

### Not claimed

No physical NFC qualification, actual Windows/desktop build, real agent-client integration, Android app, live Cloudflare deployment, automatic sync, phone/printed-card QA or signed installer. See current test report for exact executed checks. CI configuration was supplied, not run on a remote repository.

## 0.1.0 — original NFC Card Ops prototype

Original supplied source archive. Its logs and screenshots are historical. The baseline was re-run before creating 0.1.1; no prior hardware/deployment claims have been promoted to current validation.
