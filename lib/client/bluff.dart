import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/cards.dart';
import '../core/powers.dart';
import '../core/table_host.dart';
import '../core/throwables.dart';
import '../money/ads.dart';
import '../money/premium_store.dart';
import '../player/catalog.dart';
import '../player/profile.dart';
import '../stage/stage.dart';
import '../ui/fx/fx.dart';
import '../ui/fx/table_fx.dart';
import '../ui/sounds.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart' show EmoteLook;
import 'session.dart';
import 'table_view.dart';

enum Place { home, box, lobby, table, results }

/// The whole app's state: the player, the table they're at and the 3D stage.
class Bluff extends ChangeNotifier with WidgetsBindingObserver {
  Bluff({required this.profile, required this.stage, Ads? ads})
    : ads = ads ?? Ads(),
      store = PremiumStore(profile) {
    WidgetsBinding.instance.addObserver(this);
    stage
      ?..onShout = _shout
      ..onSound = sounds.play
      ..onSplat = (item) {
        fx.add(ScreenSplat(item, DateTime.now().millisecond));
        buzz(strong: true);
      };
    profile.addListener(_profileChanged);
    _profileChanged();
  }

  static Bluff of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BluffScope>()!.bluff;

  final Profile profile;

  /// Null on phones that can't draw the 3D table. Everything still works.
  final Stage? stage;
  final Ads ads;
  final PremiumStore store;
  late final Sounds sounds = Sounds(() => profile.sound);
  final fx = FxStage();

  /// The size of the screen, for placing effects on it.
  Size size = const Size(390, 844);

  TableSession? _session;
  TableSession? get session => _session;
  TableView? get view => _session?.view;
  bool busy = false;

  // -------------------------------------------------------------------- where

  bool _resultsShown = false;
  Timer? _resultsTimer;

  Place get place => switch (view?.status) {
    null => opening == null ? Place.home : Place.box,
    'lobby' => Place.lobby,
    'results' when _resultsShown => Place.results,
    'results' when view!.game == null => Place.lobby,
    _ => Place.table,
  };

  /// A look being tried on in the shop, before it's bought.
  String? trying;

  void _profileChanged() {
    if (_session == null) {
      stage?.seatHome(trying ?? profile.face, profile.back);
    }
    notifyListeners();
  }

  void tryOn(String? face) {
    trying = face;
    _profileChanged();
  }

  // -------------------------------------------------------------------- boxes

  /// The box on the table, and what came out once it has burst.
  Box? opening;
  List<Prize>? prizes;
  List<Prize> _won = const [];
  int boxTaps = 0;
  static const tapsToOpen = 3;
  Timer? _boxTimer;

  void openBox(Box box) {
    if (_session != null || (profile.boxes[box] ?? 0) == 0) return;
    _boxTimer?.cancel();
    opening = box;
    prizes = null;
    boxTaps = 0;
    // The player's own animal opens it, not one it was trying on.
    if (trying != null) tryOn(null);
    stage?.showBox(box.model);
    notifyListeners();
  }

  void tapBox() {
    final box = opening;
    if (box == null || prizes != null || boxTaps >= tapsToOpen) return;
    if (stage?.pokeBox() == false) return;
    if (stage == null) sounds.play(Sfx.rattle);
    buzz(strong: true);
    if (++boxTaps == tapsToOpen) {
      final won = _won = profile.openBox(box) ?? const [];
      final rare = won.any((p) => p.rare);
      stage?.burstBox([
        for (final p in won)
          switch (p.kind) {
            PrizeKind.coins => 'coin',
            PrizeKind.ammo => p.id,
            PrizeKind.power => 'orb',
            PrizeKind.look || PrizeKind.superPower => 'star',
          },
      ], rare: rare);
      _boxTimer = Timer(Duration(milliseconds: stage == null ? 450 : 1700), () {
        prizes = won;
        if (stage == null) sounds.play(rare ? Sfx.jackpot : Sfx.win);
        if (rare) fx.add(ConfettiFx());
        notifyListeners();
      });
    }
    notifyListeners();
  }

  void closeBox() {
    _boxTimer?.cancel();
    if (prizes == null && boxTaps == tapsToOpen) {
      // Left before the lid was off. The prizes are theirs all the same.
      say('In the box: ${_won.map((p) => p.title).join(', ')}.', seconds: 5);
    }
    opening = null;
    prizes = null;
    stage?.hideBox();
    notifyListeners();
  }

  // ------------------------------------------------------------------- toasts

  String? notice;
  List<CardId> noticeCards = const [];
  Timer? _noticeTimer;

  void say(String text, {List<CardId> cards = const [], int seconds = 3}) {
    notice = text;
    noticeCards = cards;
    _noticeTimer?.cancel();
    _noticeTimer = Timer(Duration(seconds: seconds), () {
      notice = null;
      notifyListeners();
    });
    notifyListeners();
  }

  // ------------------------------------------------------------------- tables

  /// Opens a table. Returns what went wrong, or null.
  Future<String?> _open(Future<TableSession> Function() how) async {
    if (busy || _session != null) return 'One moment…';
    if (opening != null) closeBox();
    busy = true;
    notifyListeners();
    try {
      final s = await how();
      _session = s;
      s
        ..onTable = _table
        ..onError = say
        ..addListener(_sessionChanged);
      unawaited(WakelockPlus.enable().catchError((Object _) {}));
      if (s.view != null) _table(s.view!, const []);
      if (s.ended != null) _sessionChanged();
      return null;
    } on SessionError catch (e) {
      return e.message;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<String?> join(Future<TableSession> Function() how) => _open(how);

  Future<void> hostTable() async {
    final problem = await _open(() => TableSession.host(profile));
    if (problem != null) say(problem, seconds: 6);
  }

  Future<void> practise() async {
    final problem = await _open(
      () => TableSession.host(profile, practice: true),
    );
    if (problem != null) return say(problem);
    for (var i = 0; i < 3; i++) {
      send({'t': 'bot'});
    }
    send({'t': 'start'});
  }

  void _sessionChanged() {
    final why = _session?.ended;
    if (why != null) {
      _leave();
      say(why, seconds: 6);
    }
    notifyListeners();
  }

  void leave() {
    _leave();
    notifyListeners();
  }

  void _leave() {
    final s = _session;
    if (s == null) return;
    _session = null;
    _match = _paid = 0;
    _held = _before = null;
    s.removeListener(_sessionChanged);
    unawaited(s.leave());
    unawaited(WakelockPlus.disable().catchError((Object _) {}));
    _resultsTimer?.cancel();
    _resultsShown = false;
    reward = null;
    for (final timer in _narration) {
      timer.cancel();
    }
    _narration.clear();
    fx.clear();
    stage?.seatHome(profile.face, profile.back);
  }

  void send(Json message) => _session?.send(message);

  // -------------------------------------------------------------------- match

  int _match = 0;
  int _paid = 0;
  bool _wasMyTurn = false;

  /// What the last match paid, until the next one starts.
  MatchReward? reward;
  bool doubled = false;

  /// Cards turned over by the last call, for phones without the 3D table.
  Json? reveal;

  TableView? _before;
  TableView? _held;

  /// What the hand, counts and pile should show. During a reveal they stay as
  /// they were, or they'd give the verdict away before the cards turn over.
  TableView? get shown => _held ?? view;

  void _table(TableView v, List<Json> events) {
    final call = events.where((e) => e['type'] == 'call').firstOrNull;
    if (call != null && _before?.match == v.match && _before?.game != null) {
      _held = _before;
      _later(Stage.pileMoves((call['cards']! as List).length) + 0.3, () {
        _held = null;
        notifyListeners();
      });
    }
    _before = v;
    if (v.match != _match) {
      _held = null;
      _match = v.match;
      reward = null;
      doubled = false;
      _resultsShown = false;
    }
    if (v.status != 'results') {
      _resultsTimer?.cancel();
      _resultsShown = false;
    } else if (!_resultsShown && _resultsTimer?.isActive != true) {
      final won = events.any((e) => e['type'] == 'win');
      _resultsTimer = Timer(
        Duration(milliseconds: won ? 4400 : _winLeft()),
        () {
          _resultsShown = true;
          notifyListeners();
        },
      );
    }
    if (v.myTurn && !_wasMyTurn) {
      sounds.play(Sfx.turn);
      buzz();
    }
    _wasMyTurn = v.myTurn;
    _payOut(v);
    stage?.sync(v, events);
    for (final e in events) {
      _narrate(v, e);
    }
    notifyListeners();
  }

  DateTime _winAt = DateTime(2000);
  int _winLeft() =>
      4400 - DateTime.now().difference(_winAt).inMilliseconds.clamp(0, 4300);

  void _payOut(TableView v) {
    final mine = v.results?.where((r) => r.id == v.you).firstOrNull;
    if (mine == null || v.match == _paid || mine.json['active'] != true) return;
    _paid = v.match;
    reward = profile.finishMatch(mine.json);
  }

  /// The ad break after a match, if one is due.
  Future<void> adBreak(Future<void> Function() houseAd) async {
    if (profile.premium || !ads.interstitialDue()) return;
    if (!await ads.showInterstitial()) await houseAd();
  }

  // ---------------------------------------------------------------- narration

  final _narration = <Timer>[];

  void _later(double seconds, void Function() run) => _narration
    ..removeWhere((t) => !t.isActive)
    ..add(Timer(Duration(milliseconds: (seconds * 1000).round()), run));

  Offset _over(TableView v, String id, {bool onStage = false}) =>
      stage?.headOnScreen(id, size) ??
      (id == v.you
          ? Offset(size.width / 2, size.height * (onStage ? 0.20 : 0.62))
          : Offset(size.width / 2, size.height * 0.26));

  void _bubble(
    TableView v,
    String id,
    String text, {
    Color? color,
    bool onStage = false,
  }) => fx.add(
    SayFx(
      _over(v, id, onStage: onStage) - const Offset(0, 26),
      text,
      color: color ?? Tint.paper,
      size: 20,
      ms: 1700,
    ),
  );

  void _narrate(TableView v, Json e) {
    final by = e['by'] as String?;
    switch (e['type']) {
      case 'play':
        _bubble(v, by!, claimText(e['count']! as int, e['rank']! as String));
      case 'pass':
        _bubble(v, by!, 'Pass');
      case 'skipped':
        _bubble(v, by!, 'Brrr!', color: Tint.ice);
      case 'emote':
        final emote = enumByName(Emote.values, e['emote']);
        if (emote == null) return;
        _bubble(
          v,
          by!,
          emote.line,
          color: Tint.rose,
          // The camera turns round to watch this phone's own animal.
          onStage: stage != null,
        );
      case 'throw' when stage == null && e['target'] == v.you:
        final item = enumByName(Throwable.values, e['item']);
        if (item == null) return;
        fx.add(ScreenSplat(item, DateTime.now().millisecond));
        sounds.play(Sfx.splat);
        buzz(strong: true);
      case 'power' || 'super':
        final name = e['type'] == 'super'
            ? enumByName(SuperPower.values, e['power'])?.title
            : enumByName(PowerUp.values, e['power'])?.title;
        final target = e['target'] as String?;
        final at = target == null ? '' : ' → ${v.nameOf(target)}';
        _bubble(
          v,
          by!,
          '$name!$at',
          color: e['type'] == 'super' ? Tint.marigold : Tint.ice,
        );
        if (target != v.you) return;
        final news = switch (e['power']) {
          'gag' => 'zipped you up. No calling until your next turn.',
          'dare' => "dares you. You can't pass on your next turn.",
          'spy' => 'saw two of your cards.',
          _ => null,
        };
        if (news != null) {
          buzz(strong: true);
          say('${v.nameOf(by)} $news', seconds: 4);
        }
      case 'secret':
        _bubble(v, by!, '???', color: const Color(0xFFCDBEFF));
      case 'swapped':
        say(
          'Swapped with ${v.nameOf(e['with'] as String?)}: you got',
          cards: [e['got']! as String],
          seconds: 4,
        );
      case 'received':
        buzz(strong: true);
        say(
          '${v.nameOf(by)} threw you a hot potato:',
          cards: (e['cards']! as List).cast(),
          seconds: 4,
        );
      case 'spied':
        say(
          '${v.nameOf(e['with'] as String?)} is holding:',
          cards: (e['cards']! as List).cast(),
          seconds: 6,
        );
      case 'burped':
        _later(1.5, () {
          buzz(strong: true);
          say(
            'The black hole burps up a card for you:',
            cards: (e['cards']! as List).cast(),
            seconds: 4,
          );
        });
      case 'blown':
        _later(2.4, () => say("Everyone's cards blew one seat along."));
      case 'gotAway':
        say('You got away with it.');
      case 'spent':
        final p = enumByName(PowerUp.values, e['power']);
        if (p != null) profile.powerUpSpent(p);
      case 'win':
        _winAt = DateTime.now();
        if (stage == null) _shout(Shout.win, by!);
      case 'call':
        final extra = e['extra'] as int? ?? 0;
        if (extra > 0) {
          final who = v.nameOf(e['loser'] as String?);
          _later(
            Stage.pileMoves((e['cards']! as List).length),
            () => say('Booby trap! $who got $extra extra cards.', seconds: 4),
          );
        }
        if (stage == null) _tellCall(v, e);
    }
  }

  /// Without a stage to act it out, the words and cards do the job.
  void _tellCall(TableView v, Json e) {
    final by = e['by']! as String, against = e['against']! as String;
    _shout(Shout.bluff, by);
    sounds.play(Sfx.bluff);
    _later(1, () {
      reveal = e;
      notifyListeners();
    });
    final n = (e['cards']! as List).length;
    _later(1.8 + 0.45 * n, () {
      final mirrored = e['mirrored'] == true, honest = e['honest'] == true;
      _shout(
        mirrored
            ? Shout.mirrored
            : honest
            ? Shout.honest
            : Shout.liar,
        mirrored ? by : against,
      );
      sounds.play(honest && !mirrored ? Sfx.honest : Sfx.liar);
    });
    _later(4 + 0.45 * n, () {
      reveal = null;
      notifyListeners();
    });
  }

  void _shout(Shout shout, String who) {
    final v = view;
    if (v == null) return;
    final name = v.nameOf(who), me = who == v.you;
    final (word, line, color) = switch (shout) {
      Shout.bluff => (
        'BLUFF!',
        me ? 'You called it' : '$name called it',
        Tint.marigold,
      ),
      Shout.liar => (
        me ? 'CAUGHT!' : 'LIAR!',
        me ? 'You take the pile' : '$name takes the pile',
        Tint.vermilion,
      ),
      Shout.honest => (
        'HONEST!',
        me ? 'You told the truth' : '$name told the truth',
        Tint.leaf,
      ),
      Shout.mirrored => (
        'MIRRORED!',
        me ? 'It bounced back at you' : 'It bounced back at $name',
        const Color(0xFF8E6BF0),
      ),
      Shout.win => (
        me ? 'YOU WIN!' : '$name WINS!'.toUpperCase(),
        '',
        Tint.marigold,
      ),
    };
    fx.add(ShoutFx(word, line, color));
    if (shout == Shout.win) fx.add(ConfettiFx());
    if (me || shout == Shout.bluff) buzz(strong: true);
  }

  // ------------------------------------------------------------------ throwing

  Throwable ammo = Throwable.tomato;
  DateTime _lastThrow = DateTime(2000);

  void pickAmmo(Throwable item) {
    ammo = item;
    notifyListeners();
  }

  void throwAt(String target) {
    final now = DateTime.now();
    if (now.difference(_lastThrow).inMilliseconds < 650) return;
    if (!profile.payForThrow(ammo)) {
      say('Not enough coins for that.');
      return;
    }
    _lastThrow = now;
    send({'t': 'throw', 'item': ammo.name, 'target': target});
  }

  void emote(Emote emote) => send({'t': 'emote', 'emote': emote.name});

  // ---------------------------------------------------------------- lifecycle

  double? get _clockFraction =>
      view?.status == 'playing' && view?.reveal == null && !view!.dealing
      ? _session?.clock?.fraction
      : null;

  void tick(double dt) {
    stage
      ?..clock = _clockFraction
      ..tick(dt, size);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _session?.appPaused();
    if (state == AppLifecycleState.resumed) _session?.appResumed();
  }

  Future<void> start() async {
    if (!profile.premium) unawaited(ads.start());
    unawaited(store.start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _leave();
    _boxTimer?.cancel();
    profile.removeListener(_profileChanged);
    store.dispose();
    super.dispose();
  }
}

class BluffScope extends InheritedNotifier<Bluff> {
  const BluffScope({required Bluff bluff, required super.child, super.key})
    : super(notifier: bluff);
  Bluff get bluff => notifier!;
}
