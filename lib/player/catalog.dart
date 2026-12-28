import '../core/powers.dart';
import '../core/throwables.dart';

/// Looks a player can wear. None of them change the odds.
class LookItem {
  const LookItem(this.id, this.title, {this.price = 0, this.premium = false});
  final String id;
  final String title;
  final int price;
  final bool premium;

  bool get free => price == 0 && !premium;
}

const faces = [
  LookItem('tiger', 'Tiger'),
  LookItem('elephant', 'Elephant'),
  LookItem('bear', 'Bear'),
  LookItem('fox', 'Fox'),
  LookItem('gorilla', 'Gorilla', price: 300),
  LookItem('panda', 'Panda', price: 400),
  LookItem('crocodile', 'Crocodile', price: 600),
  LookItem('lion', 'Lion king', premium: true),
];

const backs = [
  LookItem('sunburst', 'Sunburst'),
  LookItem('checks', 'Checks'),
  LookItem('waves', 'Waves', price: 200),
  LookItem('eyes', 'Watching eyes', price: 350),
  LookItem('peacock', 'Peacock', price: 500),
  LookItem('gold', 'Gold leaf', premium: true),
  LookItem('midnight', 'Midnight', premium: true),
];

const startingCoins = 200;

/// Dealt to every new player so they can try the shop's powers.
const startingTray = {PowerUp.peek: 2, PowerUp.freeze: 1};

const adsPerDay = 12;

/// Something paid for by watching ads, never with money. Each ad is asked for
/// separately, and unfinished packs wait for as long as it takes.
class AdPack {
  const AdPack(this.id, this.title, this.ads, {this.coins = 0, this.box});
  final String id;
  final String title;
  final int ads;
  final int coins;
  final Box? box;
}

const adPacks = [
  AdPack('handful', 'Handful', 1, coins: 60),
  AdPack('pouch', 'Pouch', 3, coins: 210),
  AdPack('chest', 'Chest', 6, coins: 500),
  AdPack('oddbox', 'Odd Box', 2, box: Box.odd),
];

enum PrizeKind { ammo, power, coins, look, superPower }

/// Mystery boxes. The app shows these odds before every purchase, so changing
/// them here changes what players are told.
enum Box {
  odd(
    'Odd Box',
    120,
    prizes: 2,
    odds: {
      PrizeKind.ammo: 36,
      PrizeKind.coins: 30,
      PrizeKind.power: 28,
      PrizeKind.look: 5,
      PrizeKind.superPower: 1,
    },
    ammo: 5,
    powers: 1,
    coins: (30, 90),
  ),
  dream(
    'Dream Box',
    400,
    prizes: 3,
    odds: {
      PrizeKind.power: 29,
      PrizeKind.coins: 25,
      PrizeKind.ammo: 22,
      PrizeKind.look: 18,
      PrizeKind.superPower: 6,
    },
    ammo: 8,
    powers: 2,
    coins: (100, 250),
  );

  const Box(
    this.title,
    this.price, {
    required this.prizes,
    required this.odds,
    required this.ammo,
    required this.powers,
    required this.coins,
  });
  final String title;
  final int price;

  /// How many things come out.
  final int prizes;

  /// Percent chance of each kind, for every prize separately.
  final Map<PrizeKind, int> odds;

  final int ammo;
  final int powers;
  final (int, int) coins;

  String get model => '${name}box';

  String describe(PrizeKind kind) => switch (kind) {
    PrizeKind.ammo => '$ammo free throws of one thing',
    PrizeKind.power => powers == 1 ? 'A power-up' : '$powers of a power-up',
    PrizeKind.coins => '${coins.$1} to ${coins.$2} coins',
    PrizeKind.look => 'An animal or card back you lack',
    PrizeKind.superPower => 'A super you lack',
  };
}

/// Paid instead when there is no look or super left to win.
const nothingLeftCoins = 150;

/// Finished matches per free [Box.odd].
const matchesPerBox = 3;

/// One thing out of a box. [id] names the look, power or throwable.
class Prize {
  const Prize(this.kind, {this.id = '', this.count = 1});
  final PrizeKind kind;
  final String id;
  final int count;

  String get title => switch (kind) {
    PrizeKind.coins => '$count coins',
    PrizeKind.ammo => '$count × ${Throwable.values.byName(id).title}',
    PrizeKind.power =>
      count == 1
          ? PowerUp.values.byName(id).title
          : '$count × ${PowerUp.values.byName(id).title}',
    PrizeKind.superPower => SuperPower.values.byName(id).title,
    PrizeKind.look => [...faces, ...backs].firstWhere((l) => l.id == id).title,
  };

  /// Looks and supers are what people open boxes for.
  bool get rare => kind == PrizeKind.look || kind == PrizeKind.superPower;
}

/// Coins for daily visits in a row. Day 7 repeats while the streak lasts.
const dailyCoins = [50, 60, 70, 80, 90, 100, 200];

enum MissionKind { matches, wins, caught, lies, powers, throws, boxes }

class Mission {
  const Mission(this.kind, this.goal, this.coins, this.title);
  final MissionKind kind;
  final int goal;
  final int coins;
  final String title;
}

/// Three are picked a day, stepping through the list. A length that three
/// doesn't divide keeps the trios changing.
const missionPool = [
  Mission(MissionKind.caught, 3, 60, 'Catch 3 lies'),
  Mission(MissionKind.lies, 4, 60, 'Get away with 4 lies'),
  Mission(MissionKind.matches, 2, 50, 'Finish 2 matches'),
  Mission(MissionKind.wins, 1, 80, 'Win a match'),
  Mission(MissionKind.powers, 3, 50, 'Use 3 powers'),
  Mission(MissionKind.throws, 5, 30, 'Throw 5 things at people'),
  Mission(MissionKind.caught, 6, 100, 'Catch 6 lies'),
  Mission(MissionKind.powers, 6, 90, 'Use 6 powers'),
  Mission(MissionKind.boxes, 1, 40, 'Open a box'),
  Mission(MissionKind.throws, 12, 60, 'Throw 12 things at people'),
];
