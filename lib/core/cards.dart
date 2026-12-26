import 'dart:math';

/// Cards are short strings such as `7H0`: rank, suit, deck number. The deck
/// number keeps cards distinct when two decks are shuffled together.
typedef CardId = String;

const ranks = ['A', '2', '3', '4', '5', '6', '7', '8', '9', 'T', 'J', 'Q', 'K'];
const suits = ['S', 'H', 'D', 'C'];

const _plural = {
  'A': 'Aces',
  '2': 'Twos',
  '3': 'Threes',
  '4': 'Fours',
  '5': 'Fives',
  '6': 'Sixes',
  '7': 'Sevens',
  '8': 'Eights',
  '9': 'Nines',
  'T': 'Tens',
  'J': 'Jacks',
  'Q': 'Queens',
  'K': 'Kings',
};

const _singular = {
  'A': 'Ace',
  '2': 'Two',
  '3': 'Three',
  '4': 'Four',
  '5': 'Five',
  '6': 'Six',
  '7': 'Seven',
  '8': 'Eight',
  '9': 'Nine',
  'T': 'Ten',
  'J': 'Jack',
  'Q': 'Queen',
  'K': 'King',
};

String rankOf(CardId card) => card[0];
String suitOf(CardId card) => card[1];

/// What is printed on the card corner: `10` rather than the internal `T`.
String rankLabel(String rank) => rank == 'T' ? '10' : rank;

/// "Seven" or "Sevens".
String rankName(String rank, int count) =>
    (count == 1 ? _singular : _plural)[rank]!;

/// "1 Seven", "3 Sevens".
String claimText(int count, String rank) => '$count ${rankName(rank, count)}';

List<CardId> buildDeck(int decks) => [
  for (var d = 0; d < decks; d++)
    for (final s in suits)
      for (final r in ranks) '$r$s$d',
];

/// Sorts a hand by rank, then suit, the way most people hold their cards.
List<CardId> sortHand(Iterable<CardId> hand) {
  int key(CardId c) =>
      ranks.indexOf(rankOf(c)) * 100 +
      suits.indexOf(suitOf(c)) * 10 +
      int.parse(c.substring(2));
  return hand.toList()..sort((a, b) => key(a) - key(b));
}

/// Shuffles in place with the given generator and returns the same list.
List<T> shuffled<T>(List<T> items, Random rng) => items..shuffle(rng);
