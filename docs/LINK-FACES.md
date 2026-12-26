# Link faces, version 1

Blank NFC cards look identical. In the phone apps each link has its own lantern
face, the same on Android and iPhone, so a person can match a card, a line in Recent and a printed label.

**It is a memory aid, not a security feature.** There are 119 faces. With five
links, two share a face about 8% of the time; with ten, about 32%. Labels
therefore always show the address too. Only a full readback lights a lantern; a
face never says that a card was checked.

## The rule

People keep printed labels, so this mapping must not change. A different look
would be a version 2 beside this one.

1. Take the link. Write the host in lower case, drop the port `:443`, and give an
   empty path a `/`. Keep everything else exactly, including path case, percent
   escapes and query. Tracking parameters change the face, because they are part
   of what the card holds.
2. SHA-256 of the UTF-8 text `nfcraft-face-1`, a line feed, then that link.
3. Read the first four bytes as an unsigned big-endian number `n`. The face is
   `1 + n mod 119`.
4. Eyes are `face mod 6`, the mouth is `face / 6 mod 5`, the crown is `face / 30`.

Face 0 is the app's own and means "no link". Shapes are in
[`FaceArt.java`](../android/app/src/main/java/app/nfcraft/FaceArt.java) and
[`FaceArt.swift`](../ios/App/FaceArt.swift).

| Link | Face |
| --- | --- |
| `https://example.com/portfolio` | 45 |
| `https://example.com/` | 53 |
| `https://example.org/a?b=c` | 106 |

## Where it appears

| Place | Face |
| --- | --- |
| Ready to write | the crown only, asleep; the whole face sits beside the link |
| Written, finished, or already there | the whole face, lit |
| A card that was read | the whole face, unlit |
| Recent links and labels | the whole face, unlit |
| Refused, unfamiliar or set-aside card | the app's own face |

A label is 62 by 34 mm. It shows the face, the site and the path. A query is
reduced to `?…`, since it can hold anything. It never shows a card ID or a check
mark. One page is filled with copies, shared evenly between the chosen links.
