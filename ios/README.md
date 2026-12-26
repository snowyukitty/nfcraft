# nfcraft for iPhone

**Status: a working app in the Simulator, never yet on an iPhone.** It compiles
for a real iPhone without signing, and every visit is walked through in the
Simulator with a pretend card. The Simulator has no NFC, so nothing here has read
or written a physical card.

| Where | What it is |
| --- | --- |
| `App/` | The app: SwiftUI, iOS 16 or later, no libraries, no network |
| `NfcraftKit/` | Everything the writer decides, without Core NFC or UIKit |
| `UITests/` | The visits, tapped through the real screens |
| `copy.json` | Words only the iPhone needs; the rest come from Android |
| `tools/strings.py` | Builds the three `Localizable.strings` from both; never edit those by hand |
| `tools/app.sh` | `device` compiles for iPhone, `walk` runs the visits and keeps pictures |
| `Config/` | Info.plist and the NFC entitlement |

Open `nfcraft.xcodeproj` in Xcode 16 or later. Set your own team in Signing &
Capabilities; none is stored here.

## How the iPhone app differs from Android

Same card, same lantern, same faces, same rules. What differs comes from iOS:

- **You press once per card.** iOS reads NFC only after a tap and puts its own
  sheet over the lower part of the screen, so the card is drawn at the top edge,
  where an iPhone reads, and stays visible above the sheet.
- **A moved or unfinished card needs no second press.** The same sheet keeps
  looking for that card, up to six times.
- **The check mark in the system sheet appears only after a full readback**, or
  when a card was only read.
- **The clipboard is read only when you press the system Paste button.**
- Recent links are in one file that is left out of backups. The record of an
  interrupted write is in memory only: after the app closes, that card asks for
  the normal replace permission instead of resuming.

`App/Rehearsal.swift` is the pretend reader. It exists only in debug builds for
the Simulator, and `tools/app.sh device` fails if a release build contains it.

## NfcraftKit

| File | What it is |
| --- | --- |
| `Ndef.swift` | Port of `nfcraft/ndef.py` (via `android/.../Ndef.java`): validation, area encoder, strict decoder, staged/pruned write plan, write fence |
| `TagProfile.swift` | Exact NTAG213, NTAG215 and NTAG216 geometry, from [the shared contract](../docs/ANDROID-TAGS.md) |
| `Tag21x.swift` | Port of `Tag21x.java`: GET_VERSION identity, protected-configuration checks, FAST_READ ladder, retried exchanges, ACK/NAK handling with read-back of swallowed acknowledgements |
| `Framing.swift` | CRC_A and a **read-only GET_VERSION probe** that establishes how this platform frames raw commands (see below) |
| `Presentation.swift` | The decision logic for one card, returning an `Outcome`; `Station` runs one presentation at a time |
| `Scene.swift` | Which ground, face and light belong to an `Outcome` |
| `LinkFace.swift`, `Labels.swift` | [Link faces](../docs/LINK-FACES.md) and the label sheet |
| `LinkInput.swift`, `LinkTransfer.swift`, `RecentURLs.swift` | Tidying typed links, moving links between phones, the ten recent ones |

It imports nothing from Core NFC or UIKit. A screen renders an `Outcome`; it
never decides whether a card was written.

Deliberate differences from the Android writer, each pinned by a test:

- **Resuming a torn write needs a recovery record.** The staged header
  `03 00 D1 01` is identical for every destination, so on its own it proves
  nothing. An interrupted write returns `Outcome.recovery`; the app keeps it on
  the device and passes it back. As on Android, `RecoveryRecord` follows the
  write page by page, so a card resumes without the override only when it holds
  exactly what was confirmed, plus at most the one page whose answer was lost.
  A card that failed its proof stays distrusted.
- **The command layer gates itself.** `Tag21x` refuses to read the user area
  before an exact GET_VERSION, and to write before an inspection that passed.
- **A reconnect must find the same card.** A retry may re-establish the link,
  and whatever tag is then in the field answers. Each connection is a new
  generation: only identity reads are sent on it until GET_VERSION, UID, CC,
  locks and configuration have been proven equal to the first inspection on
  that same connection. A difference ends the presentation at the first
  differing byte; an unfinished check authorizes nothing. An inspection
  interrupted by a reconnect restarts from GET_VERSION, so its three reads
  always come from one tag and no page is read from a tag that has not
  answered GET_VERSION. (Android reconnects without these checks.)
- **One presentation at a time.** A second request on a busy `Station` is
  answered `busy` before anything is sent.
- **Validation follows `ndef.py`, not Java, except where it is stricter.**
  Port range and empty port match Python. An empty fragment or empty
  credentials (`https://tgs.best#`, `https://@tgs.best`) are rejected here
  although Python accepts them; `parity-cases.json` lists these as `stricter`
  and the check fails if either side changes.

## Check the core (Windows, Linux or macOS)

The `ios-core` job in CI runs the same check on a hosted Mac, and `ios-app`
runs `tools/app.sh`.

```sh
ios/tools/check.sh
```

Runs `swift test` and diffs the Swift encoder against `nfcraft/ndef.py` over
`ios/tools/parity-cases.json` (the Android cases plus boundary and
parser-disagreement probes). It uses a native `swift` if one is on `PATH`,
otherwise the official `swift:6.1-noble` Docker image with a `nfcraftkit-build`
cache volume. A pass is **simulation evidence only**.

## Why command framing is probed, not assumed

Apple's `NFCMiFareTag.sendMiFareCommand(commandPacket:)` reference (DocC JSON,
read 2026-10-04) says: *"For `ultralight` commands, you must calculate a 2-byte
CRC value and append it to the end of the `command` data."* Whether responses
then carry a CRC is not documented, and the statement itself is unverified on
hardware. Guessing wrong on a WRITE is exactly the kind of uncertainty this
app refuses to resolve with a card.

So `Presentation.run(_:_:framing: .probe)` first sends GET_VERSION — which
changes nothing on any Type 2 tag — as a bare command, then with an app CRC, and
accepts only the exact version of a supported card (optionally followed by a valid response
CRC). Bare first is deliberate: a tag never answers a frame without a valid
CRC, so a bare answer proves the platform added it, whereas a CRC-first answer
can come from a tag that ignores two stray trailing bytes.
No answer under any framing means "not a supported card", and nothing is read or
written beyond that probe.

Only a bare answer authorizes writing. If only the CRC-carrying frame is
answered, that is still ambiguous — a tag that ignores trailing bytes on a
platform that adds its own CRC looks the same — so the presentation inspects
normally but answers `framingUnconfirmed` instead of writing. Writing then
needs `.fixed(framing)`, set by the adapter from the recorded device spike.
A `Station` reuses a bare probe result for later taps. Every page write still requires the full readback and
unchanged identity before the result can be `written`/`finished`.

## Core NFC adapter

`App/CardReader.swift`. It accepts `.ultralight` and `.unknown` MIFARE tags and
lets GET_VERSION decide, refuses two cards at once, and never logs links or card
IDs. A page is sent once; a lost answer is settled by reading.

Still unknown until a real iPhone answers: how it frames raw commands, whether an
NTAG21x reports as `.ultralight`, and how long a session lasts in practice.

## Device spike, in order (all NOT_RUN)

Prerequisites: a Mac with current Xcode, a physically operated NFC iPhone, a
signing team that can carry the NFC entitlement, and owner-approved disposable
NTAG213, NTAG215 and NTAG216 cards. **Steps 1–3 never write. Step 4 needs separate owner
authorization for the named disposable card.**

1. Build and install a development build; confirm `readingAvailable`.
2. Inspect only: framing probe result, `mifareFamily`, inspection result,
   read path (`FAST_READ 16p`/`8p`/`4p`/`READ 4p`). If only the CRC frame is
   answered, establish the framing from this evidence and fix it in the
   adapter before step 4.
3. Inspect a card that already carries an nfcraft URL written by Android or
   PC/SC: the decoded URL must match.
4. Write one disposable card; record verdict, framing, effort and read path.
   Then read it with a *different* phone (recipient check).
5. Torn write: lift the card mid-plan; expect `writeInterrupted`, then
   `finished` on the next tap without the override.

Simulator, unit tests and this package's checks are not iPhone NFC evidence.
