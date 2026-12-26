# iPhone core: NTAG213, NTAG215 and NTAG216

Date: 2026-12-26. Asked for by the owner, together with an App Store release.

- `TagProfile` holds the exact geometry; `Tag215` became `Tag21x`.
- `RecoveryRecord` is a port of Android's page-by-page record.
- A WRITE answer counts only as one byte, `00` to `0F`.
- New CI job `ios-core` runs `ios/tools/check.sh` on a hosted Mac.

| Check | Result |
| --- | --- |
| Swift tests on a hosted Mac | PASS, 79 tests, simulated cards |
| Parity with `nfcraft/ndef.py` | PASS |
| Independent review (Codex) | APPROVED in round three; all earlier findings fixed with tests |
| Local Docker run | NOT_RUN: the Swift image did not download |
| iPhone app, Core NFC, iPhone, physical card | NOT_RUN: there is no app yet |

No Android or desktop code changed.

Next: an app target and Core NFC adapter, compiled on the hosted Mac.
