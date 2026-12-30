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

Everyone gets a free power-up each match and can bring more:

| Power-up | |
| --- | --- |
| Peek | See one card from the last play |
| Umbrella | Half the next pile you pick up burns |
| Freeze | A player misses their next turn |
| Swap | Trade a card for a random one of theirs |
| About Turn | Play goes the other way round |
| Booby Trap | Whoever picks up this pile gets 2 extra cards |
| Zip It | A player can't call bluff until their next turn |
| Double Dare | A player can't pass on their next turn |
| Crystal Ball | See two cards in someone's hand |
| Pocket Hole | Drop a card of yours into the black hole |

Each player also brings one super power, which charges as they lie, catch liars
and pick up the pile: X-Ray, Wildfire, Hot Potato, Mirror, Cosmic Burp or
Tornado.

None of the rest touches the rules. There are sixteen things to throw at each
other, from tomatoes to an anvil, and each does something of its own when it
lands. The smiley makes your own animal laugh, sweat, wave, dance, cry, rage,
yawn or blow a kiss, whether you mean it or not.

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

Coins are earned by playing, the daily gift and missions, or bought with ads:

| Pack | Price |
| --- | --- |
| 60 coins | 1 ad |
| 210 coins | 3 ads |
| 500 coins | 6 ads |
| An Odd Box | 2 ads |

Players start every ad themselves, a half-paid pack keeps until they come back,
and 12 ads a day is the most anyone can watch. After a match, an ad also doubles
its coins. Coins are never sold for money.

They buy animals, card backs, power-ups, super powers, things to throw and
mystery boxes. The Odd Box (120 coins) has two prizes and the Dream Box (400)
has three. A free Odd Box comes with the first launch, every third match and
every seventh day in a row.

Premium is a single purchase: no ads between matches, double daily coins, the
lion king, two card backs and the golden tomato. It gives no edge at the table.

Prices, rewards and box odds are all in `lib/player/catalog.dart`. The shop
reads the odds from there, so what players are told is always what they get.
Apple and Google both want the odds of random items shown, and AdMob wants them
shown before an ad that pays for one: keep them on the screen.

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
