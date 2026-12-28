import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/powers.dart';
import '../core/table_host.dart';
import '../core/throwables.dart';
import 'catalog.dart';

typedef MatchReward = ({int placeCoins, int bonus, bool botsOnly, bool box});

/// Everything this player owns, saved on this phone. There is no account and
/// no server: coins have no cash value and can't be sent to anyone, so the
/// phone is trusted with them.
class Profile extends ChangeNotifier {
  Profile._(this._save, this._now);

  static const _key = 'profile';
  final Future<void> Function(String json) _save;
  final DateTime Function() _now;

  static Future<Profile> load() async {
    final prefs = await SharedPreferences.getInstance();
    return Profile.from(
      prefs.getString(_key),
      save: (json) => prefs.setString(_key, json),
    );
  }

  factory Profile.from(
    String? json, {
    required Future<void> Function(String json) save,
    DateTime Function() now = DateTime.now,
  }) {
    final p = Profile._(save, now);
    try {
      if (json != null) p._read(jsonDecode(json) as Json);
    } catch (e) {
      debugPrint('Saved profile was unreadable, starting fresh: $e');
    }
    return p;
  }

  /// Secret that lets this phone reclaim its seat after a dropped connection.
  String token = () {
    final rng = Random.secure();
    return [
      for (var i = 0; i < 24; i++)
        rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }();
  String name = '';
  String face = 'tiger';
  String back = 'sunburst';
  SuperPower superPower = SuperPower.xray;
  int coins = startingCoins;
  Map<PowerUp, int> tray = {
    for (final p in PowerUp.values) p: startingTray[p] ?? 0,
  };
  bool sound = true;
  bool premium = false;
  final Set<String> _owned = {};

  /// Boxes waiting to be opened. Everyone starts with one.
  Map<Box, int> boxes = {Box.odd: 1, Box.dream: 0};

  /// Free throws, won from boxes.
  Map<Throwable, int> pockets = {};

  /// Ads watched so far towards each unfinished pack.
  Map<String, int> _packs = {};

  String _dailyDay = '';
  int streak = 0;
  String _adDay = '';
  int _adsToday = 0;
  String _missionDay = '';
  Map<String, int> _progress = {};
  Set<int> _claimed = {};
  int matches = 0;
  int wins = 0;
  int caught = 0;
  int lies = 0;

  void _read(Json j) {
    token = j['token'] as String? ?? token;
    name = j['name'] as String? ?? '';
    face = j['face'] as String? ?? face;
    back = j['back'] as String? ?? back;
    superPower = enumByName(SuperPower.values, j['super']) ?? superPower;
    coins = j['coins'] as int? ?? coins;
    final t = j['tray'] as Json?;
    if (t != null) {
      tray = {for (final p in PowerUp.values) p: t[p.name] as int? ?? 0};
    }
    sound = j['sound'] as bool? ?? true;
    premium = j['premium'] as bool? ?? false;
    _owned.addAll(((j['owned'] ?? const []) as List).cast<String>());
    _dailyDay = j['dailyDay'] as String? ?? '';
    streak = j['streak'] as int? ?? 0;
    _adDay = j['adDay'] as String? ?? '';
    _adsToday = j['ads'] as int? ?? 0;
    _missionDay = j['missionDay'] as String? ?? '';
    _progress = Map.of(((j['progress'] ?? const {}) as Map).cast());
    _claimed = ((j['claimed'] ?? const []) as List).cast<int>().toSet();
    if (j['boxes'] case final Json b) {
      boxes = {for (final x in Box.values) x: b[x.name] as int? ?? 0};
    }
    if (j['pockets'] case final Json t) {
      pockets = {for (final x in Throwable.values) x: ?t[x.name] as int?};
    }
    _packs = Map.of(((j['packs'] ?? const {}) as Map).cast());
    matches = j['matches'] as int? ?? 0;
    wins = j['wins'] as int? ?? 0;
    caught = j['caught'] as int? ?? 0;
    lies = j['lies'] as int? ?? 0;
  }

  Json toJson() => {
    'token': token,
    'name': name,
    'face': face,
    'back': back,
    'super': superPower.name,
    'coins': coins,
    'tray': {for (final e in tray.entries) e.key.name: e.value},
    'sound': sound,
    'premium': premium,
    'owned': _owned.toList(),
    'dailyDay': _dailyDay,
    'streak': streak,
    'adDay': _adDay,
    'ads': _adsToday,
    'missionDay': _missionDay,
    'progress': _progress,
    'claimed': _claimed.toList(),
    'boxes': {for (final e in boxes.entries) e.key.name: e.value},
    'pockets': {for (final e in pockets.entries) e.key.name: e.value},
    'packs': _packs,
    'matches': matches,
    'wins': wins,
    'caught': caught,
    'lies': lies,
  };

  /// Applies a change, tells the UI and saves.
  void _update(void Function() change) {
    change();
    notifyListeners();
    _save(jsonEncode(toJson()));
  }

  String get _today => _day(_now());
  static String _day(DateTime d) =>
      '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

  /// What the table needs to know about this player.
  Json hello() => {
    't': 'hello',
    'v': protocolVersion,
    'token': token,
    ...look(),
  };

  Json look() => {
    'name': name,
    'face': face,
    'back': back,
    'premium': premium,
    'super': superPower.name,
    'tray': {for (final e in tray.entries) e.key.name: e.value},
  };

  // --------------------------------------------------------------- identity

  void rename(String value) => _update(() => name = value.trim());
  void setSound(bool on) => _update(() => sound = on);

  void setPremium(bool value) {
    if (value == premium) return;
    _update(() {
      premium = value;
      if (!value) {
        if (!owns(faces, face)) face = faces.first.id;
        if (!owns(backs, back)) back = backs.first.id;
      }
    });
  }

  // ------------------------------------------------------------------- shop

  bool owns(List<LookItem> kind, String id) {
    final item = kind.where((i) => i.id == id).firstOrNull;
    if (item == null) return false;
    return item.free ||
        (item.premium ? premium : _owned.contains(_ownedKey(kind, id)));
  }

  static String _ownedKey(List<LookItem> kind, String id) =>
      '${identical(kind, faces) ? 'face' : 'back'}:$id';

  bool ownsSuper(SuperPower s) =>
      s.price == 0 || _owned.contains('super:${s.name}');

  bool _spend(int price, void Function() then) {
    if (coins < price) return false;
    _update(() {
      coins -= price;
      then();
    });
    return true;
  }

  /// Buys if needed, then wears it. False if it can't be had.
  bool wear(List<LookItem> kind, LookItem item) {
    void put() => identical(kind, faces) ? face = item.id : back = item.id;
    if (owns(kind, item.id)) {
      _update(put);
      return true;
    }
    if (item.premium) return false;
    return _spend(item.price, () {
      _owned.add(_ownedKey(kind, item.id));
      put();
    });
  }

  bool chooseSuper(SuperPower s) {
    if (ownsSuper(s)) {
      _update(() => superPower = s);
      return true;
    }
    return _spend(s.price, () {
      _owned.add('super:${s.name}');
      superPower = s;
    });
  }

  bool buyPowerUp(PowerUp p) =>
      (tray[p] ?? 0) < 99 &&
      _spend(p.price, () => tray[p] = (tray[p] ?? 0) + 1);

  /// The table says one of ours was used.
  void powerUpSpent(PowerUp p) =>
      _update(() => tray[p] = max(0, (tray[p] ?? 0) - 1));

  /// Pays for a throw, out of the pockets first. False if it costs more than
  /// the player has.
  bool payForThrow(Throwable t) {
    if (t.premium && !premium) return false;
    final free = pockets[t] ?? 0;
    if (free > 0) {
      _update(() {
        free == 1 ? pockets.remove(t) : pockets[t] = free - 1;
        _bump(MissionKind.throws, 1);
      });
      return true;
    }
    return _spend(t.price, () => _bump(MissionKind.throws, 1));
  }

  // ------------------------------------------------------------------ boxes

  bool buyBox(Box box) =>
      _spend(box.price, () => boxes[box] = (boxes[box] ?? 0) + 1);

  /// Opens a box and hands over what was inside. The prizes are the player's
  /// at once, whatever happens to the animation. Null without a box to open.
  List<Prize>? openBox(Box box, {Random? rng}) {
    final have = boxes[box] ?? 0;
    if (have == 0) return null;
    final dice = rng ?? Random.secure();
    final won = <Prize>[];
    _update(() {
      boxes[box] = have - 1;
      for (var i = 0; i < box.prizes; i++) {
        final prize = _draw(box, dice);
        _receive(prize);
        won.add(prize);
      }
      _bump(MissionKind.boxes, 1);
    });
    return won;
  }

  Prize _draw(Box box, Random dice) {
    T any<T>(List<T> from) => from[dice.nextInt(from.length)];
    var roll = dice.nextInt(100);
    final kind = box.odds.entries.firstWhere((e) => (roll -= e.value) < 0).key;
    switch (kind) {
      case PrizeKind.ammo:
        final t = any([
          for (final t in Throwable.values)
            if (t.price > 0) t,
        ]);
        return Prize(kind, id: t.name, count: box.ammo);
      case PrizeKind.power:
        return Prize(kind, id: any(PowerUp.values).name, count: box.powers);
      case PrizeKind.coins:
        final (least, most) = box.coins;
        return Prize(kind, count: least + dice.nextInt(most - least + 1));
      case PrizeKind.look:
        final lacking = [
          for (final set in [faces, backs])
            for (final item in set)
              if (!item.premium && !owns(set, item.id)) item.id,
        ];
        if (lacking.isNotEmpty) return Prize(kind, id: any(lacking));
      case PrizeKind.superPower:
        final lacking = SuperPower.values.where((s) => !ownsSuper(s)).toList();
        if (lacking.isNotEmpty) return Prize(kind, id: any(lacking).name);
    }
    return const Prize(PrizeKind.coins, count: nothingLeftCoins);
  }

  void _receive(Prize p) {
    switch (p.kind) {
      case PrizeKind.coins:
        coins += p.count;
      case PrizeKind.ammo:
        final t = Throwable.values.byName(p.id);
        pockets[t] = (pockets[t] ?? 0) + p.count;
      case PrizeKind.power:
        final power = PowerUp.values.byName(p.id);
        tray[power] = min(99, (tray[power] ?? 0) + p.count);
      case PrizeKind.look:
        final face = faces.any((f) => f.id == p.id);
        _owned.add(_ownedKey(face ? faces : backs, p.id));
      case PrizeKind.superPower:
        _owned.add('super:${p.id}');
    }
  }

  /// Matches still to finish before the next free box.
  int get matchesToBox => matchesPerBox - matches % matchesPerBox;

  // ------------------------------------------------------------ daily bonus

  bool get dailyReady => _dailyDay != _today;

  /// The streak day the next claim would count as, today or tomorrow.
  int get nextStreakDay {
    final yesterday = _day(DateTime(_now().year, _now().month, _now().day - 1));
    return _dailyDay == yesterday || !dailyReady ? streak + 1 : 1;
  }

  int get dailyAmount =>
      dailyCoins[min(nextStreakDay, dailyCoins.length) - 1] * (premium ? 2 : 1);

  /// Whether the next claim brings a box too: once a week, on day 7.
  bool get dailyBox => nextStreakDay % dailyCoins.length == 0;

  int claimDaily() {
    if (!dailyReady) return 0;
    final amount = dailyAmount;
    final day = nextStreakDay, box = dailyBox;
    _update(() {
      coins += amount;
      if (box) boxes[Box.odd] = (boxes[Box.odd] ?? 0) + 1;
      streak = day;
      _dailyDay = _today;
    });
    return amount;
  }

  // -------------------------------------------------------------------- ads

  int get adsLeft => adsPerDay - (_adDay == _today ? _adsToday : 0);

  /// Pays for one finished rewarded ad.
  bool adWatched(int amount) {
    if (adsLeft <= 0) return false;
    _update(() {
      _countAd();
      coins += amount;
    });
    return true;
  }

  void _countAd() {
    if (_adDay != _today) {
      _adDay = _today;
      _adsToday = 0;
    }
    _adsToday++;
  }

  /// Ads already watched towards [pack].
  int watched(AdPack pack) => _packs[pack.id] ?? 0;

  /// Counts one finished ad towards [pack]. True when that paid for it, and
  /// it has been handed over.
  bool adTowards(AdPack pack) {
    if (adsLeft <= 0) return false;
    final done = watched(pack) + 1 >= pack.ads;
    _update(() {
      _countAd();
      if (!done) {
        _packs[pack.id] = watched(pack) + 1;
        return;
      }
      _packs.remove(pack.id);
      coins += pack.coins;
      if (pack.box case final box?) boxes[box] = (boxes[box] ?? 0) + 1;
    });
    return done;
  }

  // --------------------------------------------------------------- missions

  void _rollMissions() {
    if (_missionDay == _today) return;
    _missionDay = _today;
    _progress = {};
    _claimed = {};
  }

  void _bump(MissionKind kind, int by) {
    _rollMissions();
    _progress[kind.name] = (_progress[kind.name] ?? 0) + by;
  }

  /// Today's three missions: a different trio each day, no two of a kind.
  List<({int index, Mission mission, int progress, bool claimed})>
  get missions {
    final now = _now();
    final day = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime.utc(2024)).inDays;
    final fresh = _missionDay == _today;
    final picked = <int>[];
    for (var i = 0; picked.length < 3; i++) {
      final index = (day * 3 + i) % missionPool.length;
      if (picked.every((p) => missionPool[p].kind != missionPool[index].kind)) {
        picked.add(index);
      }
    }
    return [
      for (final i in picked)
        (
          index: i,
          mission: missionPool[i],
          progress: min(
            missionPool[i].goal,
            fresh ? _progress[missionPool[i].kind.name] ?? 0 : 0,
          ),
          claimed: fresh && _claimed.contains(i),
        ),
    ];
  }

  int claimMission(int index) {
    final m = missions.where((m) => m.index == index).firstOrNull;
    if (m == null || m.claimed || m.progress < m.mission.goal) return 0;
    _update(() {
      _claimed.add(index);
      coins += m.mission.coins;
    });
    return m.mission.coins;
  }

  // ---------------------------------------------------------------- matches

  /// Pays out a finished match. [result] is this player's row from the host.
  MatchReward finishMatch(Json result) {
    int n(String key) => result[key] is int ? result[key]! as int : 0;
    final place = n('place');
    final botsOnly = n('humans') < 2;
    // Playing real people pays double what practice does.
    final placeCoins = const {1: 100, 2: 60, 3: 40}[place] ?? 20;
    final bonus = min<int>(50, n('caught') * 10) + min<int>(25, n('lies') * 5);
    final reward = (
      placeCoins: botsOnly ? placeCoins ~/ 2 : placeCoins,
      bonus: botsOnly ? bonus ~/ 2 : bonus,
      botsOnly: botsOnly,
      box: matchesToBox == 1,
    );
    _update(() {
      coins += reward.placeCoins + reward.bonus;
      matches++;
      if (reward.box) boxes[Box.odd] = (boxes[Box.odd] ?? 0) + 1;
      if (place == 1) wins++;
      caught += n('caught');
      lies += n('lies');
      _bump(MissionKind.matches, 1);
      if (place == 1) _bump(MissionKind.wins, 1);
      _bump(MissionKind.caught, n('caught'));
      _bump(MissionKind.lies, n('lies'));
      _bump(MissionKind.powers, n('powers'));
    });
    return reward;
  }
}
