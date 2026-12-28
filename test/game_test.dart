import 'dart:math';

import 'package:bluff/core/bot.dart';
import 'package:bluff/core/cards.dart';
import 'package:bluff/core/game.dart';
import 'package:bluff/core/powers.dart';
import 'package:flutter_test/flutter_test.dart';

/// Three players a, b, c with fixed hands; a leads.
Game table({
  Map<String, List<CardId>>? hands,
  Map<String, SuperPower> supers = const {},
  Map<PowerUp, int> tray = const {},
}) {
  final ids = (hands ?? {'a': [], 'b': [], 'c': []}).keys;
  final players = [
    for (final id in ids)
      Player(id, superPower: supers[id] ?? SuperPower.xray, tray: tray),
  ];
  // Seeds are cheap: find one where `a` leads.
  for (var seed = 0; ; seed++) {
    final g = Game(players, rng: Random(seed));
    if (g.turnPlayer.id != 'a') continue;
    for (final p in players) {
      p.gift = null;
      if (hands != null) p.hand = List.of(hands[p.id]!);
    }
    return g;
  }
}

Matcher rule(String part) => throwsA(
  isA<RuleError>().having((e) => e.message, 'message', contains(part)),
);

void main() {
  final hands = {
    'a': ['7S0', '7H0', 'KS0', '2S0'],
    'b': ['7D0', '3S0', '4S0'],
    'c': ['9S0', '9H0', '5S0'],
  };

  group('turns', () {
    test('leader names a rank and followers are held to it', () {
      final g = table(hands: hands);
      expect(() => g.play('a', ['7S0'], null), rule('Say which'));
      g.play('a', ['7S0'], '7');
      expect(g.phase, Phase.claim);
      expect(() => g.play('b', ['7D0'], '7'), rule('not your turn'));
      g.closeWindow();
      expect(() => g.play('b', ['3S0'], '3'), rule('This round is Sevens'));
      g.play('b', ['3S0'], null);
      expect(g.lastPlay!.rank, '7');
      expect(g.pile, ['7S0', '3S0']);
    });

    test('rejects cards the player does not hold, repeats and big plays', () {
      final g = table(hands: hands);
      expect(() => g.play('a', ['9S0'], '9'), rule("aren't in your hand"));
      expect(() => g.play('a', ['7S0', '7S0'], '7'), rule("aren't in your"));
      expect(() => g.play('a', [], '7'), rule('Play 1 to 4'));
      expect(() => g.play('b', ['7D0'], '7'), rule('not your turn'));
      expect(() => g.pass('a'), rule('You lead'));
      expect(g.player('a').hand, hasLength(4));
    });

    test('the pile burns once everyone else passes', () {
      final g = table(hands: hands);
      g.play('a', ['KS0'], '7');
      g.closeWindow();
      g.pass('b');
      g.pass('c');
      expect(g.pile, isEmpty);
      expect(g.burned, contains('KS0'));
      expect(g.rank, isNull);
      expect(g.turnPlayer.id, 'a');
      expect(g.player('a').liesSurvived, 1);
    });
  });

  group('calling', () {
    test('a caught liar takes the pile and the caller leads', () {
      final g = table(hands: hands);
      g.play('a', ['7S0', 'KS0'], '7');
      g.call('c', g.lastPlay!.id);
      expect(g.player('a').hand, unorderedEquals(hands['a']!));
      expect(g.turnPlayer.id, 'c');
      expect(g.player('c').caught, 1);
      expect(g.pile, isEmpty);
    });

    test('a wrong call costs the caller the whole pile', () {
      final g = table(hands: hands);
      g.play('a', ['7S0', '7H0'], '7');
      g.closeWindow();
      g.play('b', ['7D0'], null);
      g.call('a');
      expect(g.player('a').hand, containsAll(['7S0', '7H0', '7D0']));
      expect(g.turnPlayer.id, 'b');
    });

    test('only the newest play can be called, and not by its owner', () {
      final g = table(hands: hands);
      expect(() => g.call('b'), rule('Nothing to call'));
      g.play('a', ['7S0'], '7');
      final old = g.lastPlay!.id;
      expect(() => g.call('a'), rule('your own cards'));
      g.closeWindow();
      g.play('b', ['3S0'], null);
      expect(() => g.call('c', old), rule('Too late'));
    });
  });

  group('going out', () {
    final short = {
      'a': ['7S0'],
      'b': ['7D0', '3S0'],
      'c': ['9S0'],
    };

    test('wins if nobody calls', () {
      final g = table(hands: short);
      g.play('a', ['7S0'], 'K');
      expect(g.phase, Phase.lastCall);
      expect(g.winnerId, isNull);
      g.closeWindow();
      expect(g.winnerId, 'a');
      expect(
        [for (final s in g.standings()) (s.player.id, s.place)],
        [('a', 1), ('c', 2), ('b', 3)],
      );
      expect(() => g.call('b'), rule('Nothing to call'));
    });

    test('wins on a wrong call, but not on a caught lie', () {
      final honest = table(hands: short)..play('a', ['7S0'], '7');
      honest.call('b');
      expect(honest.winnerId, 'a');

      final lie = table(hands: short)..play('a', ['7S0'], 'K');
      lie.call('b');
      expect(lie.winnerId, isNull);
      expect(lie.phase, Phase.turn);
      expect(lie.player('a').hand, ['7S0']);
    });
  });

  group('power-ups', () {
    final one = {for (final p in PowerUp.values) p: 2};

    test('peek shows one real card to one player only', () {
      final g = table(hands: hands, tray: one);
      g.play('a', ['7S0', 'KS0'], '7');
      g.usePowerUp('b', PowerUp.peek);
      final seen = (g.viewFor('b')['lastPlay'] as Map)['seen'] as List;
      expect(seen, hasLength(1));
      expect(['7S0', 'KS0'], contains(seen.single));
      expect((g.viewFor('c')['lastPlay'] as Map)['seen'], isEmpty);
      expect(() => g.usePowerUp('b', PowerUp.peek), rule('already looked'));
      expect(() => g.usePowerUp('a', PowerUp.peek), rule('your own'));
    });

    test('umbrella burns half the pile, and never saves the last card', () {
      final g = table(hands: hands, tray: one);
      g.usePowerUp('a', PowerUp.shield);
      g.play('a', ['7S0', 'KS0', '2S0'], '7');
      g.call('b');
      expect(g.player('a').hand, hasLength(3));
      expect(g.player('a').shield, isFalse);

      final last = table(
        hands: {
          'a': ['7S0'],
          'b': ['3S0'],
          'c': ['4S0'],
        },
        tray: one,
      );
      last.usePowerUp('a', PowerUp.shield);
      last.play('a', ['7S0'], 'K');
      last.call('b');
      expect(last.player('a').hand, ['7S0']);
      expect(last.player('a').shield, isTrue);
    });

    test('freeze skips one turn but still leaves time to call', () {
      final g = table(hands: hands, tray: one);
      g.usePowerUp('a', PowerUp.freeze, target: 'b');
      g.usePowerUp('a', PowerUp.freeze, target: 'c');
      expect(
        () => g.usePowerUp('b', PowerUp.freeze, target: 'a'),
        rule('Too late'),
      );
      g.play('a', ['KS0'], '7');
      expect(g.phase, Phase.claim);
      g.closeWindow();
      expect(g.turnPlayer.id, 'a');
      expect(g.pile, isEmpty);
      expect(g.player('b').frozen || g.player('c').frozen, isFalse);
    });

    test('swap trades one card each way', () {
      final g = table(hands: hands, tray: one);
      g.usePowerUp('a', PowerUp.swap, target: 'c', card: '2S0');
      expect(g.player('c').hand, contains('2S0'));
      expect(g.player('a').hand, isNot(contains('2S0')));
      expect(g.player('a').hand, hasLength(4));
      expect(g.player('c').hand, hasLength(3));
    });

    test('about turn sends play the other way, for three or more', () {
      final g = table(hands: hands, tray: one);
      g.play('a', ['7S0'], '7');
      g.usePowerUp('b', PowerUp.reverse);
      g.closeWindow();
      expect(g.turnPlayer.id, 'c');
      g.pass('c');
      expect(g.turnPlayer.id, 'b');
      g.pass('b');
      expect(g.pile, isEmpty);
      expect(g.turnPlayer.id, 'a');

      final two = table(
        hands: {
          'a': ['7S0', '2S0'],
          'b': ['3S0'],
        },
        tray: one,
      );
      expect(() => two.usePowerUp('a', PowerUp.reverse), rule('both ways'));
    });

    test('booby trap adds two cards for whoever picks the pile up', () {
      final g = table(hands: hands, tray: one);
      expect(() => g.usePowerUp('a', PowerUp.trap), rule('no pile'));
      g.play('a', ['KS0'], '7');
      g.usePowerUp('b', PowerUp.trap);
      expect(() => g.usePowerUp('c', PowerUp.trap), rule('already trapped'));
      final out = g.burned.length;
      g.call('c');
      expect(g.player('a').hand, hasLength(4 + Game.trapCards));
      expect(g.burned, hasLength(out - Game.trapCards));
      expect(g.trapped, isFalse);

      // Burning the pile takes the trap with it.
      g.play('c', ['9S0'], '9');
      g.usePowerUp('b', PowerUp.trap);
      g.closeWindow();
      g.pass('a');
      g.pass('b');
      expect(g.trapped, isFalse);
    });

    test('zip it stops calls until their turn, but never on last cards', () {
      final g = table(hands: hands, tray: one);
      g.usePowerUp('a', PowerUp.gag, target: 'c');
      g.play('a', ['KS0'], '7');
      expect(() => g.call('c'), rule('zipped up'));
      g.closeWindow();
      g.pass('b');
      g.call('c');
      expect(g.player('c').caught, 1);

      final last = table(
        hands: {
          'a': ['KS0'],
          'b': ['3S0'],
        },
        tray: one,
      );
      last.usePowerUp('a', PowerUp.gag, target: 'b');
      last.play('a', ['KS0'], '7');
      last.call('b');
      expect(last.winnerId, isNull);
    });

    test('double dare rules out one pass', () {
      final g = table(hands: hands, tray: one);
      g.usePowerUp('a', PowerUp.dare, target: 'b');
      g.play('a', ['7S0'], '7');
      g.closeWindow();
      expect(() => g.pass('b'), rule('dared'));
      // A clock that runs out still has to meet the dare.
      final move = Bot.timeout(g.viewFor('b'))!;
      expect(move.cards, ['7D0']);
      g.play('b', move.cards, move.rank);
      g.closeWindow();
      g.pass('c');
      g.pass('a');
      expect(g.turnPlayer.id, 'b');
    });

    test('crystal ball shows two cards to one player', () {
      final g = table(hands: hands, tray: one)..takeEvents();
      g.usePowerUp('a', PowerUp.spy, target: 'b');
      final spied = g.takeEvents().singleWhere((e) => e['type'] == 'spied');
      expect(spied['to'], 'a');
      expect(spied['cards'], hasLength(2));
      expect(hands['b'], containsAll(spied['cards']! as List));
      expect(g.player('b').hand, hasLength(3));
    });

    test('pocket hole drops a card, but not the last one', () {
      final g = table(hands: hands, tray: one);
      g.usePowerUp('a', PowerUp.hole, card: '2S0');
      expect(g.player('a').hand, isNot(contains('2S0')));
      expect(g.burned, contains('2S0'));
      g.player('a').hand = ['7S0'];
      expect(
        () => g.usePowerUp('a', PowerUp.hole, card: '7S0'),
        rule('Keep at least one'),
      );
    });

    test('stock runs down, gifts go first, and three is the limit', () {
      final g = table(hands: hands, tray: one);
      g.player('a').gift = PowerUp.shield;
      g.usePowerUp('a', PowerUp.shield);
      expect(g.takeEvents().where((e) => e['type'] == 'spent'), isEmpty);
      expect(g.player('a').tray[PowerUp.shield], 2);
      g.usePowerUp('a', PowerUp.freeze, target: 'b');
      expect(g.takeEvents().where((e) => e['type'] == 'spent'), hasLength(1));
      g.usePowerUp('a', PowerUp.freeze, target: 'c');
      expect(
        () => g.usePowerUp('a', PowerUp.swap, target: 'c', card: '2S0'),
        rule('3 power-ups per match'),
      );
      expect(
        () => table(hands: hands).usePowerUp('a', PowerUp.peek),
        rule('out of Peek'),
      );
    });

    test('a failed power costs nothing', () {
      final g = table(hands: hands, tray: one);
      expect(() => g.usePowerUp('a', PowerUp.peek), rule('no play'));
      expect(
        () => g.usePowerUp('a', PowerUp.freeze, target: 'a'),
        rule('another'),
      );
      expect(g.player('a').usesLeft, maxPowerUpsPerMatch);
      expect(g.player('a').tray[PowerUp.freeze], 2);
    });
  });

  group('supers', () {
    Game charged(SuperPower s) {
      final g = table(hands: hands, supers: {'a': s, 'b': s});
      g.player('a').charge = g.player('b').charge = fullCharge;
      return g;
    }

    test('need a full charge', () {
      final g = table(hands: hands);
      expect(() => g.useSuper('a'), rule("isn't ready"));
    });

    test('x-ray shows the whole play', () {
      final g = charged(SuperPower.xray)..play('a', ['7S0', 'KS0'], '7');
      g.useSuper('b');
      expect((g.viewFor('b')['lastPlay'] as Map)['seen'], ['7S0', 'KS0']);
      expect(g.player('b').charge, 0);
    });

    test('wildfire burns the pile and the user leads', () {
      final g = charged(SuperPower.wildfire);
      expect(() => g.useSuper('a'), rule('no pile'));
      g.play('a', ['7S0'], '7');
      g.closeWindow();
      g.useSuper('b');
      expect(g.pile, isEmpty);
      expect(g.turnPlayer.id, 'b');
      g.play('b', ['3S0'], '3');
      expect(g.lastPlay!.honest, isTrue);
    });

    test('hot potato hands over cards but cannot win the match', () {
      final g = charged(SuperPower.potato);
      g.useSuper('a', target: 'b', cards: ['2S0', 'KS0']);
      expect(g.player('b').hand, containsAll(['2S0', 'KS0']));
      g.player('a').charge = fullCharge;
      expect(
        () => g.useSuper('a', target: 'b', cards: ['7S0', '7H0']),
        rule('Keep at least one'),
      );
    });

    test('mirror sends the pile to the accuser, except on last cards', () {
      final g = charged(SuperPower.mirror)..useSuper('a');
      g.play('a', ['KS0'], '7');
      g.call('b');
      expect(g.player('b').hand, contains('KS0'));
      expect(g.turnPlayer.id, 'a');

      final last = table(
        hands: {
          'a': ['7S0'],
          'b': ['3S0'],
          'c': ['4S0'],
        },
        supers: {'a': SuperPower.mirror},
      );
      last.player('a').charge = fullCharge;
      last.useSuper('a');
      last.play('a', ['7S0'], 'K');
      last.call('b');
      expect(last.winnerId, isNull);
      expect(last.player('a').hand, ['7S0']);
    });

    test('cosmic burp feeds everyone but its owner', () {
      final g = charged(SuperPower.burp);
      final out = g.burned.length;
      g.useSuper('a');
      expect(g.player('a').hand, hasLength(4));
      expect(g.player('b').hand, hasLength(4));
      expect(g.player('c').hand, hasLength(4));
      expect(g.burned, hasLength(out - 2));
      for (final e in g.takeEvents().where((e) => e['type'] == 'burped')) {
        expect(
          g.player(e['to']! as String).hand,
          containsAll(e['cards']! as List),
        );
      }
    });

    test('tornado moves every hand one seat, the way play is going', () {
      final g = charged(SuperPower.tornado)..useSuper('a');
      expect(g.player('b').hand, hands['a']);
      expect(g.player('c').hand, hands['b']);
      expect(g.player('a').hand, hands['c']);
      g
        ..direction = -1
        ..player('a').charge = fullCharge
        ..useSuper('a');
      expect(g.player('a').hand, hands['a']);
      expect(g.turnPlayer.id, 'a');
    });

    test('mirror and umbrella are announced without saying which', () {
      final g = charged(SuperPower.mirror)..takeEvents();
      g.useSuper('a');
      expect(g.takeEvents(), [
        {'type': 'secret', 'by': 'a'},
      ]);
    });
  });

  test('a view never contains cards the player should not see', () {
    final g = Game([
      for (final id in ['a', 'b', 'c', 'd'])
        Player(id, superPower: SuperPower.xray),
    ], rng: Random(3));
    final leader = g.turnPlayer.id;
    g.play(leader, g.player(leader).hand.take(2).toList(), '5');
    for (final p in g.players) {
      final text = '${g.viewFor(p.id)}';
      for (final card in buildDeck(1)) {
        if (!p.hand.contains(card)) expect(text, isNot(contains(card)));
      }
    }
  });

  test('deals everyone the same number of cards from enough decks', () {
    for (var n = 2; n <= 8; n++) {
      for (final each in [7, 10, 13]) {
        final g = Game([
          for (var i = 0; i < n; i++) Player('$i', superPower: SuperPower.xray),
        ], cardsEach: each);
        expect(g.players.every((p) => p.hand.length == each), isTrue);
        expect(g.burned.length, greaterThanOrEqualTo(12));
      }
    }
  });

  test('300 random matches keep every card and always finish', () {
    final lengths = <int>[];
    for (var seed = 0; seed < 300; seed++) {
      final rng = Random(seed);
      final n = 2 + seed % 7;
      final g = Game([
        for (var i = 0; i < n; i++)
          Player(
            '$i',
            superPower:
                SuperPower.values[rng.nextInt(SuperPower.values.length)],
            tray: {for (final p in PowerUp.values) p: 1},
          ),
      ], rng: rng);
      final bots = {for (final p in g.players) p.id: Bot(rng)};
      final everyCard = buildDeck(g.decks)..sort();
      var moves = 0;
      while (g.phase != Phase.over) {
        expect(++moves, lessThan(3000), reason: 'seed $seed never ends');
        for (final p in g.players) {
          bots[p.id]!.observe(g.viewFor(p.id));
        }
        // Someone mashes a random power now and then.
        if (rng.nextDouble() < 0.3) {
          final p = g.players[rng.nextInt(n)]..charge = fullCharge;
          final target = '${rng.nextInt(n)}';
          try {
            if (rng.nextBool()) {
              g.useSuper(p.id, target: target, cards: p.hand.take(2).toList());
            } else {
              g.usePowerUp(
                p.id,
                PowerUp.values[rng.nextInt(PowerUp.values.length)],
                target: target,
                card: p.hand.firstOrNull,
              );
            }
          } on RuleError {
            // Expected most of the time.
          }
        }
        final caller = g.players
            .where((p) => bots[p.id]!.wantsToCall(g.viewFor(p.id), p.id))
            .firstOrNull;
        if (caller != null) {
          g.call(caller.id);
        } else if (g.phase != Phase.turn) {
          g.closeWindow();
        } else {
          final id = g.turnPlayer.id;
          final power = bots[id]!.wantsPower(g.viewFor(id), id);
          if (power?['t'] == 'super') {
            g.useSuper(
              id,
              target: power!['target'] as String?,
              cards: (power['cards']! as List).cast(),
            );
          } else if (power != null) {
            try {
              g.usePowerUp(
                id,
                PowerUp.values.byName(power['power']! as String),
                target: power['target'] as String?,
                card: power['card'] as String?,
              );
            } on RuleError {
              // Aimed at someone already frozen, zipped or dared.
            }
          }
          final move = bots[id]!.takeTurn(g.viewFor(id));
          move == null ? g.pass(id) : g.play(id, move.cards, move.rank);
        }
        final seen = [
          ...g.burned,
          ...g.pile,
          for (final p in g.players) ...p.hand,
        ]..sort();
        expect(seen, everyCard, reason: 'seed $seed lost or copied a card');
      }
      expect(g.player(g.winnerId!).hand, isEmpty);
      lengths.add(moves);
    }
    lengths.sort();
    // ignore: avoid_print
    print('moves per match: median ${lengths[150]}, longest ${lengths.last}');
  });
}
