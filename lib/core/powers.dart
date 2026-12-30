/// Power-ups are single-use items. A player owns a stock of them, may use up
/// to [maxPowerUpsPerMatch] in a match, and is dealt one free every match.
enum PowerUp {
  peek('Peek', 'See one card from the last play.', 40),
  shield('Umbrella', 'Next time you pick up the pile, half of it burns.', 60),
  freeze('Freeze', 'Pick a player. They miss their next turn.', 50),
  swap('Swap', 'Trade a card of yours for a random one of theirs.', 50),
  reverse('About Turn', 'Play goes the other way round the table.', 40),
  trap(
    'Booby Trap',
    'Whoever picks up this pile gets 2 extra cards from the black hole.',
    50,
  ),
  gag(
    'Zip It',
    "Pick a player. They can't call bluff until their next turn, "
        'except on last cards.',
    45,
  ),
  dare('Double Dare', "Pick a player. They can't pass on their next turn.", 45),
  spy('Crystal Ball', "See two cards in another player's hand.", 60),
  hole('Pocket Hole', 'On your turn, drop a card into the black hole.', 90);

  const PowerUp(this.title, this.blurb, this.price);
  final String title;
  final String blurb;
  final int price;

  /// Whether it's used on another player.
  bool get aimed => switch (this) {
    freeze || swap || gag || dare || spy => true,
    _ => false,
  };

  /// Whether one of the user's own cards goes with it.
  bool get needsCard => this == swap || this == hole;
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
  ),
  burp(
    'Cosmic Burp',
    'On your turn, the black hole spits a card back at everyone but you.',
    500,
  ),
  tornado(
    'Tornado',
    "On your turn, everyone's cards blow one seat along.",
    750,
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
