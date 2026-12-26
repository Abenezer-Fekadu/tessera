<img src="docs/icon.svg" width="72" alt="">

# Tessera

That expired travel pass, last winter's ski pass, a closed bank card: the chip in it still answers. Tessera reads it, and gives it a job. Put it on the bedside table, and touching it with the phone sets the alarm and switches Do Not Disturb on.

<p><img src="docs/touch.png" width="24%" alt="Hold a card to the phone"> <img src="docs/cards.png" width="24%" alt="Saved cards, each with a pattern of its own"> <img src="docs/job.png" width="24%" alt="The steps of a job"> <img src="docs/balance.png" width="24%" alt="The balance and last trips of a transit card"></p>

## What it does

- **Gives any card a job.** Twenty-one steps to put together: track time, count, show a note, say something aloud, open a chat, open an app or a page, torch, Do Not Disturb, ringer, volume, music, timer, alarm, call, text message, a place on the map, Wi-Fi, a web address (for smart homes), copy a text, phone settings. The first touch can do one thing and the second another, and a step can keep to certain hours.
- **Tracks hours.** Touch in, touch out. Today, this week and this month, and a spreadsheet to export.
- **Reads what is on it.** Chip, maker, memory, and the messages on NFC tags.
- **Balance and last trips** of T-money, Cashbee, Snapper, China T-Union, CEPAS (Singapore), Suica and its relatives, Octopus, Opal and Clipper.
- **Keeps your cards**, each with a name, a note, a colour, a date it runs out, and a pattern laid from its serial number.
- **Knows your bank**: choose from 33 Ethiopian banks and wallets, or add another one. A touch of the card, also a closed one, dials the bank's menu or opens its app. You can change each code.
- **Counts**: medicine, water, training. Today, this week, in all, and when each one was.
- **Puts something of yours on an old card**, where its issuer left memory that anyone may use (MIFARE DESFire EV1 and newer). Each card's page says whether it can be done.
- **Makes tags**: page, Wi-Fi, contact, chat, text and more. Writes, reads back to check, copies, erases, locks, and does many in a row.
- **The phone as a tag**: another phone touches yours and gets the link or the contact.
- **Updates itself** from the releases here, and says what is new. Looking and installing by itself can be switched off.
- **Your own way**: colours, light, dark or black, movement, vibration, what happens when a card touches the phone, history, backups.

## What it cannot do

- **Copy a card, or take its place.** Travel, access and bank cards hold keys that never leave them. So the phone cannot stand in for a bank card at an ATM or in a shop. A closed card also stays closed.
- **Show the balance of a card that hides it**, which is most of them in Europe. SwissPass is one: it shows its chip and serial number, and can have a job.
- **Work while the phone is locked.** Android does not read cards then.
- **iPhone.** Only Android 8 and newer.

## Install

Download the APK from the [newest release](../../releases/latest) and open it. Android asks once whether your browser may install apps.

If Android asks which app to use for a card, choose Tessera and *Always*.

## Privacy

There is no account and no tracking, and everything stays on the phone. Tessera itself goes online for two things only: a job with the step "Call a web address", and to ask GitHub for a new version, which can be switched off. The number of a bank card is never shown or kept; only a fingerprint of it, made with a secret of this phone, so that the card is known again. Backups are not encrypted.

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

Raise `version` in `pubspec.yaml` (both parts: `1.1.0+2`), say what is new in `CHANGELOG.md`, and push to `main`. GitHub builds the signed APK and publishes it. It needs two secrets, under Settings, Secrets and variables, Actions:

| Secret | |
|---|---|
| `TESSERA_KEYSTORE_BASE64` | The signing key: `base64 -w0 tessera.jks` |
| `TESSERA_KEYSTORE_PASSWORD` | Its password |

Phones only see new versions while the repository is public.

Keep the key somewhere safe. Without it no phone takes an update.

## Thanks

The layouts of the transit cards are known thanks to [Metrodroid](https://github.com/metrodroid/metrodroid) and the people behind it. No code was taken from it. The typefaces are Bricolage Grotesque and Hanken Grotesk, under the Open Font License.
