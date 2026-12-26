import '../core/powers.dart';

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

const adReward = 50;
const adsPerDay = 8;

/// Coins for daily visits in a row. Day 7 repeats while the streak lasts.
const dailyCoins = [50, 60, 70, 80, 90, 100, 200];

enum MissionKind { matches, wins, caught, lies, powers, throws }

class Mission {
  const Mission(this.kind, this.goal, this.coins, this.title);
  final MissionKind kind;
  final int goal;
  final int coins;
  final String title;
}

const missionPool = [
  Mission(MissionKind.caught, 3, 60, 'Catch 3 lies'),
  Mission(MissionKind.lies, 4, 60, 'Get away with 4 lies'),
  Mission(MissionKind.matches, 2, 50, 'Finish 2 matches'),
  Mission(MissionKind.wins, 1, 80, 'Win a match'),
  Mission(MissionKind.powers, 3, 50, 'Use 3 powers'),
  Mission(MissionKind.throws, 5, 30, 'Throw 5 things at people'),
  Mission(MissionKind.caught, 6, 100, 'Catch 6 lies'),
];
