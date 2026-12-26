# Bluff

A lying card game for iOS and Android. Everyone on the same Wi-Fi sits down at
one table, as a full-grown 3D animal in a dream.

One phone hosts; the others see the table by itself or type its four-letter
code. There is no server and no account. Two to eight players, and bots can
fill empty chairs. **Practice** plays against bots with no network at all.

## Rules

1. The leader puts down one to four cards, face down, and says what they are.
2. Going round, each player adds cards as that same rank, or passes. Nobody has
   to tell the truth.
3. Anyone may call **BLUFF!** on the last cards. If they were a lie, the liar
   takes the pile. If they were true, the caller does.
4. When everyone passes, the pile burns and the last to play leads.
5. The first to get rid of every card wins, once there has been time to call
   the last play.

Players also throw tomatoes, eggs, slippers, water balloons, cakes and roses,
use power-ups (Peek, Umbrella, Freeze, Swap) and charge one super power (X-Ray,
Wildfire, Hot Potato or Mirror) by catching lies and getting away with them.

## Running it

Needs Flutter 3.50 or later.

```sh
flutter run                          # on a connected phone
flutter test                         # rules, networking, money, every screen
flutter build apk --release
flutter build ipa --release          # on a Mac
```

The table is drawn with `flutter_scene`, which needs Vulkan on Android and
Metal on iOS. A phone that can't do that gets a flat table with the same rules,
and can play with the ones that can.

## Before release

Everything to do with money is wired up with test values.

| What | Where |
| --- | --- |
| AdMob ad unit IDs | `lib/money/config.dart` |
| AdMob app IDs | `android/app/src/main/AndroidManifest.xml`, `ios/Runner/Info.plist` |
| Consent messages (GDPR, US states, iOS tracking) | AdMob console, Privacy & messaging |
| Ad partners' `SKAdNetworkItems` | `ios/Runner/Info.plist`, listed in AdMob's iOS setup |
| Premium, a non-consumable called `bluff_premium` | App Store Connect and Google Play Console |
| Android upload key | `android/app/build.gradle.kts` |
| iOS team and bundle ID | Xcode |
| Privacy policy | Both stores require one because of the ads |

## Money

Coins are earned by playing, the daily gift, missions and watching ads. They
buy animals, card backs, power-ups and super powers, and are never sold.
Premium is a single purchase: no ads, double daily coins, the lion king, two
card backs and the golden tomato. It gives no edge at the table. Prices and
rewards are in `lib/player/catalog.dart`.

Coins and purchases are kept on the phone, so a determined player can edit
their own coins. That is harmless while coins can't be bought.

## Where things are

| | |
| --- | --- |
| `lib/core` | Rules, bots and the host's table. Plain Dart, no Flutter |
| `lib/net` | Messages, the host's server, finding tables, room codes |
| `lib/client` | One phone's view of a table, and the app's state |
| `lib/stage` | The 3D dream: animals, cards, camera, clock and moon |
| `lib/ui` | Screens, drawing and effects |
| `lib/player` | Profile, prices, missions |
| `lib/money` | Ads and the premium purchase |
| `tool/animals` | Builds every 3D model from code. See its README |
| `tool/make_sounds.py` | Makes every sound from code |

The host checks every move and only ever sends a player their own cards.
