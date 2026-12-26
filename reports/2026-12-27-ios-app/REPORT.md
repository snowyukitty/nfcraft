# The iPhone app: same card, same lantern

Date: 2026-12-27. Branch `work/ios-app`.

## Why

The owner wants the App Store as well as Google Play. The core that decides
everything existed; this session built the app around it.

## What changed

- `ios/App`: SwiftUI app for iOS 16 and later, no libraries, no network. Core NFC
  reader, all screens, link faces, labels, moving links, three languages.
- Words are shared: `ios/tools/strings.py` builds the iPhone texts from Android's,
  and `ios/copy.json` holds only what differs.
- The app icon is the approved IconFlow master, built for light, dark and tinted.
- `NfcraftKit` gained a purpose for every write: any card, finish this one, or
  replace this one.
- CI: `ios-app` compiles for iPhone without signing and fails if the pretend reader
  is in the release build; `ios-walk` taps through the app in five variants.

## What the review changed

Codex found that after an interrupted write the open reader could have written a
different card that came by, and that a permission to replace that had run out
turned into an ordinary write. Both are now impossible in the core, not only on
screen. It also found that clearing recent links claimed success when storage was
full. Round 1: 1 blocker, 2 high. Round 2: 1 blocker, 1 high, both rarer cases of
the same two. Round 3: approved.

After that approval only these changed: longer waits in the UI tests, a coloured
strip under the clock while scrolling, messages that stay six seconds instead of
three and a half, and documents.

## Evidence

Everything ran on a hosted Mac or on simulated cards.

| Check | Result |
| --- | --- |
| `NfcraftKit` tests and byte parity with Python | PASS, 99 tests |
| Release build for iPhone, unsigned; links Core NFC; no pretend reader | PASS |
| Visits in the Simulator: English, 日本語, 繁體中文, large text, iPhone SE | PASS |
| Accessibility audit inside the visits | PASS, with addresses, the system Paste button and text sliding under the bottom buttons exempted |
| Screens looked at by eye, all three languages | PASS |
| Desktop and Android jobs in CI | PASS |
| Independent review (Codex) | APPROVED in round three |
| Any iPhone, Core NFC, any real card | NOT_RUN: no iPhone, no Apple Developer membership |
| Label on paper, VoiceOver by ear | NOT_RUN |
| Signing, TestFlight, App Store | NOT_RUN |
| Android 0.7.0 with real cards | NOT_RUN: the test phone stayed locked |

The hosted Macs are slow, so a visit can fail by running out of time. The status it
prints says what was on screen.

## Learned

"Hold the card again" is a promise about one card. Whatever keeps a reader open must
carry that card's identity, or the next card to come by inherits the job.

## Next

1. The owner unlocks the Android phone and goes through `android/store/TESTING.md`.
2. The owner decides about an iPhone and the membership; then
   [the way to the App Store](../../ios/store/app-store-guide.md).
