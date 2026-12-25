# Android 0.6.0: new interface, hardened writer, launch material

Date: 2026-12-25. Branch `work/android-0.6-release`.

## What changed

- The Android interface is rebuilt (see the changelog). English, 繁體中文, 日本語.
- The write engine binds each job to one card, follows an interrupted write page
  by page, and remembers a failed proof for the session.
- Public privacy policy, store listing in three languages, reproducible pictures.

## Evidence

| Check | Result |
| --- | --- |
| Android unit tests, `python android/tools/pictures.py` | PASS, 75 tests, simulated cards |
| `android/tools/parity.sh` | PASS: encoder parity, 1087 plan states, 10 link behaviours, 735 profile and 1048 whole-presentation assertions |
| `python scripts/verify.py --require-node` | PASS |
| Android lint, release variant | PASS, 0 errors |
| `android/tools/check_release.py` | PASS on 0.6.0 / code 9, unsigned AAB |
| `android/tools/check_listing.py` | PASS |
| Emulator without NFC: launch, edit, landscape, 繁體中文, share | PASS by eye |
| Independent review (Codex), three rounds | Round 1: 6 high, 2 medium. Round 2: 1 new high, 2 still open. Round 3: 1 still open. All fixed |
| Independent approval of the final code | NOT_RUN: the last fix followed the last round, and the gate is not approved |
| Physical phone and cards with 0.6.0 | BLOCKED: the test phone is locked |
| TalkBack by ear | NOT_RUN |
| Signed build, Play upload, GitHub release | BLOCKED on the owner decisions below |

One test run failed because parallel test forks raced for Robolectric's download
lock on Windows. Tests use one fork again.

## Owner decisions

1. The permanent application ID. `app.nfcraft` is recommended. The current
   `best.tgs.cardwriter` must not be published.
2. The upload key: create it and keep it (steps below).
3. Public developer name, countries, audience, trader status, and Google's
   declarations. These are made by the owner in Play Console.

## Make the upload key (owner)

`keytool` asks for the password itself. Do not put it in a command, a file in
this repository, or a chat.

```powershell
keytool -genkeypair -v -keystore <private folder>\nfcraft-upload.jks -alias nfcraft-upload -keyalg RSA -keysize 4096 -validity 10950
```

Back the file up in a second private place. Then set
`NFCRAFT_UPLOAD_STORE_FILE`, `NFCRAFT_UPLOAD_STORE_PASSWORD`,
`NFCRAFT_UPLOAD_KEY_ALIAS` and `NFCRAFT_UPLOAD_KEY_PASSWORD` in the session that
runs `gradlew bundleRelease assembleRelease`.

## Start and stop

`gradlew assembleDebug` builds the test app; nothing keeps running afterwards.
Updating from 0.5.1 keeps settings when the signing key is the same. Changing the
application ID creates a separate app: move links with Recent → Move links.

## Next

Settle the ID, rename once, rebuild signed, test on the phone with
`android/store/TESTING.md`, take the store screenshots there, then upload to
internal testing. A new personal account also needs 12 testers for 14 days of
closed testing before production.
