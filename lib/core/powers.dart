/// Power-ups are single-use items. A player owns a stock of them, may use up
/// to [maxPowerUpsPerMatch] in a match, and is dealt one free every match.
enum PowerUp {
  peek('Peek', 'See one card from the last play.', 40),
  shield('Umbrella', 'Next time you pick up the pile, half of it burns.', 60),
  freeze('Freeze', 'Pick a player. They miss their next turn.', 50),
  swap('Swap', 'Trade a card of yours for a random one of theirs.', 50);

  const PowerUp(this.title, this.blurb, this.price);
  final String title;
  final String blurb;
  final int price;
}

/// Every player brings one super power. It charges during the match from
/// catching lies, telling lies that survive, and picking up the pile.
enum SuperPower {
  xray('X-Ray', 'See every card in the last play.', 0),
  wildfire(
    'Wildfire',
    'Burn the whole pile on your turn, then lead a new round.',
    300,
  ),
  potato(
    'Hot Potato',
    'On your turn, throw up to two of your cards at any player.',
    450,
  ),
  mirror(
    'Mirror',
    'Next time you are caught, your accuser takes the pile. '
        'Not on your last cards.',
    600,
  );

  const SuperPower(this.title, this.blurb, this.price);
  final String title;
  final String blurb;

  /// Coins to unlock. Zero means everyone has it.
  final int price;
}

const maxPowerUpsPerMatch = 3;
const fullCharge = 100;

T? enumByName<T extends Enum>(List<T> values, Object? name) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return null;
}
