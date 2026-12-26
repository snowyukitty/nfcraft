# Android 0.7.0: a face for every link, and labels to match

Date: 2026-12-26. Branch `work/android-0.7-faces`.

## Why

Blank cards look identical, so after writing a few nobody knows which is which.
An outside design critique (Codex) added the sharper point: faces on screen do
not help a pile of cards unless something ends up on the card. So the milestone
is the pair: a face that always belongs to a link, and labels that carry it.

It suggested numbering each card in a batch. That was not taken: cards holding the
same link are interchangeable, so a label belongs to a link, and no batch state has
to survive an interruption.

## What changed

- `LinkFace`, `FaceArt`: 119 faces, fixed for good. Rules in
  [LINK-FACES](../../docs/LINK-FACES.md).
- `LabelSheet`: 62 by 34 mm labels through Android's print framework. No new
  permission, no library.
- Scanning stays shut from the label list until the print screen has gone.
- A finished card whose rewriting is not proven leaves the finished count.
- Privacy policy, in-app privacy text, guide and store listing, in three languages.

The write engine (`Tag21x`, `Ndef`, `CardJob`) is unchanged.

## Evidence

| Check | Result |
| --- | --- |
| Android unit tests, `python android/tools/pictures.py` | PASS, 94 tests, simulated cards |
| `android/tools/parity.sh` | PASS |
| `python scripts/verify.py --require-node` | PASS |
| Android lint, debug and release | PASS, 0 errors |
| `check_release.py`, `check_listing.py` | PASS on 0.7.0 / code 10, unsigned AAB |
| Face numbers computed separately in Python | PASS, three vectors match |
| Emulator, Android 15: list, print screen, PDF preview, back to the app | PASS by eye |
| Independent review (Codex) | APPROVED in round three. Round 1: 2 high, 5 medium. Round 2: 1 high still open. All fixed, each code fix with a test |
| Printing on paper and measuring a label | NOT_RUN |
| Physical phone and cards | NOT_RUN: the test phone is locked |
| TalkBack by ear | NOT_RUN |
| Signed 0.7.0 / code 10, by the owner, later the same day | PASS: expected certificate, contents checked, installed on the test phone |
| Play upload, GitHub release | BLOCKED on the owner and on the phone check |

The owner signed 0.6.0 / code 9 earlier today; its signature, certificate and
contents were checked and it was installed on the test phone. It is not published.

## Next

1. The owner unlocks the phone; go through `android/store/TESTING.md`.
2. Then the GitHub release and the Play internal test, each on the owner's word.
