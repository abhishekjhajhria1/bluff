import 'dart:convert';
import 'dart:math';

import 'package:bluff/core/powers.dart';
import 'package:bluff/core/throwables.dart';
import 'package:bluff/player/catalog.dart';
import 'package:bluff/player/profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime now;
  late String? saved;
  Profile open() =>
      Profile.from(saved, save: (json) async => saved = json, now: () => now);

  setUp(() {
    now = DateTime(2026, 3, 1, 9);
    saved = null;
  });

  test('survives a restart, and an unreadable save', () {
    final p = open()..rename('  Asha ');
    p.buyPowerUp(PowerUp.peek);
    p.claimDaily();
    final again = open();
    expect(again.toJson(), p.toJson());
    expect(again.name, 'Asha');
    saved = '{"coins": "lots"';
    expect(open().coins, startingCoins);
  });

  test('daily bonus: once a day, grows in a row, resets after a gap', () {
    final p = open();
    expect(p.claimDaily(), 50);
    expect(p.claimDaily(), 0);
    now = now.add(const Duration(days: 1));
    expect(p.claimDaily(), 60);
    now = now.add(const Duration(days: 2));
    expect(p.claimDaily(), 50);
    for (var i = 0; i < 9; i++) {
      now = now.add(const Duration(days: 1));
      p.claimDaily();
    }
    expect(p.dailyAmount, 200);
    now = now.add(const Duration(days: 1));
    p.setPremium(true);
    expect(p.claimDaily(), 400);
  });

  test('ads pay out up to the daily limit', () {
    final p = open();
    for (var i = 0; i < adsPerDay; i++) {
      expect(p.adWatched(50), isTrue);
    }
    expect(p.adWatched(50), isFalse);
    expect(p.coins, startingCoins + adsPerDay * 50);
    now = now.add(const Duration(days: 1));
    expect(p.adsLeft, adsPerDay);
    expect(p.adWatched(50), isTrue);
    expect(p.adsLeft, adsPerDay - 1);
  });

  test('coin packs are paid for in ads, a few at a time if need be', () {
    final pouch = adPacks.firstWhere((a) => a.id == 'pouch');
    var p = open();
    expect(p.adTowards(pouch), isFalse);
    expect(p.adTowards(pouch), isFalse);
    expect(p.coins, startingCoins);
    // Two watched today, the last one tomorrow after a restart.
    now = now.add(const Duration(days: 1));
    p = open();
    expect(p.watched(pouch), 2);
    expect(p.adTowards(pouch), isTrue);
    expect(p.coins, startingCoins + pouch.coins);
    expect(p.watched(pouch), 0);

    // Ads spent on packs count towards the day's limit like any other.
    while (p.adsLeft > 0) {
      p.adTowards(pouch);
    }
    final had = p.coins, part = p.watched(pouch);
    expect(p.adTowards(pouch), isFalse);
    expect((p.coins, p.watched(pouch)), (had, part));

    // Bigger packs are never worse value.
    final each = [
      for (final a in adPacks)
        if (a.box == null) a.coins / a.ads,
    ];
    expect(each, [...each]..sort());
  });

  test('box odds add up, and boxes keep to them', () {
    for (final box in Box.values) {
      expect(box.odds.values.reduce((a, b) => a + b), 100);
      expect(box.odds.keys, containsAll(PrizeKind.values));
      const boxes = 4000;
      final p = open()..boxes[box] = boxes;
      final seen = {for (final k in PrizeKind.values) k: 0};
      final rng = Random(5);
      var paid = 0, spare = 0;
      for (var i = 0; i < boxes; i++) {
        // Owning everything would turn looks and supers into coins.
        final fresh = Profile.from(null, save: (_) async {})..boxes[box] = 1;
        for (final prize in fresh.openBox(box, rng: rng)!) {
          seen[prize.kind] = seen[prize.kind]! + 1;
        }
        final before = p.coins;
        p.openBox(box, rng: rng);
        paid += p.coins - before;
        if (p.coins > before) spare++;
      }
      final draws = boxes * box.prizes;
      for (final k in PrizeKind.values) {
        expect(
          seen[k]! / draws * 100,
          closeTo(box.odds[k]!, 2.2),
          reason: '$k',
        );
      }
      // Even with everything owned, coins alone never pay for the next box.
      expect(spare, greaterThan(0));
      expect(paid / boxes, lessThan(box.price));
      expect(p.openBox(box), isNull);
    }
  });

  test('what comes out of a box is kept and can be used', () {
    var p = open();
    expect(p.boxes[Box.odd], 1);
    expect(p.buyBox(Box.dream), isFalse);
    p.adWatched(1000);
    expect(p.buyBox(Box.dream), isTrue);
    p.boxes[Box.dream] = 60;
    final rng = Random(3), won = <Prize>[];
    while (true) {
      final prizes = p.openBox(Box.dream, rng: rng);
      if (prizes == null) break;
      won.addAll(prizes);
    }
    for (final prize in won) {
      expect(prize.title, isNotEmpty);
    }
    p = open();
    for (final f in faces.where((f) => !f.premium)) {
      expect(p.owns(faces, f.id), isTrue, reason: f.id);
    }
    expect(SuperPower.values.every(p.ownsSuper), isTrue);
    expect(p.owns(faces, 'lion'), isFalse);

    // Won throws are used up before coins are.
    final ammo = p.pockets.keys.first, coins = p.coins;
    final free = p.pockets[ammo]!;
    for (var i = 0; i < free; i++) {
      expect(p.payForThrow(ammo), isTrue);
    }
    expect(p.coins, coins);
    p.payForThrow(ammo);
    expect(p.coins, coins - ammo.price);
  });

  test('every third match and every seventh day bring a box', () {
    final p = open();
    final got = [
      for (var i = 0; i < 6; i++) p.finishMatch({'place': 2, 'humans': 2}).box,
    ];
    expect(got, [false, false, true, false, false, true]);
    expect(p.boxes[Box.odd], 3);
    for (var i = 0; i < 7; i++) {
      expect(p.dailyBox, i == 6);
      p.claimDaily();
      now = now.add(const Duration(days: 1));
    }
    expect(p.boxes[Box.odd], 4);
  });

  test('a profile saved before boxes existed still opens', () {
    final old = open().toJson()
      ..remove('boxes')
      ..remove('pockets')
      ..remove('packs')
      ..['coins'] = 77;
    saved = jsonEncode(old);
    final p = open();
    expect(p.coins, 77);
    expect(p.boxes[Box.odd], 1);
    expect(p.pockets, isEmpty);
    expect(p.adTowards(adPacks[1]), isFalse);
    expect(open().watched(adPacks[1]), 1);
  });

  test('coins never go negative and nothing is charged twice', () {
    final p = open();
    final gorilla = faces.firstWhere((f) => f.id == 'gorilla');
    expect(p.wear(faces, gorilla), isFalse);
    expect(p.face, 'tiger');
    p.adWatched(150);
    expect(p.wear(faces, gorilla), isTrue);
    expect(p.coins, 50);
    p.wear(faces, faces.first);
    expect(p.wear(faces, gorilla), isTrue);
    expect(p.coins, 50);
    expect(p.chooseSuper(SuperPower.mirror), isFalse);
    expect(p.superPower, SuperPower.xray);
  });

  test('premium looks come and go with premium', () {
    final p = open();
    final lion = faces.firstWhere((f) => f.id == 'lion');
    expect(p.wear(faces, lion), isFalse);
    expect(p.payForThrow(Throwable.goldTomato), isFalse);
    p.setPremium(true);
    expect(p.wear(faces, lion), isTrue);
    expect(p.payForThrow(Throwable.goldTomato), isTrue);
    p.setPremium(false);
    expect(p.face, 'tiger');
  });

  test('matches with people pay double matches with bots', () {
    final p = open();
    final row = {'place': 1, 'caught': 3, 'lies': 2, 'powers': 1, 'humans': 3};
    final real = p.finishMatch(row);
    expect((real.placeCoins, real.bonus), (100, 40));
    final bots = p.finishMatch({...row, 'humans': 1});
    expect((bots.placeCoins, bots.bonus), (50, 20));
    final flood = p.finishMatch({...row, 'caught': 999, 'lies': 999});
    expect(flood.bonus, 75);
    expect(p.matches, 3);
  });

  test('missions track, pay once and change daily', () {
    final p = open();
    final seen = <String>{};
    for (var i = 0; i < 14; i++) {
      final kinds = p.missions.map((m) => m.mission.kind).toSet();
      expect(kinds, hasLength(3));
      seen.add(p.missions.map((m) => m.index).join(','));
      now = now.add(const Duration(days: 1));
    }
    expect(seen.length, greaterThan(3));

    for (var i = 0; i < 12; i++) {
      p.payForThrow(Throwable.tomato);
    }
    p.openBox(Box.odd);
    p.finishMatch({
      'place': 1,
      'caught': 9,
      'lies': 9,
      'powers': 9,
      'humans': 2,
    });
    p.finishMatch({'place': 1, 'humans': 2});
    final before = p.coins;
    var paid = 0;
    for (final m in p.missions) {
      expect(m.progress, m.mission.goal);
      paid += p.claimMission(m.index);
      expect(p.claimMission(m.index), 0);
    }
    expect(p.coins, before + paid);
    now = now.add(const Duration(days: 1));
    expect(p.missions.every((m) => m.progress == 0 && !m.claimed), isTrue);
  });
}
