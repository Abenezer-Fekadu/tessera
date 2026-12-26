<img src="docs/icon.svg" width="72" alt="">

# Tessera

That expired travel pass, last winter's ski pass, a closed bank card: the chip in it still answers. Tessera reads it, and gives it a job. Put it on the bedside table, and touching it with the phone sets the alarm and switches Do Not Disturb on.

<p><img src="docs/touch.png" width="24%" alt="Hold a card to the phone"> <img src="docs/cards.png" width="24%" alt="Saved cards, each with a pattern of its own"> <img src="docs/job.png" width="24%" alt="The steps of a job"> <img src="docs/balance.png" width="24%" alt="The balance and last trips of a transit card"></p>

## What it does

- **Gives any card a job.** Seventeen steps to put together: track time, open an app or a page, torch, Do Not Disturb, ringer, volume, music, timer, alarm, call, text message, a place on the map, Wi-Fi, a web address (for smart homes), copy a text, phone settings. The first touch can do one thing and the second another, and a step can keep to certain hours.
- **Tracks hours.** Touch in, touch out. Today, this week and this month, and a spreadsheet to export.
- **Reads what is on it.** Chip, maker, memory, and the messages on NFC tags.
- **Balance and last trips** of T-money, Cashbee, Snapper, China T-Union, CEPAS (Singapore), Suica and its relatives, Octopus, Opal and Clipper.
- **Keeps your cards**, each with a name, a note, a colour, a date it runs out, and a pattern laid from its serial number.
- **Makes tags**: page, Wi-Fi, contact, text and more. Writes, reads back to check, copies, erases, locks, and does many in a row.
- **The phone as a tag**: another phone touches yours and gets the link or the contact.
- **Your own way**: colours, light, dark or black, movement, vibration, what happens when a card touches the phone, history, backups.

## What it cannot do

- **Copy a card.** Travel, access and bank cards hold keys that never leave them. A closed card also stays closed.
- **Show the balance of a card that hides it**, which is most of them in Europe. SwissPass is one: it shows its chip and serial number, and can have a job.
- **Work while the phone is locked.** Android does not read cards then.
- **iPhone.** Only Android 8 and newer.

## Install

Download the APK from the [newest release](../../releases/latest) and open it. Android asks once whether your browser may install apps.

If Android asks which app to use for a card, choose Tessera and *Always*.

## Privacy

There is no account and no tracking, and everything stays on the phone. Tessera itself goes online for one thing only: a job with the step "Call a web address". The number of a bank card is never shown or kept; only a fingerprint of it, made with a secret of this phone, so that the card is known again. Backups are not encrypted.

## How it is made

| | |
|---|---|
| `android/app/src/main/kotlin` | Talks to the cards, writes tags, plays the tag, and does the steps. |
| `lib/core` | Says what the bytes mean, and keeps cards, jobs and hours. Tested without a card. |
| `lib/ui`, `lib/screens` | What you see. |

```sh
flutter run
flutter test
cd android && ./gradlew :app:testDebugUnitTest   # after a first build
```

`flutter test --update-goldens --dart-define=PICTURES=true test/app_test.dart` draws every page into `test/pictures`.

### Release

Raise `version` in `pubspec.yaml` (both parts: `1.1.0+2`) and push to `main`. GitHub builds the signed APK and publishes it. It needs two secrets, under Settings, Secrets and variables, Actions:

| Secret | |
|---|---|
| `TESSERA_KEYSTORE_BASE64` | The signing key: `base64 -w0 tessera.jks` |
| `TESSERA_KEYSTORE_PASSWORD` | Its password |

Keep the key somewhere safe. Without it no phone takes an update.

## Thanks

The layouts of the transit cards are known thanks to [Metrodroid](https://github.com/metrodroid/metrodroid) and the people behind it. No code was taken from it. The typefaces are Bricolage Grotesque and Hanken Grotesk, under the Open Font License.
