import 'dart:math';

import 'cards.dart';
import 'powers.dart';

/// Thrown when a player tries something the rules do not allow. The message is
/// shown to that player.
class RuleError implements Exception {
  RuleError(this.message);
  final String message;
  @override
  String toString() => message;
}

enum Phase {
  /// Cards were just played. Anyone but the player may call bluff; nobody else
  /// can act until the host closes the window.
  claim,

  /// Like [claim], but the player has no cards left and wins if nobody calls.
  lastCall,

  /// Someone's turn to play, pass or call. Others may still call.
  turn,
  over,
}

class Player {
  Player(this.id, {required this.superPower, Map<PowerUp, int>? tray})
    : tray = {for (final p in PowerUp.values) p: max(0, tray?[p] ?? 0)};

  final String id;
  final SuperPower superPower;

  /// Power-ups the player brought from their own stock.
  final Map<PowerUp, int> tray;

  /// The free power-up dealt at the start, until it is used.
  PowerUp? gift;

  List<CardId> hand = [];
  int usesLeft = maxPowerUpsPerMatch;
  int charge = 0;
  bool shield = false;
  bool mirror = false;
  bool frozen = false;

  /// Can't call until their next turn.
  bool gagged = false;

  /// Can't pass on their next turn.
  bool dared = false;

  // Tallies for rewards.
  int caught = 0;
  int liesSurvived = 0;
  int powersUsed = 0;
  int actions = 0;

  void addCharge(int amount) => charge = min(fullCharge, charge + amount);
}

class Play {
  Play(this.id, this.by, this.cards, this.rank);
  final int id;
  final String by;
  final List<CardId> cards;
  final String rank;

  /// Cards each player has seen with Peek or X-Ray.
  final Map<String, List<CardId>> seenBy = {};

  bool get honest => cards.every((c) => rankOf(c) == rank);
}

/// The rules of Bluff, with no timers, networking or UI.
///
/// The leader plays 1-4 cards face down and names any rank. Everyone after
/// them adds cards of that same rank or passes, and may lie. Whoever loses a
/// call takes the pile. When everyone passes, the pile burns and the last
/// person to play leads again. First to run out of cards wins.
class Game {
  Game(
    List<Player> players, {
    Random? rng,
    this.powersOn = true,
    this.cardsEach = 10,
  }) : players = List.unmodifiable(players),
       _rng = rng ?? Random.secure() {
    if (players.length < 2 || players.length > maxPlayers) {
      throw ArgumentError('Bluff needs 2 to $maxPlayers players');
    }
    // Leaving some cards out of play is deliberate: with every card dealt, two
    // players could work out each other's hands exactly. At least 12 stay out.
    decks = ((players.length * cardsEach + 12) / 52).ceil();
    final deck = shuffled(buildDeck(decks), _rng);
    for (final p in players) {
      p.hand = sortHand(deck.take(cardsEach));
      deck.removeRange(0, cardsEach);
    }
    burned = deck;
    // About Turn means nothing with two players, so it isn't dealt to them.
    final gifts = PowerUp.values
        .where((p) => p != PowerUp.reverse || players.length > 2)
        .toList();
    for (final p in players) {
      if (powersOn) p.gift = gifts[_rng.nextInt(gifts.length)];
    }
    _turn = _rng.nextInt(players.length);
  }

  static const maxPlayers = 8;
  static const maxCardsPerPlay = 4;

  final List<Player> players;
  final bool powersOn;
  final int cardsEach;
  final Random _rng;

  late final int decks;

  /// Cards out of play: never dealt, or burned with the pile.
  late List<CardId> burned;
  List<CardId> pile = [];

  /// The pile is booby trapped.
  bool trapped = false;
  static const trapCards = 2;

  /// Which way play goes: 1 for clockwise, -1 for the other way.
  int direction = 1;
  Play? lastPlay;
  String? rank;
  Phase phase = Phase.turn;
  String? winnerId;

  /// Changes whenever the clock should restart.
  int step = 0;

  late int _turn;
  int _plays = 0;
  final List<Map<String, Object?>> _events = [];

  Player get turnPlayer => players[_turn];

  Player player(String id) => players.firstWhere((p) => p.id == id);

  /// Events since the last call, for animation and the ticker. An event with a
  /// `to` key is private to that player.
  List<Map<String, Object?>> takeEvents() {
    final out = List.of(_events);
    _events.clear();
    return out;
  }

  void play(String id, List<CardId> cards, String? named) {
    final p = _requireTurn(id);
    if (cards.isEmpty || cards.length > maxCardsPerPlay) {
      throw RuleError('Play 1 to $maxCardsPerPlay cards.');
    }
    if (cards.toSet().length != cards.length || !cards.every(p.hand.contains)) {
      throw RuleError("Those cards aren't in your hand.");
    }
    final claim = rank ?? named;
    if (claim == null || !ranks.contains(claim)) {
      throw RuleError('Say which cards they are.');
    }
    if (named != null && named != claim) {
      throw RuleError('This round is ${rankName(claim, 2)}.');
    }
    _lastPlaySurvived();
    p.hand.removeWhere(cards.contains);
    p.dared = false;
    p.actions++;
    pile.addAll(cards);
    rank = claim;
    lastPlay = Play(++_plays, id, List.of(cards), claim);
    phase = p.hand.isEmpty ? Phase.lastCall : Phase.claim;
    step++;
    _event('play', {'by': id, 'count': cards.length, 'rank': claim});
  }

  void pass(String id) {
    final p = _requireTurn(id);
    if (lastPlay == null) throw RuleError('You lead this round. Play a card.');
    if (p.dared) throw RuleError('You were dared. No passing this time.');
    p.actions++;
    _event('pass', {'by': id});
    _advance();
  }

  /// [playId] guards against calling a play that was covered a moment ago.
  void call(String id, [int? playId]) {
    final play = lastPlay;
    if (phase == Phase.over || play == null) {
      throw RuleError('Nothing to call.');
    }
    if (playId != null && playId != play.id) {
      throw RuleError('Too late, the next cards are down.');
    }
    if (play.by == id) throw RuleError("You can't call your own cards.");

    final caller = player(id);
    if (caller.gagged && phase != Phase.lastCall) {
      throw RuleError("You're zipped up until your next turn.");
    }
    final claimant = player(play.by);
    final goingOut = claimant.hand.isEmpty;
    final honest = play.honest;
    final mirrored = !honest && claimant.mirror && !goingOut;
    if (mirrored) claimant.mirror = false;
    final loser = honest || mirrored ? caller : claimant;

    var taken = pile;
    final pileSize = pile.length;
    pile = [];
    final shielded = loser.shield && taken.length > 1;
    if (shielded) {
      loser.shield = false;
      shuffled(taken, _rng);
      final keep = (taken.length / 2).ceil();
      burned.addAll(taken.skip(keep));
      taken = taken.take(keep).toList();
    }
    final extra = trapped ? _fromHole(trapCards) : const <CardId>[];
    trapped = false;
    loser.hand = sortHand([...loser.hand, ...taken, ...extra]);

    caller.dared = false;
    caller.actions++;
    if (honest) {
      claimant.addCharge(30);
    } else {
      caller.caught++;
      caller.addCharge(40);
    }
    loser.addCharge(20);

    lastPlay = null;
    rank = null;
    _event('call', {
      'by': id,
      'against': play.by,
      'cards': play.cards,
      'rank': play.rank,
      'honest': honest,
      'loser': loser.id,
      'taken': taken.length + extra.length,
      'pile': pileSize,
      'mirrored': mirrored,
      'shielded': shielded,
      'extra': extra.length,
    });

    if (honest && goingOut) {
      _win(claimant);
    } else {
      phase = Phase.turn;
      _giveTurn(players.indexOf(honest || mirrored ? claimant : caller));
    }
  }

  /// Ends the claim window: play moves on, or the player who went out wins.
  void closeWindow() {
    switch (phase) {
      case Phase.lastCall:
        final winner = player(lastPlay!.by);
        _lastPlaySurvived();
        _win(winner);
      case Phase.claim:
        phase = Phase.turn;
        _advance();
      case Phase.turn || Phase.over:
        break;
    }
  }

  void usePowerUp(String id, PowerUp power, {String? target, CardId? card}) {
    final p = _requirePowers(id);
    final fromGift = p.gift == power;
    if (!fromGift && (p.tray[power] ?? 0) == 0) {
      throw RuleError("You're out of ${power.title}.");
    }
    if (p.usesLeft == 0) {
      throw RuleError('$maxPowerUpsPerMatch power-ups per match, all used.');
    }
    switch (power) {
      case PowerUp.peek:
        final play = _requireSomeoneElsesPlay(id);
        if (play.seenBy.containsKey(id)) {
          throw RuleError('You already looked at these.');
        }
        play.seenBy[id] = [play.cards[_rng.nextInt(play.cards.length)]];
      case PowerUp.shield:
        if (p.shield) throw RuleError('Your Umbrella is already up.');
        p.shield = true;
      case PowerUp.freeze:
        final t = _requireWaiting(id, target);
        if (t.frozen) throw RuleError('They are already frozen.');
        t.frozen = true;
      case PowerUp.swap:
        _requireTurn(id);
        final t = _requireTarget(id, target);
        if (card == null || !p.hand.contains(card)) {
          throw RuleError('Pick one of your cards to trade.');
        }
        final got = t.hand[_rng.nextInt(t.hand.length)];
        p.hand = sortHand([...p.hand.where((c) => c != card), got]);
        t.hand = sortHand([...t.hand.where((c) => c != got), card]);
        _event('swapped', {'to': id, 'with': t.id, 'gave': card, 'got': got});
        _event('swapped', {'to': t.id, 'with': id, 'gave': got, 'got': card});
      case PowerUp.reverse:
        if (players.length < 3) {
          throw RuleError('With two of you, both ways round are the same.');
        }
        direction = -direction;
      case PowerUp.trap:
        if (pile.isEmpty) throw RuleError('There is no pile to trap.');
        if (trapped) throw RuleError('This pile is already trapped.');
        trapped = true;
      case PowerUp.gag:
        final t = _requireWaiting(id, target);
        if (t.gagged) throw RuleError('They are already zipped up.');
        t.gagged = true;
      case PowerUp.dare:
        final t = _requireWaiting(id, target);
        if (t.dared) throw RuleError('They are already dared.');
        t.dared = true;
      case PowerUp.spy:
        final t = _requireTarget(id, target);
        if (t.hand.isEmpty) throw RuleError('They have no cards to see.');
        final seen = shuffled(List.of(t.hand), _rng).take(2).toList();
        _event('spied', {'to': id, 'with': t.id, 'cards': seen});
      case PowerUp.hole:
        _requireTurn(id);
        if (card == null || !p.hand.contains(card)) {
          throw RuleError('Pick a card to drop.');
        }
        if (p.hand.length < 2) throw RuleError('Keep at least one card.');
        p.hand.remove(card);
        burned.add(card);
    }
    p.usesLeft--;
    p.powersUsed++;
    if (fromGift) {
      p.gift = null;
    } else {
      p.tray[power] = p.tray[power]! - 1;
      _event('spent', {'to': id, 'power': power.name});
    }
    // An armed Umbrella stays secret: the table only learns something is up.
    if (power == PowerUp.shield) {
      _event('secret', {'by': id});
    } else {
      _event('power', {'by': id, 'power': power.name, 'target': target});
    }
  }

  void useSuper(String id, {String? target, List<CardId> cards = const []}) {
    final p = _requirePowers(id);
    if (p.charge < fullCharge) throw RuleError("Your super isn't ready.");
    switch (p.superPower) {
      case SuperPower.xray:
        final play = _requireSomeoneElsesPlay(id);
        play.seenBy[id] = List.of(play.cards);
      case SuperPower.wildfire:
        _requireTurn(id);
        if (pile.isEmpty) throw RuleError('There is no pile to burn.');
        _burnPile();
        step++;
      case SuperPower.potato:
        _requireTurn(id);
        final t = _requireTarget(id, target);
        if (cards.isEmpty ||
            cards.length > 2 ||
            cards.toSet().length != cards.length ||
            !cards.every(p.hand.contains)) {
          throw RuleError('Pick one or two cards to throw.');
        }
        if (cards.length >= p.hand.length) {
          throw RuleError('Keep at least one card.');
        }
        p.hand.removeWhere(cards.contains);
        t.hand = sortHand([...t.hand, ...cards]);
        _event('received', {'to': t.id, 'by': id, 'cards': List.of(cards)});
      case SuperPower.mirror:
        if (p.mirror) throw RuleError('Your Mirror is already up.');
        p.mirror = true;
      case SuperPower.burp:
        _requireTurn(id);
        for (final t in players) {
          if (t == p) continue;
          final got = _fromHole(1);
          t.hand = sortHand([...t.hand, ...got]);
          _event('burped', {'to': t.id, 'by': id, 'cards': got});
        }
      case SuperPower.tornado:
        _requireTurn(id);
        final n = players.length;
        final hands = [for (final t in players) t.hand];
        for (var i = 0; i < n; i++) {
          players[(i + direction) % n].hand = hands[i];
          _event('blown', {'to': players[i].id, 'by': id});
        }
    }
    p.charge = 0;
    p.powersUsed++;
    if (p.superPower == SuperPower.mirror) {
      _event('secret', {'by': id});
    } else {
      _event('super', {
        'by': id,
        'power': p.superPower.name,
        'target': target,
        'count': cards.length,
      });
    }
  }

  /// Everything player [id] is allowed to know, and nothing else.
  Map<String, Object?> viewFor(String id) {
    final me = player(id);
    final play = lastPlay;
    return {
      'phase': phase.name,
      'turn': phase == Phase.turn ? turnPlayer.id : null,
      'rank': rank,
      'pile': pile.length,
      'burned': burned.length,
      'decks': decks,
      'powersOn': powersOn,
      'direction': direction,
      'trapped': trapped,
      'winner': winnerId,
      'lastPlay': play == null
          ? null
          : {
              'id': play.id,
              'by': play.by,
              'count': play.cards.length,
              'rank': play.rank,
              'seen': play.seenBy[id] ?? const <String>[],
            },
      'counts': {for (final p in players) p.id: p.hand.length},
      'frozen': [
        for (final p in players)
          if (p.frozen) p.id,
      ],
      'gagged': [
        for (final p in players)
          if (p.gagged) p.id,
      ],
      'me': {
        'hand': List.of(me.hand),
        'tray': {for (final e in me.tray.entries) e.key.name: e.value},
        'gift': me.gift?.name,
        'usesLeft': me.usesLeft,
        'charge': me.charge,
        'super': me.superPower.name,
        'shield': me.shield,
        'mirror': me.mirror,
        'gagged': me.gagged,
        'dared': me.dared,
      },
    };
  }

  /// Winner first, then fewest cards. Equal hands share a place.
  List<({Player player, int place})> standings() {
    final sorted = players.toList()
      ..sort((a, b) {
        if (a.id == winnerId) return -1;
        if (b.id == winnerId) return 1;
        return a.hand.length - b.hand.length;
      });
    final out = <({Player player, int place})>[];
    for (var i = 0; i < sorted.length; i++) {
      final ties = i > 1 && sorted[i].hand.length == sorted[i - 1].hand.length;
      out.add((player: sorted[i], place: ties ? out.last.place : i + 1));
    }
    return out;
  }

  // ---------------------------------------------------------------- internals

  void _event(String type, Map<String, Object?> data) =>
      _events.add({'type': type, ...data});

  Player _requireTurn(String id) {
    if (phase == Phase.over) throw RuleError('The match is over.');
    if (phase != Phase.turn || turnPlayer.id != id) {
      throw RuleError("It's not your turn yet.");
    }
    return turnPlayer;
  }

  Player _requirePowers(String id) {
    if (!powersOn) throw RuleError('Powers are off at this table.');
    if (phase == Phase.over) throw RuleError('The match is over.');
    return player(id);
  }

  Play _requireSomeoneElsesPlay(String id) {
    final play = lastPlay;
    if (play == null) throw RuleError('There is no play to look at.');
    if (play.by == id) throw RuleError('Those are your own cards.');
    return play;
  }

  Player _requireTarget(String id, String? target) {
    final t = players.where((p) => p.id == target && p.id != id).firstOrNull;
    if (t == null) throw RuleError('Pick another player.');
    return t;
  }

  /// Someone else, whose turn hasn't started yet.
  Player _requireWaiting(String id, String? target) {
    final t = _requireTarget(id, target);
    if (phase == Phase.turn && t == turnPlayer) {
      throw RuleError("Too late, it's already their turn.");
    }
    return t;
  }

  /// Takes up to [count] random cards back out of the black hole.
  List<CardId> _fromHole(int count) => [
    for (var i = 0; i < count && burned.isNotEmpty; i++)
      burned.removeAt(_rng.nextInt(burned.length)),
  ];

  /// The last play can no longer be called, so a lie in it has paid off.
  void _lastPlaySurvived() {
    final play = lastPlay;
    if (play == null) return;
    if (!play.honest) {
      final p = player(play.by);
      p.liesSurvived++;
      p.addCharge(20);
      _event('gotAway', {'to': p.id});
    }
    lastPlay = null;
  }

  void _burnPile() {
    _lastPlaySurvived();
    _event('burn', {'count': pile.length});
    burned.addAll(pile);
    pile = [];
    trapped = false;
    rank = null;
  }

  void _advance() => _giveTurn((_turn + direction) % players.length);

  /// Hands the turn to [index], skipping frozen players. If it comes back to
  /// whoever played last, everyone had their chance and the pile burns.
  void _giveTurn(int index) {
    var i = index;
    while (true) {
      final p = players[i];
      if (lastPlay?.by == p.id) _burnPile();
      p.gagged = false;
      if (!p.frozen) break;
      p.frozen = false;
      _event('skipped', {'by': p.id});
      i = (i + direction) % players.length;
    }
    _turn = i;
    step++;
  }

  void _win(Player p) {
    winnerId = p.id;
    phase = Phase.over;
    step++;
    _event('win', {'by': p.id});
  }
}
