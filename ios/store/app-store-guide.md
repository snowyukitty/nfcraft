# From here to the App Store

What only the owner can do is marked **You**. Nothing below has been done yet.

1. **You:** borrow or own an iPhone with NFC (iPhone 7 or later; the app needs
   iOS 16, so iPhone 8 or later in practice).
2. **You:** join the Apple Developer Program as an individual, only once the
   screens please you. It is a yearly fee and shows your legal name as the seller.
   NFC needs it; a free Apple account cannot sign this entitlement.
3. Register the App ID `app.nfcraft` with **NFC Tag Reading**.
4. Install a development build and run the device spike in
   [ios/README](../README.md). Steps 1 to 3 never write. **You** choose the
   disposable card for step 4.
5. Take screenshots on that iPhone with real cards and public sample links.
6. Create the app record, paste [the listing](listing.md), archive, upload to
   TestFlight, then submit. Each of these waits for a clear yes.

Answers the store will ask for:

| Question | Answer, and where it comes from |
| --- | --- |
| Data collected | None. `App/PrivacyInfo.xcprivacy`; the app has no network code |
| Tracking | No |
| Export compliance | No non-exempt encryption (`ITSAppUsesNonExemptEncryption` is false) |
| Sign-in for review | None |
| Notes for the reviewer | Needs an NTAG213, 215 or 216 card. Include a short video of a real card being written, because a reviewer may have none |

There is no Mac here. The hosted Mac in CI can compile and archive; uploading from
it needs signing credentials as repository secrets, which is a separate decision.
