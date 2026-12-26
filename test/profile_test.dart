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
      expect(p.adWatched(adReward), isTrue);
    }
    expect(p.adWatched(adReward), isFalse);
    expect(p.coins, startingCoins + adsPerDay * adReward);
    now = now.add(const Duration(days: 1));
    expect(p.adsLeft, adsPerDay);
    expect(p.adWatched(adReward), isTrue);
    expect(p.adsLeft, adsPerDay - 1);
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

    for (var i = 0; i < 6; i++) {
      p.payForThrow(Throwable.tomato);
    }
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
