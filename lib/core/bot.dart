import 'dart:math';

import 'cards.dart';
import 'game.dart';

/// Decides moves from a player's own view of the table, the same map a human
/// client receives, so bots can't see anything a person couldn't.
class Bot {
  Bot(this.rng, {double? nerve})
    : nerve = nerve ?? 0.25 + rng.nextDouble() * 0.5;

  final Random rng;

  /// 0 plays it straight, 1 lies and accuses freely.
  final double nerve;

  /// Cards claimed since the pile last emptied, to spot "five aces".
  int _claimed = 0;
  int _lastPlayId = 0;

  /// Call with every new view so the bot can keep count.
  void observe(Map<String, Object?> view) {
    final play = view['lastPlay'] as Map?;
    if (play == null) {
      if (view['pile'] == 0) _claimed = 0;
    } else if (play['id'] != _lastPlayId) {
      _lastPlayId = play['id'] as int;
      _claimed += play['count'] as int;
    }
  }

  /// Whether to call bluff on the last play right now.
  bool wantsToCall(Map<String, Object?> view, String myId) {
    final play = view['lastPlay'] as Map?;
    if (play == null || play['by'] == myId) return false;
    final suspicion = _suspicion(view, play);
    if (suspicion >= 1) return true;
    if (view['phase'] == 'lastCall') {
      // Doing nothing loses, so almost any doubt is worth a call.
      return rng.nextDouble() < 0.35 + suspicion;
    }
    final pile = view['pile'] as int;
    // A big pile makes being wrong expensive.
    final caution = pile / 40;
    return rng.nextDouble() < (suspicion - 0.25 - caution) * (0.3 + nerve);
  }

  /// 0 to 1: how unlikely the last claim looks from this hand.
  double _suspicion(Map<String, Object?> view, Map play) {
    final hand = _hand(view);
    final rank = play['rank'] as String;
    final total = 4 * (view['decks'] as int);
    final mine = hand.where((c) => rankOf(c) == rank).length;
    if (mine + (play['count'] as int) > total) return 1;
    if (mine + _claimed > total) return 0.8;
    final left = total - mine;
    return ((play['count'] as int) - 1) * 0.18 +
        (_claimed / left) * 0.35 +
        (mine / total) * 0.4;
  }

  ({List<CardId> cards, String? rank})? takeTurn(Map<String, Object?> view) {
    final hand = _hand(view);
    final byRank = <String, List<CardId>>{};
    for (final c in hand) {
      byRank.putIfAbsent(rankOf(c), () => []).add(c);
    }
    final rank = view['rank'] as String?;

    if (rank == null) {
      final best = byRank.entries.reduce(
        (a, b) => b.value.length > a.value.length ? b : a,
      );
      final cards = best.value.take(Game.maxCardsPerPlay).toList();
      // Slip an odd card in with the real ones.
      if (cards.length < Game.maxCardsPerPlay &&
          hand.length > cards.length &&
          rng.nextDouble() < nerve * 0.6) {
        cards.add(_junk(hand, best.key, 1).first);
      }
      return (cards: cards, rank: best.key);
    }

    final real = byRank[rank] ?? const [];
    if (real.isNotEmpty) {
      final cards = real.take(Game.maxCardsPerPlay).toList();
      if (cards.length < 3 &&
          hand.length > cards.length &&
          rng.nextDouble() < nerve * 0.4) {
        cards.add(_junk(hand, rank, 1).first);
      }
      return (cards: cards, rank: rank);
    }
    final pile = view['pile'] as int;
    final lieChance = nerve * (pile < 8 ? 0.9 : 0.45);
    if (rng.nextDouble() < lieChance) {
      final n = min(hand.length, rng.nextDouble() < 0.65 ? 1 : 2);
      return (cards: _junk(hand, rank, n), rank: rank);
    }
    return null;
  }

  /// The safest move, for someone whose clock ran out: pass, or lead one
  /// honest card.
  static ({List<CardId> cards, String? rank})? timeout(
    Map<String, Object?> view,
  ) {
    if (view['rank'] != null) return null;
    final card = _hand(view).first;
    return (cards: [card], rank: rankOf(card));
  }

  static List<CardId> _hand(Map<String, Object?> view) =>
      ((view['me'] as Map)['hand'] as List).cast<CardId>();

  /// Cards that aren't [rank], loneliest ranks first.
  List<CardId> _junk(List<CardId> hand, String rank, int n) {
    int same(CardId c) => hand.where((o) => rankOf(o) == rankOf(c)).length;
    final others = hand.where((c) => rankOf(c) != rank).toList()
      ..shuffle(rng)
      ..sort((a, b) => same(a) - same(b));
    return others.take(n).toList();
  }
}
