import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color, Offset, Size;
import 'package:flutter_scene/scene.dart';

import '../client/table_view.dart';
import '../core/cards.dart';
import '../core/table_host.dart';
import '../core/throwables.dart';
import '../ui/sounds.dart';
import 'actor.dart';
import 'cards3d.dart';
import 'clock.dart';
import 'dream.dart';
import 'math.dart';

enum Shout { bluff, liar, honest, mirrored, win }

/// Someone's place at the table: their animal, chair and cards.
class _Place {
  _Place(this.id, this.face, this.spot, this.node, this.actor, this.chair);
  final String id;
  final String face;
  final Vector3 spot;
  final Node node;
  final Actor actor;
  final Node chair;

  Node? fan;
  int cards = 0;
  String back = 'sunburst';

  /// Seconds left of a chair ride, and how wild it is.
  double ride = 0;
  final List<({Node node, double born, double life})> stuck = [];
}

class _Cue {
  _Cue(this.left, this.run);
  double left;
  final void Function() run;
}

class _Missile {
  _Missile(this.node, this.from, this.to, this.land);
  final Node node;
  final Vector3 from;
  final Vector3 Function() to;
  final void Function() land;
  static const seconds = 0.62;
  double t = 0;
}

/// The 3D table and everyone at it. Screens talk to it through [seatHome],
/// [sync] and [perform]; it never changes the game.
class Stage {
  Stage._(this.scene, this._dream, this._chair, this._props, this._spiral);

  final Scene scene;
  final Dream _dream;
  final Node _chair;
  final Map<String, Node> _props;
  final FmatMaterial _spiral;
  final _cards = CardFactory();
  final _clock = MeltingClock();
  final _rng = Random();

  void Function(Shout shout, String who)? onShout;
  void Function(Sfx sound)? onSound;

  /// Something hit the screen itself.
  void Function(Throwable item)? onSplat;

  /// Ticks once per drawn frame, for labels that follow the animals.
  final ValueNotifier<int> frame = ValueNotifier(0);

  static const tableTop = 0.768;
  static const _seatX = 1.27, _seatZ = 1.62;
  static final pileAt = Vector3(0, tableTop + 0.006, 0);

  /// Null when this phone can't draw 3D scenes.
  static Future<Stage?> create() async {
    try {
      await Scene.initializeStaticResources();
      final scene = Scene();
      final dream = Dream(scene);
      final props = <String, Node>{};
      late Node table, chair;
      late FmatMaterial spiral;
      await Future.wait([
        dream.build(),
        loadScene('assets/models/table.glb').then((n) => table = n),
        loadScene('assets/models/chair.glb').then((n) => chair = n),
        loadFmatMaterial('assets/shaders/spiral.fmat').then((m) => spiral = m),
        for (final n in _propNames)
          loadScene('assets/models/$n.glb').then((node) => props[n] = node),
        EnvironmentMap.fromEquirectImageAsset(
          assetPath: 'assets/models/sky.jpg',
        ).then((e) => scene.environment = e),
      ]);
      scene.add(table);
      final stage = Stage._(scene, dream, chair, props, spiral).._furnish();
      // Draws once, unseen. Shaders then compile behind the splash rather than
      // in play, and a phone that can't run one gets the flat table.
      await scene.warmUp(
        [RenderView(camera: stage.camera)],
        sliceBudget: const Duration(milliseconds: 50),
        extraNodes: [await stage._body('tiger'), props['splat']!],
      );
      return stage;
    } catch (e, s) {
      debugPrint('No 3D table on this phone: $e\n$s');
      return null;
    }
  }

  static const _propNames = [
    'tomato', 'egg', 'slipper', 'balloon', 'cake', 'rose', 'splat', //
  ];

  void _furnish() {
    scene
      ..directionalLight = DirectionalLight(
        direction: Vector3(-0.42, -1, -0.62),
        color: Vector3(1, 0.90, 0.78),
        intensity: 3.1,
        castsShadow: true,
        shadowMaxDistance: 9,
        shadowCascadeCount: 1,
        shadowSoftness: 0.05,
      )
      ..renderQuality.adaptive = true;
    _setLook(0, 0);
    scene.add(
      Node(
          name: 'spiral',
          mesh: Mesh(
            PlaneGeometry(width: 0.95, depth: 0.95),
            _spiral..depthLayer = 1,
          ),
        )
        ..position = Vector3(0, tableTop + 0.0015, 0)
        ..shadowCastingMode = ShadowCastingMode.off,
    );
    scene.add(_clock.node);
  }

  final _skybox = Skybox(EnvironmentSkySource());
  double _coldNow = 0, _dramaNow = 0;
  double _cold = 0, _drama = 0;

  void _setLook(double drama, double cold) {
    scene.environmentSettings = EnvironmentSettings(
      environment: scene.environment,
      skybox: _skybox,
      environmentIntensity: 1.25 - 0.30 * drama,
      toneMapping: ToneMappingMode.aces,
      exposure: 1.06,
      colorGradingEnabled: true,
      saturation: 1.16 - 0.25 * cold,
      contrast: 1.03 + 0.03 * drama,
      temperature: 0.05 - 0.45 * cold,
      bloomEnabled: true,
      bloomThreshold: 1.0,
      bloomIntensity: 0.16 + 0.12 * drama,
      bloomScatter: 0.7,
      vignetteEnabled: true,
      vignetteIntensity: 0.18 + 0.32 * drama,
      chromaticAberrationEnabled: drama > 0.02,
      chromaticAberrationIntensity: 0.12 * drama,
    );
  }

  // ------------------------------------------------------------------ seating

  final Map<String, _Place> _places = {};
  final Map<String, Node> _bodies = {};
  final Map<String, Future<Node>> _loading = {};
  String? _me;
  String? _homeFace;
  int _seating = 0;
  bool get atHome => _homeFace != null;

  Future<Node> _body(String face) =>
      _loading[face] ??= loadScene('assets/models/$face.glb')
          .then((n) => _bodies[face] = n);

  Future<_Place> _seatAt(String id, String face, double angle, int seed) async {
    final template = await _body(face);
    final spot = Vector3(-sin(angle) * _seatX, 0, cos(angle) * _seatZ);
    final body = template.clone(), chair = _chair.clone();
    final node = Node(name: 'seat')
      ..position = spot
      ..rotation = euler(yawOf(-spot), 0, 0)
      ..add(chair)
      ..add(body);
    return _Place(id, face, spot, node, Actor(body, face, seed: seed), chair);
  }

  void _remove(_Place p) => p.node.detach();

  Future<void> _queue = Future.value();

  /// One change of seating at a time, in order.
  Future<void> _then(Future<void> Function() step) =>
      _queue = _queue.then((_) => step()).catchError((Object e, StackTrace s) {
        debugPrint('Stage: $e\n$s');
      });

  /// When everyone asked for so far has sat down.
  Future<void> get settled => _queue;

  /// Shows only the player's own animal, close up.
  Future<void> seatHome(String face, String back) =>
      _then(() => _seatHome(face, back));

  Future<void> _seatHome(String face, String back) async {
    if (_homeFace == face) {
      final p = _places['home'];
      if (p != null) _hold(p, 7, back);
      return;
    }
    _homeFace = face;
    _table = null;
    _plan = '';
    final ticket = ++_seating;
    await _cards.ready({back});
    final place = await _seatAt('home', face, pi, face.hashCode);
    if (ticket != _seating) return;
    _clearTable();
    _me = null;
    _places['home'] = place;
    scene.add(place.node);
    _hold(place, 7, back);
    place.actor.wave();
    _shot = _Shot.home;
    _clockLeft = null;
    _placeClock(2 * pi * 0.36);
  }

  /// Someone tapped the animal at home.
  void poke() {
    final a = _places['home']?.actor;
    if (a == null) return;
    [
      a.laugh,
      a.gasp,
      a.guilty,
      a.scheme,
      a.smug,
      () => a.cheer(seconds: 2.4),
    ][_rng.nextInt(6)]();
  }

  void _clearTable() {
    for (final p in _places.values) {
      _remove(p);
    }
    _places.clear();
    for (final f in _flights) {
      f.node.detach();
    }
    _flights.clear();
    for (final n in [..._pile, ..._shown]) {
      n.detach();
    }
    _pile.clear();
    _shown.clear();
    for (final m in _missiles) {
      m.node.detach();
    }
    _missiles.clear();
    _cues.clear();
    _busy = 0;
    _hole.target = 0;
    _drama = _cold = 0;
    _dream
      ..sleep()
      ..chaos = 0;
  }

  String _plan = '';

  int _match = 0;

  /// Seats whoever is at the table, acts out [events], then matches whatever
  /// is still on show to [t].
  Future<void> sync(TableView t, [List<Json> events = const []]) =>
      _then(() => _sync(t, events));

  Future<void> _sync(TableView t, List<Json> events) async {
    final fresh = _table == null || t.match != _match;
    _match = t.match;
    _table = t;
    final mine = t.seats.indexWhere((s) => s.id == t.you);
    final order = [...t.seats.skip(mine), ...t.seats.take(mine)];
    final plan = order.map((s) => '${s.id}${s.face}').join(',');
    if (plan != _plan || atHome) {
      _plan = plan;
      _homeFace = null;
      final ticket = ++_seating;
      await _cards.ready({for (final s in order) s.back});
      final n = order.length;
      // The nearest seats stay clear of the camera.
      final first = switch (n) {
        3 => 2.2,
        4 => 1.75,
        5 => 1.55,
        6 => 1.2,
        _ => 0.88,
      };
      final placed = await Future.wait([
        for (var i = 0; i < n; i++)
          () async {
            final angle = i == 0
                ? 0.0
                : n == 2
                ? pi
                : first + (i - 1) * (2 * pi - 2 * first) / (n - 2);
            final old = _places[order[i].id];
            final spot = Vector3(-sin(angle) * _seatX, 0, cos(angle) * _seatZ);
            if (old != null &&
                old.face == order[i].face &&
                old.spot.distanceTo(spot) < 0.01) {
              return old;
            }
            return _seatAt(
              order[i].id,
              order[i].face,
              angle,
              order[i].id.hashCode,
            );
          }(),
      ]);
      if (ticket != _seating) return;
      if (_places.containsKey('home')) _clearTable();
      for (final p in _places.values.toList()) {
        if (!placed.contains(p)) {
          _remove(p);
          _places.remove(p.id);
        }
      }
      for (final p in placed) {
        if (_places[p.id] == p) continue;
        _places[p.id] = p;
        scene.add(p.node);
        if (_me != null) p.actor.wave();
      }
      _me = t.you;
      if (_shot == _Shot.home) _shot = _Shot.wide;
      _placeClock(first / 2);
    }
    if (fresh && t.dealing) deal(t);
    events.forEach(perform);
    _settle();
  }

  TableView? _table;

  void _hold(_Place p, int count, String back) {
    if (p.cards == count && p.back == back && (p.fan != null || count == 0)) {
      return;
    }
    p
      ..cards = count
      ..back = back
      ..fan?.detach();
    p.fan = null;
    p.actor.holdingCards = count > 0;
    if (count == 0) return;
    p.actor.model.add(p.fan = _cards.fan(count, back));
  }

  /// Brings every fan, the pile and every mood in line with the game.
  void _settle() {
    final t = _table;
    if (t == null || atHome) return;
    final g = t.game;
    for (final p in _places.values) {
      final seat = t.seat(p.id);
      if (seat == null) continue;
      final playing = g != null && t.status == 'playing' && !_dealing;
      if (_busy == 0) _hold(p, playing ? g.count(p.id) : 0, seat.back);
      p.actor
        ..frozen = playing && g.frozen(p.id)
        ..asleep =
            t.status == 'playing' && !seat.bot && (!seat.connected || seat.away)
        ..thinking = playing && t.turn == p.id && !p.actor.frozen
        ..sulking = t.status == 'results' && t.results?.last.id == p.id
        ..gloating = t.status == 'results' && t.results?.first.id == p.id;
    }
    _cold = g != null && t.status == 'playing' && g.frozen(t.you) ? 0.8 : 0;
    if (g == null || t.status != 'playing') {
      if (_busy == 0) _setPile(0);
    } else if (_busy == 0 && !_dealing) {
      _setPile(g.pile);
    }
    _gaze();
  }

  void _gaze() {
    final t = _table, g = t?.game;
    if (atHome) {
      final a = _places['home']?.actor;
      a?.gaze = a.toOwn(_eye.value);
    }
    if (t == null || atHome) return;
    final watched = _spot ?? (t.status == 'playing' ? g?.turn : g?.winner);
    for (final p in _places.values) {
      final to = _places[watched];
      p.actor.gaze = to == null || to == p
          ? (to == p && watched != t.you ? null : p.actor.toOwn(_eye.value))
          : p.actor.toOwn(to.id == _me ? _eye.value : to.actor.faceAt);
    }
  }

  // -------------------------------------------------------------------- cards

  final List<Node> _pile = [];
  final List<Node> _shown = [];
  final List<Flight> _flights = [];
  final List<_Missile> _missiles = [];
  final List<_Cue> _cues = [];

  /// How many performances are holding cards mid-air.
  int _busy = 0;
  bool _dealing = false;
  final _hole = Spring(0, stiffness: 40, damping: 9);
  double _spin = 0;

  static Quaternion _faceDown(double yaw) =>
      euler(yaw, 0, 0) * euler(0, pi / 2, 0);

  Vector3 _pileSpot(int i) {
    final r = Random(i * 7919 + 5);
    return pileAt +
        Vector3(
          (r.nextDouble() - 0.5) * 0.26,
          0.003 + min(i, 22) * 0.0034,
          (r.nextDouble() - 0.5) * 0.24,
        );
  }

  double _pileYaw(int i) => Random(i * 104729 + 3).nextDouble() * 2 * pi;

  void _setPile(int count) {
    final want = min(count, 24);
    while (_pile.length > want) {
      _pile.removeLast().detach();
    }
    while (_pile.length < want) {
      _dropOnPile(_cards.make(back: 'sunburst'));
    }
  }

  void _dropOnPile(Node card) {
    if (_pile.length >= 24) {
      card.detach();
      return;
    }
    card
      ..position = _pileSpot(_pile.length)
      ..rotation = _faceDown(_pileYaw(_pile.length))
      ..scale = Vector3.all(1);
    if (card.parent == null) scene.add(card);
    _pile.add(card);
  }

  void _fly(Flight f) {
    scene.add(f.node);
    f.node.visible = false;
    _flights.add(f);
  }

  void _at(double seconds, void Function() run) =>
      _cues.add(_Cue(seconds, run));

  /// Where a player's cards are held, or the screen edge for this phone's
  /// own player.
  Vector3 _handOf(String id) => id == _me || !_places.containsKey(id)
      ? _eye.value + Vector3(0, -1.5, -1.2)
      : _places[id]!.actor.cardsAt;

  Quaternion _held(String id) => id == _me || !_places.containsKey(id)
      ? euler(0, -0.6, 0)
      : euler(yawOf(-_places[id]!.spot), 0, 0) * euler(pi, 0, 0);

  // -------------------------------------------------------------------- events

  void _sound(Sfx s) => onSound?.call(s);

  /// Acts out one event from the host.
  void perform(Json e) {
    final by = e['by'] as String?, target = e['target'] as String?;
    final actor = _places[by]?.actor;
    switch (e['type']) {
      case 'play':
        _performPlay(by!, e['count']! as int);
      case 'pass':
        actor?.pass();
        _at(0.24, () => _sound(Sfx.tap));
        _at(0.58, () => _sound(Sfx.tap));
      case 'call':
        _performCall(e);
      case 'burn':
        _performBurn();
      case 'throw':
        _performThrow(
          by!,
          target!,
          enumByNameOr(Throwable.values, e['item'], Throwable.tomato),
        );
      case 'secret':
        actor?.scheme();
        _sound(Sfx.power);
      case 'power':
        _performPower(by!, e['power']! as String, target);
      case 'super':
        _performPower(by!, e['power']! as String, target);
        _drama = 0.7;
        _at(1.3, () => _drama = 0);
      case 'skipped':
        actor?.gasp();
      case 'win':
        _performWin(by!);
    }
  }

  static T enumByNameOr<T extends Enum>(
    List<T> all,
    Object? name,
    T fallback,
  ) => all.where((v) => v.name == name).firstOrNull ?? fallback;

  void _performPlay(String by, int count) {
    final place = _places[by];
    if (place == null) return;
    final back = _table?.seat(by)?.back ?? 'sunburst';
    _busy++;
    place.actor.play(pileAt);
    final mine = by == _me;
    for (var i = 0; i < count; i++) {
      final slot = _pile.length + _flights.length + i;
      _fly(
        Flight(
          _cards.make(back: back),
          delay: (mine ? 0.02 : 0.42) + i * 0.07,
          seconds: mine ? 0.45 : 0.40,
          from: () => mine ? _handOf(by) : place.actor.handAt,
          to: () => _pileSpot(min(slot, 23)),
          turnFrom: _held(by),
          turnTo: _faceDown(_pileYaw(min(slot, 23))),
          height: mine ? 0.45 : 0.16,
          onLand: () => _sound(Sfx.card),
        ),
      );
    }
    if (!mine) _hold(place, max(0, place.cards - count), back);
    _at(1.1, () {
      _busy--;
      _settle();
    });
  }

  String? _spot;
  double _callEnds = 0;

  static const _flipStart = 1.25, _flipGap = 0.45;

  /// Seconds from a call until everyone knows, and until the pile moves.
  static double verdictAt(int cards) => _flipStart + _flipGap * cards + 0.35;
  static double pileMoves(int cards) => verdictAt(cards) + 1.35;

  void _performCall(Json e) {
    final by = e['by']! as String, against = e['against']! as String;
    final loser = e['loser']! as String;
    final honest = e['honest'] == true, mirrored = e['mirrored'] == true;
    final faces = (e['cards']! as List).cast<CardId>();
    final accuser = _places[by]?.actor, accused = _places[against]?.actor;
    _busy++;
    _spot = against;

    // The accusation.
    final accusedAt = against == _me
        ? _eye.value + Vector3(0, -0.2, -0.6)
        : accused?.faceAt ?? pileAt;
    accuser?.accuse(accusedAt);
    _at(0.24, () {
      _sound(Sfx.bluff);
      _shake = 0.09;
      _hop();
    });
    onShout?.call(Shout.bluff, by);
    _shot = _Shot.seat;
    _star = by;
    _dream
      ..watch(_places[against]?.spot ?? pileAt)
      ..chaos = 1;
    _drama = 0.75;
    _at(0.15, () => accused?.sweat());
    for (final p in _places.values) {
      if (p.id != by && p.id != against) {
        p.actor.gasp(delay: 0.25 + _rng.nextDouble() * 0.3);
      }
    }
    _at(1.0, () {
      _star = against;
      _shot = against == _me ? _Shot.pile : _Shot.seat;
    });

    // The cards rise and turn over one at a time.
    const start = _flipStart, gap = _flipGap;
    _at(start - 0.25, () => _shot = _Shot.pile);
    for (var i = 0; i < faces.length; i++) {
      final card = _cards.make(
        face: faces[i],
        back: _table?.seat(against)?.back ?? 'sunburst',
      );
      final x = (i - (faces.length - 1) / 2) * 0.29;
      _at(start - 0.2, () {
        if (_pile.isNotEmpty) _pile.removeLast().detach();
        final show = Vector3(x, 1.42, 0.55);
        final toEye = euler(0, -0.32, 0);
        _fly(
          Flight(
            card,
            seconds: 0.42,
            from: () => pileAt + Vector3(x * 0.3, 0.09, 0),
            to: () => show,
            turnFrom: _faceDown(0),
            turnTo: toEye * euler(pi, 0, 0),
            height: 0.1,
            sizeTo: 1.75,
            onLand: () {
              _shown.add(card);
            },
          ),
        );
        _at(0.2 + gap * i + 0.24, () {
          _sound(Sfx.card);
          _turns.add((
            node: card,
            from: toEye * euler(pi, 0, 0),
            to: toEye,
            t: 0,
          ));
        });
      });
    }

    // The verdict.
    final verdict = verdictAt(faces.length);
    _at(verdict, () {
      _spot = loser;
      _star = loser;
      _shot = loser == _me ? _Shot.me : _Shot.launch;
      final shout = mirrored
          ? Shout.mirrored
          : honest
          ? Shout.honest
          : Shout.liar;
      onShout?.call(shout, mirrored ? by : against);
      _sound(honest && !mirrored ? Sfx.honest : Sfx.liar);
      _shake = 0.07;
      if (honest || mirrored) {
        accused?.smug();
        accuser?.facepalm();
      } else {
        accused?.guilty();
        _places[against]?.ride = 1.9;
      }
      for (final p in _places.values) {
        if (p.id != by && p.id != against) {
          p.actor.laugh(delay: _rng.nextDouble() * 0.3);
        }
      }
      if (!honest && !mirrored) accuser?.laugh(delay: 0.25);
    });

    // The pile finds its new owner.
    _at(pileMoves(faces.length), () {
      final all = [..._shown, ..._pile];
      _shown.clear();
      _pile.clear();
      final burnt = e['shielded'] == true ? all.length ~/ 2 : 0;
      for (var i = 0; i < all.length; i++) {
        final n = all[i], burn = i < burnt;
        final from = n.position, turnNow = n.rotation, size = n.scale.x;
        n.detach();
        _fly(
          Flight(
            n..scale = Vector3.all(size),
            delay: i * 0.035,
            seconds: 0.5,
            from: () => from,
            to: () => burn ? pileAt - Vector3(0, 0.1, 0) : _handOf(loser),
            turnFrom: turnNow,
            turnTo: burn ? _faceDown(4) : _held(loser),
            height: burn ? 0.4 : 0.3,
            sizeTo: burn ? 0.1 : 0.9,
            spins: burn ? 2 : 0,
            onLand: n.detach,
          ),
        );
      }
      if (burnt > 0) {
        _hole.target = 0.8;
        _at(0.9, () => _hole.target = 0);
        _sound(Sfx.burn);
      }
      _sound(Sfx.deal);
    });
    _callEnds = _time + verdict + 2.3;
    _at(verdict + 2.3, () {
      _busy--;
      _spot = null;
      _shot = _Shot.wide;
      _drama = 0;
      _dream
        ..sleep()
        ..chaos = 0;
      _settle();
    });
  }

  void _hop() {
    for (final n in _pile) {
      final at = n.position;
      _hops.add((node: n, at: at, t: 0, high: 0.05 + _rng.nextDouble() * 0.10));
    }
  }

  final List<({Node node, Vector3 at, double t, double high})> _hops = [];
  final List<({Node node, Quaternion from, Quaternion to, double t})> _turns =
      [];

  /// The middle of the table opens and swallows the pile.
  void _performBurn() {
    _busy++;
    _hole.target = 1;
    _dream.chaos = 0.4;
    _sound(Sfx.burn);
    final all = _pile.toList();
    _pile.clear();
    for (var i = 0; i < all.length; i++) {
      final n = all[all.length - 1 - i], at = n.position, now = n.rotation;
      n.detach();
      _fly(
        Flight(
          n,
          delay: 0.25 + i * 0.03,
          seconds: 0.55,
          from: () => at,
          to: () => pileAt - Vector3(0, 0.02, 0),
          turnFrom: now,
          turnTo: _faceDown(i * 1.0),
          height: 0.22,
          spins: 2.5,
          sizeTo: 0.03,
          onLand: n.detach,
        ),
      );
    }
    for (final p in _places.values) {
      p.actor.gaze = p.actor.toOwn(pileAt);
    }
    _at(1.5, () {
      _hole.target = 0;
      _dream.chaos = 0;
      _busy--;
      _settle();
    });
  }

  static const _juice = {
    Throwable.tomato: Color(0xFFD8261A),
    Throwable.egg: Color(0xFFFFC531),
    Throwable.balloon: Color(0xFF6CC4F5),
    Throwable.cake: Color(0xFFFFF6EA),
    Throwable.goldTomato: Color(0xFFFFB52B),
  };

  Node _prop(Throwable item) {
    final gold = item == Throwable.goldTomato;
    final n = _props[gold ? 'tomato' : item.name]!.clone();
    if (gold) {
      _paint(n, const Color(0xFFFFB92E), metal: 0.95, rough: 0.2);
    }
    return n;
  }

  void _paint(Node n, Color c, {double metal = 0, double rough = 0.2}) {
    for (final m in n.meshNodes) {
      final mesh = m.mesh!;
      m.mesh = Mesh.primitives(
        primitives: [
          for (final p in mesh.primitives)
            MeshPrimitive(
              p.geometry,
              PhysicallyBasedMaterial()
                ..setBaseColor(c.toRgba())
                ..metallicFactor = metal
                ..roughnessFactor = rough,
            ),
        ],
      );
    }
  }

  void _performThrow(String by, String at, Throwable item) {
    final from = _places[by], to = _places[at];
    final mine = by == _me, atMe = at == _me;
    if (to == null) return;
    final aim = atMe ? _eye.value + Vector3(0, -0.05, -0.5) : to.actor.faceAt;
    from?.actor.throwAt(aim);
    _at(mine ? 0.05 : Actor.release, () {
      _sound(Sfx.whoosh);
      final start = mine
          ? _eye.value + Vector3(0.5, -0.9, -0.8)
          : from?.actor.handAt ?? pileAt;
      final node = _prop(item);
      scene.add(node..scale = Vector3.all(1.5));
      _missiles.add(
        _Missile(
          node,
          start,
          () => atMe
              ? _eye.value + (_look.value - _eye.value).normalized() * 0.55
              : to.actor.faceAt,
          () {
            node.detach();
            _sound(switch (item) {
              Throwable.slipper => Sfx.thwack,
              Throwable.balloon => Sfx.splash,
              Throwable.rose => Sfx.coin,
              _ => Sfx.splat,
            });
            if (atMe) {
              onSplat?.call(item);
              _shake = 0.05;
            } else {
              to.actor.hit(nice: item == Throwable.rose);
              _stick(to, item);
              for (final p in _places.values) {
                if (p != to && p != from && !p.actor.busy) {
                  p.actor.laugh(delay: 0.1 + _rng.nextDouble() * 0.4);
                }
              }
            }
          },
        ),
      );
    });
  }

  /// Leaves a mess on the face, or a rose behind the ear.
  void _stick(_Place p, Throwable item) {
    final Node n;
    final double life;
    if (item == Throwable.rose || item == Throwable.slipper) {
      if (item == Throwable.slipper) return;
      n = _prop(item)
        ..position = Vector3(0.16, 0.24, 0.10)
        ..rotation = euler(0.5, 0.4, -0.9)
        ..scale = Vector3.all(1.3);
      life = 14;
    } else {
      n = _props['splat']!.clone();
      _paint(n, _juice[item]!, rough: 0.15);
      final muzzle = switch (p.face) {
        'crocodile' => 0.40,
        'elephant' => 0.24,
        'fox' => 0.24,
        _ => 0.245,
      };
      n
        ..position = Vector3(
          (_rng.nextDouble() - 0.5) * 0.10,
          0.13 + _rng.nextDouble() * 0.05,
          muzzle,
        )
        ..rotation = euler(0, 0, _rng.nextDouble() * 6)
        ..scale = Vector3.all(1.15);
      life = item == Throwable.balloon ? 2.2 : 6;
    }
    p.actor.headNode.add(n);
    p.stuck.add((node: n, born: _time, life: life));
    while (p.stuck.length > 4) {
      p.stuck.removeAt(0).node.detach();
    }
  }

  void _performPower(String by, String power, String? target) {
    final actor = _places[by]?.actor, other = _places[target]?.actor;
    switch (power) {
      case 'freeze':
        actor?.throwAt(other?.faceAt ?? pileAt);
        _sound(Sfx.freeze);
        _at(0.4, () => other?.gasp());
      case 'swap' || 'potato':
        if (target == null) return;
        actor?.throwAt(other?.faceAt ?? pileAt);
        _sound(Sfx.power);
        final back = _table?.seat(by)?.back ?? 'sunburst';
        for (var i = 0; i < (power == 'swap' ? 2 : 2); i++) {
          final to = power == 'swap' && i == 1 ? by : target;
          final from = to == by ? target : by;
          _fly(
            Flight(
              _cards.make(back: back),
              delay: 0.4 + 0.12 * i,
              seconds: 0.6,
              from: () => _handOf(from),
              to: () => _handOf(to),
              turnFrom: _held(from),
              turnTo: _held(to),
              height: 0.5,
              spins: 2,
              onLand: () => other?.gasp(),
            ),
          );
        }
      case 'wildfire':
        actor?.cheer(seconds: 1.6);
      default:
        actor?.scheme();
        _sound(Sfx.power);
    }
  }

  void _performWin(String by) {
    // A last-call challenge is acted out first.
    final wait = max(0.0, _callEnds - _time);
    _at(0.2 + wait, () {
      _spot = by;
      _star = by;
      _shot = by == _me ? _Shot.me : _Shot.seat;
      _sound(Sfx.win);
      onShout?.call(Shout.win, by);
      _places[by]?.actor.cheer(seconds: 6);
      _dream.chaos = 0.5;
    });
    _at(4.6 + wait, () {
      _spot = null;
      _shot = _Shot.wide;
      _dream.chaos = 0;
      _settle();
    });
  }

  /// Cards fly out to everyone.
  void deal(TableView t) {
    final g = t.game;
    if (g == null) return;
    _dealing = true;
    _setPile(0);
    for (final p in _places.values) {
      p.actor.stop();
      _hold(p, 0, p.back);
    }
    var i = 0;
    for (var round = 0; round < 5; round++) {
      for (final p in _places.values) {
        final last = round == 4;
        _fly(
          Flight(
            _cards.make(back: t.seat(p.id)?.back ?? 'sunburst'),
            delay: 0.15 + i * 1.5 / (5 * _places.length),
            seconds: 0.36,
            from: () => pileAt + Vector3(0, 0.12, 0),
            to: () => _handOf(p.id),
            turnFrom: _faceDown(0),
            turnTo: _held(p.id),
            height: 0.3,
            spins: 1,
            onLand: () {
              if (!last) return;
              _hold(p, g.count(p.id), t.seat(p.id)?.back ?? 'sunburst');
            },
          ),
        );
        i++;
      }
    }
    _sound(Sfx.deal);
    _at(2.1, () {
      _dealing = false;
      _settle();
    });
  }

  // -------------------------------------------------------------------- camera

  _Shot _shot = _Shot.home;
  String? _star;
  double _shake = 0;
  final _eye = Spring3(Vector3(0, 1.7, 1.6), stiffness: 26, damping: 10);
  final _look = Spring3(Vector3(0, 1.0, -1.6), stiffness: 34, damping: 11.5);
  final _fov = Spring(50, stiffness: 26, damping: 10);
  double _aspect = 0.5;
  bool _started = false;

  void _aimCamera(double dt) {
    final sway = Vector3(0.05 * sin(_time * 0.31), 0.03 * sin(_time * 0.43), 0);
    Vector3 eye, look;
    var fov = 58.0;
    final star = _places[_star];
    switch (_shot) {
      case _Shot.home:
        eye = Vector3(0.18, 1.62, 1.55);
        look = Vector3(0, 0.92, -1.6);
        fov = 54;
      case _Shot.wide:
        eye = Vector3(0, 2.62, 5.0);
        look = Vector3(0, 0.62, -0.75);
        fov = 63;
      case _Shot.pile:
        eye = Vector3(0, 2.35, 3.6);
        look = Vector3(0, 0.95, 0.1);
        fov = 54;
      case _Shot.seat when star != null && star.id != _me:
        final head = star.spot + Vector3(0, 1.22, 0);
        final toward = (Vector3(0, 2.0, 3.2) - head)..normalize();
        eye = head + toward * 2.15;
        look = head + Vector3(0, -0.36, 0);
        fov = 50;
      case _Shot.launch when star != null && star.id != _me:
        // Room for a neck, a chair and some dignity to fly.
        final head = star.spot + Vector3(0, 1.5, 0);
        final toward = (Vector3(0, 2.0, 3.6) - head)..normalize();
        eye = head + toward * 3.1;
        look = head + Vector3(0, -0.12, 0);
        fov = 56;
      case _Shot.me when _me != null:
        eye = Vector3(0.45, 1.85, -1.15);
        look = Vector3(0, 1.10, _seatZ);
        fov = 56;
      default:
        eye = Vector3(0, 2.6, 4.2);
        look = Vector3(0, 0.6, -0.2);
        fov = 58;
    }
    // Wide screens need less height to fit the same table.
    if (_aspect > 0.62) {
      fov *= mix(1, 0.72, ((_aspect - 0.62) / 0.9).clamp(0, 1));
    }
    _eye.target = eye + sway;
    _look.target = look;
    _fov.target = fov;
    if (!_started) {
      _started = true;
      _eye.jump(eye + Vector3(0, 1.6, 2.5));
      _look.jump(look);
    }
    _eye.tick(dt);
    _look.tick(dt);
    _fov.tick(dt);
    _shake *= exp(-dt * 6);
    final me = _places[_me];
    // Your own animal would block the view, unless the camera is on it.
    if (me != null) me.node.visible = _eye.value.z < 0.9;
  }

  PerspectiveCamera get camera {
    final jolt = Vector3(sin(_time * 71) * _shake, cos(_time * 83) * _shake, 0);
    return PerspectiveCamera(
      position: _eye.value + jolt,
      target: _look.value + jolt * 0.5,
      fovRadiansY: _fov.value * pi / 180,
      fovNear: 0.1,
      fovFar: 160,
    );
  }

  /// Where a point in the world lands on a screen of [size].
  Offset? project(Vector3 at, Size size) {
    final p = camera.worldToScreen(at, Size2D(size.width, size.height));
    return p == null ? null : Offset(p.x, p.y);
  }

  Offset? headOnScreen(String id, Size size) {
    final p = _places[id];
    if (p == null || id == _me) return null;
    return project(p.actor.headAt + Vector3(0, 0.34, 0), size);
  }

  /// The opponent whose face is under a tap.
  String? hit(Offset tap, Size size) {
    String? best;
    var near = max(46.0, size.width * 0.12);
    for (final p in _places.values) {
      if (p.id == _me || atHome) continue;
      final at = project(p.actor.faceAt - Vector3(0, 0.08, 0), size);
      if (at == null) continue;
      final d = (at - tap).distance;
      if (d < near) {
        near = d;
        best = p.id;
      }
    }
    return best;
  }

  /// False while the camera is on one player.
  bool get wide => _shot == _Shot.wide;

  /// Seconds until the current performance is over.
  double get busyFor => max(0, _callEnds - _time);

  // --------------------------------------------------------------------- time

  double _time = 0;
  double? _clockLeft;

  /// How much of the current turn remains, 0 to 1, or null for no clock.
  set clock(double? left) => _clockLeft = left;

  void _placeClock(double angle) {
    // On the rim, in the gap beside this phone's own seat.
    final x = sin(angle) * 1.0, z = cos(angle) * 1.35;
    final out = Vector3(x / 1.0, 0, z / (1.35 * 1.35))..normalize();
    _clock.node
      ..position = Vector3(x, tableTop + 0.022, z) + out * 0.03
      ..rotation = euler(yawOf(out), 0, 0);
  }

  void tick(double elapsed, Size size) {
    final dt = elapsed.clamp(0.0, 0.1);
    _time += dt;
    _aspect = size.width / max(1, size.height);

    for (final c in _cues.toList()) {
      c.left -= dt;
      if (c.left <= 0 && _cues.remove(c)) c.run();
    }
    _aimCamera(dt);

    for (final f in _flights.toList()) {
      if (!f.tick(dt)) continue;
      _flights.remove(f);
      final toPile = f.to().distanceTo(pileAt) < 0.3 && f.sizeTo == 1;
      if (toPile) {
        _dropOnPile(f.node);
      } else if (!_shown.contains(f.node)) {
        f.node.detach();
      }
    }
    for (final m in _missiles.toList()) {
      m.t += dt / _Missile.seconds;
      if (m.t >= 1) {
        _missiles.remove(m);
        m.land();
        continue;
      }
      m.node
        ..position =
            mix3(m.from, m.to(), m.t) + Vector3(0, sin(m.t * pi) * 0.55, 0)
        ..rotation = euler(m.t * 3, m.t * 11, m.t * 5);
    }
    for (var i = _turns.length - 1; i >= 0; i--) {
      final f = _turns[i], t = min(1.0, f.t + dt / 0.32);
      final k = t * t * (3 - 2 * t);
      f.node.rotation = f.to * euler(pi * (1 - k), 0, 0);
      _turns[i] = (node: f.node, from: f.from, to: f.to, t: t);
      if (t >= 1) _turns.removeAt(i);
    }
    for (var i = _hops.length - 1; i >= 0; i--) {
      final h = _hops[i], t = min(1.0, h.t + dt / 0.45);
      if (!_pile.contains(h.node)) {
        _hops.removeAt(i);
        continue;
      }
      h.node.position = h.at + Vector3(0, sin(t * pi) * h.high, 0);
      _hops[i] = (node: h.node, at: h.at, t: t, high: h.high);
      if (t >= 1) _hops.removeAt(i);
    }

    if ((_nextGaze -= dt) <= 0) {
      _nextGaze = 0.25;
      if (_hole.target == 0) _gaze();
    }
    for (final p in _places.values) {
      p.actor.tick(dt);
      final fan = p.fan;
      if (fan != null) {
        fan
          ..position = p.actor.leftHand + Vector3(-0.035, 0.135, 0.055)
          ..rotation = euler(0.12, 0.20, 0.10);
      }
      if (p.ride > 0) {
        // The chair takes the guilty for a ride.
        p.ride = max(0, p.ride - dt);
        final k = 1 - p.ride / 1.9;
        final up = sin(k * pi);
        p.node
          ..position = p.spot + Vector3(0, up * 0.55, 0)
          ..rotation = euler(
            yawOf(-p.spot) + ramp(k, 0.1, 0.9) * 2 * pi,
            0,
            0.10 * sin(k * 20) * up,
          );
      }
      p.stuck.removeWhere((s) {
        final age = _time - s.born;
        if (age > s.life) {
          s.node.detach();
          return true;
        }
        final fade = ((s.life - age) / 0.6).clamp(0.02, 1.0);
        if (fade < 1) s.node.scale = Vector3.all(1.15 * fade);
        return false;
      });
    }

    final danger = _drama.clamp(0.0, 1.0);
    _dramaNow += (danger - _dramaNow) * (1 - exp(-dt * 4));
    _coldNow += (_cold - _coldNow) * (1 - exp(-dt * 3));
    if ((_dramaNow - _shownDrama).abs() > 0.01 ||
        (_coldNow - _shownCold).abs() > 0.01) {
      _shownDrama = _dramaNow;
      _shownCold = _coldNow;
      _setLook(_dramaNow, _coldNow);
    }

    _hole.tick(dt);
    _spin += dt * (0.5 + 5 * _dramaNow + 9 * _hole.value.abs());
    _spiral.parameters
      ..setFloat('phase', _spin % (2 * pi * 100))
      ..setFloat('hole', _hole.value.clamp(0.0, 1.0))
      ..setFloat('glow', _dramaNow * 0.8);
    _clock.tick(dt, _clockLeft);
    _dream.tick(dt);
    frame.value++;
  }

  double _shownDrama = 0, _shownCold = 0;
  double _nextGaze = 0;
}

enum _Shot { home, wide, seat, launch, pile, me }
