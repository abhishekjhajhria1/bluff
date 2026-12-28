import 'dart:math';

import 'package:flutter_scene/scene.dart';

import 'math.dart';

/// Everything about a body that can be posed. Angles are radians, positions
/// are metres in the character's own space: +Z ahead, +Y up, +X to its left.
class Pose {
  double lean = 0, twist = 0, sway = 0;
  double nod = 0, look = 0, tilt = 0;

  /// 0 shut, 1 wide open.
  double jaw = 0;

  /// 1 raised, -1 pressed down over the eyes.
  double brow = 0;

  /// 1 worried, -1 angry.
  double worry = 0;

  /// 0 open, 1 closed.
  double lids = 0.12;

  /// 1 pricked up, -1 drooping.
  double ears = 0;

  /// Rubber neck, in metres.
  double neck = 0;
  double head = 1, eyes = 1;
  double lift = 0;

  Vector3 left = Vector3(0.13, 0.895, 0.40), right = Vector3(-0.27, 0.80, 0.37);
  Quaternion leftHand = _holding, rightHand = Quaternion.identity();
  double leftCurl = 0.9, rightCurl = 0.15;
  Vector3 tail = Vector3.zero();
  double trunk = 0;

  /// Extra turn of the head, taken at face value: whole turns look the same.
  double spin = 0;

  /// 1 flattened like a pancake, below 0 stretched tall.
  double squash = 0;
}

final _holding = euler(-0.5, -1.25, 0.3);
final _fist = euler(0, 0.1, 0);

/// Bends a [Pose] over a performance; `t` is seconds since it began.
typedef Performance = void Function(Pose pose, double t);

class _Act {
  _Act(this.seconds, this.perform, {this.delay = 0});
  final double seconds;
  final Performance perform;
  double delay;
  double time = 0;
}

/// One animal, alive at the table.
class Actor {
  Actor(this.model, this.kind, {int seed = 0}) : _rng = Random(seed) {
    for (final name in _joints) {
      final node = model.getChildByName(name);
      if (node != null) {
        _node[name] = node;
        _rest[name] = node.position;
      }
    }
    _phase = _rng.nextDouble() * 20;
    _nextBlink = _rng.nextDouble() * 3;
  }

  static const _joints = [
    'hips', 'spine', 'chest', 'neck', 'head', 'jaw', //
    'earL', 'earR', 'eyeL', 'eyeR', 'lidL', 'lidR', 'browL', 'browR',
    'armL', 'foreL', 'handL', 'fingersL', 'armR', 'foreR', 'handR', 'fingersR',
    'tail1', 'tail2', 'trunk1', 'trunk2', 'trunk3',
  ];

  /// The whole character. Place this in the world.
  final Node model;
  final String kind;
  final Random _rng;
  final Map<String, Node> _node = {};
  final Map<String, Vector3> _rest = {};
  final List<_Act> _acts = [];

  // ----------------------------------------------------- how they feel now

  bool thinking = false;
  bool frozen = false;
  bool asleep = false;
  bool holdingCards = true;
  bool gloating = false;
  bool sulking = false;

  /// Someone has closed their mouth for them.
  bool zipped = false;

  /// Something is going on that they shouldn't fidget through.
  bool tense = false;

  /// Seconds left of wading through treacle.
  double slowFor = 0;

  /// What they're looking at, in the character's own space.
  Vector3? gaze;

  double _time = 0;
  late double _phase;
  double _nextBlink = 0, _blink = 1;
  double _nextGlance = 0;
  Vector3 _glance = Vector3.zero();

  Spring _s(double v, [double k = 90, double d = 13]) =>
      Spring(v, stiffness: k, damping: d);

  late final _lean = _s(0),
      _twist = _s(0),
      _sway = _s(0),
      _nod = _s(0, 110, 14),
      _look = _s(0, 110, 14),
      _tilt = _s(0, 90, 11),
      _jaw = _s(0, 260, 20),
      _brow = _s(0, 180, 16),
      _worry = _s(0, 180, 16),
      _lids = _s(0.1, 320, 30),
      _ears = _s(0, 120, 7),
      _neck = _s(0, 150, 8),
      _head = _s(1, 170, 9),
      _eyes = _s(1, 220, 9),
      _lift = _s(0, 60, 9),
      _trunk = _s(0, 40, 6),
      _curlL = _s(0.9, 200, 22),
      _curlR = _s(0.1, 200, 22),
      _squash = _s(0, 420, 9);
  final _left = Spring3(Pose().left, stiffness: 150, damping: 19);
  final _right = Spring3(Pose().right, stiffness: 190, damping: 21);
  Quaternion _turnL = _holding, _turnR = Quaternion.identity();

  bool get busy => _acts.isNotEmpty;

  /// Where the character's own-space point [p] is in the world.
  Vector3 toWorld(Vector3 p) => model.globalTransform.transformed3(p);
  Vector3 toOwn(Vector3 world) =>
      (Matrix4.copy(model.globalTransform)..invert()).transformed3(world);

  Vector3 get headAt =>
      _node['head']!.globalTransform.transformed3(Vector3(0, 0.12, 0.02));
  Vector3 get faceAt =>
      _node['head']!.globalTransform.transformed3(Vector3(0, 0.10, 0.22));
  Vector3 get cardsAt => toWorld(_left.value + Vector3(-0.03, 0.12, 0.05));
  Vector3 get leftHand => _left.value;
  Vector3 get handAt => toWorld(_right.value + Vector3(0, 0.02, 0.09));
  Node get headNode => _node['head']!;

  /// How high the top of the head is above [headNode].
  double get crownHeight => switch (kind) {
    'elephant' || 'gorilla' => 0.375,
    'lion' => 0.43,
    'crocodile' => 0.24,
    'fox' => 0.29,
    _ => 0.32,
  };

  /// How far the snout sticks out in front of [headNode].
  double get snout => switch (kind) {
    'crocodile' => 0.45,
    'elephant' || 'fox' => 0.355,
    'gorilla' || 'lion' => 0.275,
    _ => 0.31,
  };

  // ------------------------------------------------------------ performances

  void _do(double seconds, Performance p, {double delay = 0}) => _acts
    ..clear()
    ..add(_Act(seconds, p, delay: delay));

  void stop() => _acts.clear();

  /// Reaches over to the pile, however far away it is, and lets go.
  void play(Vector3 pile, {double delay = 0}) {
    _do(1.15, (p, t) {
      final reach = bump(t, 0.28, 0.55, 0.70, 1.1);
      final pluck = ramp(t, 0, 0.22) * (1 - ramp(t, 0.30, 0.45));
      p.right = mix3(p.right, p.left + Vector3(-0.08, 0.06, 0.03), pluck);
      p.right = mix3(p.right, toOwn(pile) + Vector3(0, 0.10, -0.10), reach);
      p.rightCurl = mix(0.9, 0.05, ramp(t, 0.55, 0.66));
      p.lean += 0.22 * reach;
      p.nod += 0.15 * pluck;
      p.worry -= 0.2;
      p.tilt += 0.08 * reach;
    }, delay: delay);
  }

  /// Knocks twice: not this time.
  void pass() {
    _do(1.3, (p, t) {
      final up = max(0.0, sin(((t - 0.15) * 2 * pi / 0.34)));
      final on = bump(t, 0, 0.1, 0.85, 1.1);
      p.right = mix3(p.right, Vector3(-0.20, 0.80 + 0.11 * up, 0.44), on);
      p.rightHand = _fist;
      p.rightCurl = on;
      p.look += 0.30 * sin(t * 12) * bump(t, 0.2, 0.4, 0.9, 1.2);
      p.brow -= 0.3 * on;
      p.lids += 0.2 * on;
    });
  }

  /// Slams the table, then points a long rubber arm at someone.
  void accuse(Vector3 target) {
    final yaw = yawOf(toOwn(target));
    _do(3.0, (p, t) {
      final wind = bump(t, 0, 0.14, 0.18, 0.26);
      final slam = ramp(t, 0.20, 0.27);
      final point = ramp(t, 0.42, 0.62) * (1 - ramp(t, 2.5, 2.95));
      final face = toOwn(target);
      final near = face * ((face.length - 0.42) / face.length);
      p.right = mix3(p.right, Vector3(-0.24, 1.22, 0.20), wind);
      p.right = mix3(p.right, Vector3(-0.22, 0.80, 0.50), slam);
      p.right = mix3(p.right, Vector3(near.x, near.y - 0.12, near.z), point);
      p.right.y += 0.02 * sin(t * 22) * point;
      p.rightHand = euler(yaw * point, 0, -0.5 * point);
      p.rightCurl = mix(1, 0.0, point);
      p.lean += 0.38 * slam * (1 - ramp(t, 2.5, 3));
      p.twist += 0.35 * yaw.clamp(-1.0, 1.0) * point;
      p.lift += 0.07 * slam * (1 - ramp(t, 2.4, 2.9));
      final shout = bump(t, 0.30, 0.38, 1.25, 1.6);
      p.jaw = max(p.jaw, shout * (0.82 + 0.18 * sin(t * 30)));
      p.head += 0.22 * shout;
      p.worry = mix(p.worry, -1, slam);
      p.brow = mix(p.brow, -0.7, slam);
      p.eyes += 0.12 * slam;
      p.ears = mix(p.ears, -0.7, slam);
      p.trunk += 1.3 * shout;
    });
  }

  /// Someone just called them out and nobody knows yet.
  void sweat({double seconds = 6}) {
    _do(seconds, (p, t) {
      final jolt = bump(t, 0, 0.08, 0.2, 0.5);
      p.lift += 0.10 * jolt;
      p.eyes += 0.32 * bump(t, 0, 0.1, seconds - 0.6, seconds);
      p.nod = min(p.nod, 0.08);
      p.brow = 0.9;
      p.worry = 0.8;
      p.lids = 0;
      p.lean -= 0.16;
      p.jaw = max(p.jaw, 0.12 + 0.05 * sin(t * 26));
      p.look += 0.10 * sin(t * 5);
      p.sway += 0.012 * sin(t * 38);
      p.right = mix3(p.right, Vector3(-0.13, 1.06, 0.26), ramp(t, 0.3, 0.7));
      p.rightHand = euler(0.6, -0.9, 0.4);
      p.rightCurl = 0.5;
    });
  }

  /// Caught lying. The neck gives them away.
  void guilty() {
    _do(3.6, (p, t) {
      final pop = bump(t, 0, 0.12, 1.3, 1.8);
      _faceUp(p, pop);
      p.neck += 0.62 * pop;
      p.eyes += 0.75 * bump(t, 0, 0.1, 0.9, 1.4);
      p.head += 0.16 * pop * sin(t * 16);
      p.jaw = max(p.jaw, 1.0 * bump(t, 0, 0.1, 1.2, 1.7));
      p.brow = mix(1, -0.1, ramp(t, 1.4, 1.9));
      p.worry = 1;
      p.look += 0.9 * sin(t * 11) * pop;
      p.tilt += 0.35 * sin(t * 8.5) * pop;
      final hands = bump(t, 0.02, 0.18, 1.2, 1.7);
      p.right = mix3(p.right, Vector3(-0.40, 1.42, 0.10), hands);
      p.rightHand = euler(0, -1.4, 0);
      p.rightCurl = 0;
      p.ears = mix(1, -1, ramp(t, 1.3, 1.7));
      // Then it sinks in.
      final sad = ramp(t, 1.7, 2.3);
      p.nod += 0.50 * sad;
      p.lean += 0.20 * sad;
      p.lids = mix(p.lids, 0.55, sad);
      p.trunk -= 0.4 * sad;
    });
  }

  /// Caught, and the head won't stop going round.
  void spinOut() {
    _do(3.7, (p, t) {
      final whirl = bump(t, 0, 0.12, 1.3, 1.7);
      _faceUp(p, whirl);
      p.spin = ramp(t, 0.05, 1.6) * 6 * pi;
      p.neck += 0.26 * whirl;
      p.eyes += 0.5 * whirl;
      p.jaw = max(p.jaw, 0.85 * whirl);
      p.brow = 1;
      p.worry = 1;
      p.right = mix3(
        p.right,
        Vector3(-0.52, 1.25 + 0.10 * sin(t * 14), 0.12),
        whirl,
      );
      p.rightHand = euler(0, -1.4, 0);
      p.rightCurl = 0;
      _dizzy(p, t, bump(t, 1.5, 1.8, 3.1, 3.7));
    });
  }

  /// Looks up from the cards and moves them out of the way, so everyone gets
  /// to see the face.
  static void _faceUp(Pose p, double on, [double nod = 0]) {
    p.nod = mix(p.nod, nod, on);
    p.look = mix(p.look, 0, on * 0.7);
    p.left = mix3(p.left, Vector3(0.25, 0.86, 0.36), on);
  }

  /// Seeing stars.
  static void _dizzy(Pose p, double t, double on) {
    _faceUp(p, on);
    p.sway += 0.13 * sin(t * 5.3) * on;
    p.tilt += 0.42 * sin(t * 4.4) * on;
    p.nod += (0.12 + 0.10 * cos(t * 4.4)) * on;
    p.lids = mix(p.lids, 0.5 + 0.25 * sin(t * 8), on);
    p.jaw = max(p.jaw, 0.25 * on);
    p.ears = mix(p.ears, -0.8, on);
  }

  /// Caught. The head fills up with excuses, then lets go of them all at once.
  void inflate() {
    _do(3.8, (p, t) {
      final full = ramp(t, 0.05, 1.0) * (1 - ramp(t, 1.3, 1.85));
      final whee = bump(t, 1.3, 1.36, 1.7, 2.0);
      _faceUp(p, max(full, whee));
      p.head += 0.85 * full;
      p.eyes += 0.35 * full;
      p.neck += 0.22 * full;
      p.lift += 0.20 * full;
      p.brow = 1;
      p.worry = 1;
      p.lids = 0;
      p.jaw = max(p.jaw * (1 - full), whee * (0.7 + 0.3 * sin(t * 46)));
      p.look += 1.3 * sin(t * 23) * whee;
      p.tilt += 0.7 * sin(t * 17) * whee;
      p.right = mix3(p.right, Vector3(-0.42, 1.36, 0.18), full);
      p.rightHand = euler(0, -1.4, 0);
      p.rightCurl = 0;
      _dizzy(p, t, bump(t, 1.9, 2.2, 3.2, 3.8));
    });
  }

  /// Caught, and hoping nobody will look under the table.
  void sinkAway() {
    _do(3.8, (p, t) {
      final down = ramp(t, 0.15, 0.9) * (1 - ramp(t, 2.9, 3.6));
      p.lift -= 0.56 * down;
      p.eyes += 0.35 * bump(t, 0, 0.1, 3, 3.6);
      p.lids = 0;
      p.brow = 1;
      p.worry = 1;
      p.ears = -down;
      p.jaw = max(p.jaw, 0.6 * bump(t, 0, 0.08, 0.3, 0.6));
      p.nod = mix(p.nod, -0.10, down);
      p.look = mix(p.look, 0.75 * sin(t * 3.4), down);
      p.right = mix3(p.right, Vector3(-0.24, 0.80, 0.36), down);
      p.rightCurl = 0.55;
      if (!holdingCards) {
        p.left = mix3(p.left, Vector3(0.24, 0.80, 0.36), down);
        p.leftCurl = 0.55;
      }
    });
  }

  /// Caught. Faints face down on the table.
  void faint() {
    _do(3.8, (p, t) {
      final swoon = bump(t, 0.05, 0.4, 0.65, 0.95);
      final down = ramp(t, 0.80, 1.02) * (1 - ramp(t, 3.0, 3.6));
      p.lean += -0.34 * swoon + 1.02 * down;
      p.tilt += 0.4 * swoon + 0.35 * down;
      p.nod += -0.4 * swoon + 0.75 * down;
      p.eyes += 0.4 * bump(t, 0, 0.08, 0.3, 0.6);
      p.jaw = max(p.jaw, 0.8 * bump(t, 0, 0.08, 0.5, 0.9) + 0.2 * down);
      p.lids = mix(p.lids, 1, max(swoon, down));
      p.worry = 1;
      p.ears = -down;
      p.lift += 0.05 * bump(t, 1.0, 1.05, 1.08, 1.2);
      p.right = mix3(p.right, Vector3(-0.10, 1.38, 0.24), swoon);
      p.right = mix3(p.right, Vector3(-0.34, 0.80, 0.56), down);
      p.rightHand = euler(0, -1.1 * swoon, 0);
      p.rightCurl = 0.1;
      p.trunk += 1.2 * swoon;
    });
  }

  /// Told the truth, and knew it.
  void smug() {
    _do(3.4, (p, t) {
      final on = bump(t, 0, 0.25, 2.9, 3.4);
      p.lean -= 0.20 * on;
      p.tilt += 0.16 * on;
      p.nod -= 0.12 * on;
      p.lids = mix(p.lids, 0.45, on);
      p.brow = 0.5 * on;
      p.worry -= 0.4 * on;
      p.ears = 0.8;
      p.right = mix3(p.right, Vector3(-0.30, 1.16, 0.32), on);
      p.right.x += 0.05 * sin(t * 9) * on;
      p.rightHand = euler(0, -1.45, 0.25 * sin(t * 9));
      p.rightCurl = 0.45;
      p.jaw = max(p.jaw, 0.22 * on * (0.5 + 0.5 * sin(t * 14).abs()));
    });
  }

  /// Accused someone who was honest.
  void facepalm() {
    _do(3.2, (p, t) {
      final on = bump(t, 0.1, 0.35, 2.6, 3.1);
      p.right = mix3(p.right, Vector3(-0.04, 1.23, 0.33), on);
      p.rightHand = euler(0.35, -1.5, 0.5);
      p.rightCurl = 0.35;
      p.nod += 0.42 * on;
      p.look += 0.18 * sin(t * 7) * on;
      p.lids = mix(p.lids, 1, on);
      p.worry = on;
      p.ears = -on;
      p.lean += 0.16 * on;
    }, delay: 0.1);
  }

  void laugh({double delay = 0}) {
    _do(2.6, (p, t) {
      final on = bump(t, 0, 0.2, 2.1, 2.6);
      final ha = sin(t * 19).abs();
      p.lean += on * (-0.14 + 0.07 * ha);
      p.nod += on * (-0.26 + 0.10 * ha);
      p.tilt += on * 0.10 * sin(t * 3.2);
      p.jaw = max(p.jaw, on * (0.45 + 0.45 * ha));
      p.lids = mix(p.lids, 0.72, on);
      p.brow = 0.8 * on;
      p.head += 0.10 * on * ha;
      p.lift += 0.025 * ha * on;
      p.ears = 0.6;
      // Slapping the table.
      p.right = mix3(
        p.right,
        Vector3(-0.27, 0.80 + 0.12 * max(0.0, sin(t * 13)), 0.42),
        on,
      );
      p.trunk += 0.9 * on * ha;
    }, delay: delay);
  }

  void gasp({double delay = 0}) {
    _do(1.5, (p, t) {
      final on = bump(t, 0, 0.12, 1.0, 1.5);
      p.jaw = max(p.jaw, 0.7 * on);
      p.eyes += 0.35 * on;
      p.lids = 0;
      p.brow = on;
      p.lean -= 0.14 * on;
      p.ears = on;
      p.neck += 0.10 * on;
    }, delay: delay);
  }

  /// Winds up and throws. The object should leave the hand 0.42 s in.
  static const release = 0.42;
  void throwAt(Vector3 target) {
    final yaw = yawOf(toOwn(target)).clamp(-1.2, 1.2);
    _do(1.0, (p, t) {
      final back = bump(t, 0, 0.26, 0.30, 0.42);
      final through = bump(t, 0.32, 0.44, 0.60, 0.95);
      p.right = mix3(p.right, Vector3(-0.36, 1.30, -0.22), back);
      p.right = mix3(p.right, Vector3(-0.16 + 0.35 * yaw, 1.12, 0.58), through);
      p.rightHand = euler(yaw * through, mix(-1.3, 0.5, through), 0);
      p.rightCurl = mix(0.8, 0, ramp(t, 0.38, 0.46));
      p.lean += -0.24 * back + 0.34 * through;
      p.twist += -0.5 * back + 0.45 * through;
      p.jaw = max(p.jaw, 0.5 * through);
      p.worry = -0.6;
    });
  }

  /// Something soft lands on their face.
  void hit({bool nice = false}) {
    _do(nice ? 2.4 : 1.7, (p, t) {
      final snap = bump(t, 0, 0.06, 0.12, 0.5);
      if (nice) {
        final glow = bump(t, 0.1, 0.4, 1.9, 2.4);
        p.lids = mix(p.lids, 0.8, glow);
        p.tilt += 0.28 * glow;
        p.head += 0.08 * glow;
        p.ears = glow;
        p.brow = 0.6 * glow;
        return;
      }
      p.nod -= 0.85 * snap;
      p.lean -= 0.45 * snap;
      p.neck += 0.12 * snap;
      p.lids = bump(t, 0, 0.04, 0.55, 0.8);
      p.eyes += 0.2 * ramp(t, 0.6, 0.8);
      p.jaw = max(p.jaw, 0.55 * bump(t, 0, 0.05, 0.7, 1.1));
      // Shakes it off like a wet dog.
      p.look += 0.75 * sin(t * 26) * bump(t, 0.6, 0.75, 1.2, 1.5);
      p.worry = 0.7;
      p.ears = 0.9 * sin(t * 26) * bump(t, 0.6, 0.75, 1.2, 1.5) - 0.3;
      p.trunk += 1.2 * snap;
    });
  }

  void cheer({double seconds = 5}) {
    _do(seconds, (p, t) {
      final on = bump(t, 0, 0.2, seconds - 0.5, seconds);
      final hop = sin(t * 7.5).abs();
      p.lift += 0.16 * hop * on;
      p.right = mix3(
        p.right,
        Vector3(-0.38 + 0.08 * sin(t * 15), 1.62, 0.14),
        on,
      );
      p.left = mix3(p.left, Vector3(0.38 + 0.08 * sin(t * 15), 1.62, 0.14), on);
      p.rightHand = p.leftHand = euler(0, -1.45, 0);
      p.rightCurl = p.leftCurl = 0.1;
      p.jaw = max(p.jaw, on * (0.6 + 0.3 * sin(t * 15)));
      p.lids = mix(p.lids, 0.5, on);
      p.brow = on;
      p.ears = on;
      p.tilt += 0.22 * sin(t * 7.5) * on;
      p.twist += 0.16 * sin(t * 3.7) * on;
      p.neck += 0.10 * hop * on;
      p.trunk += 1.5 * on;
    });
  }

  /// Gets down, as far as a chair allows.
  void dance({double seconds = 4.2}) {
    _do(seconds, (p, t) {
      final on = bump(t, 0, 0.25, seconds - 0.4, seconds);
      _faceUp(p, on);
      final beat = t * 2 * pi * 1.05, step = sin(beat);
      p.sway += 0.24 * step * on;
      p.twist += 0.38 * sin(beat + 0.6) * on;
      p.tilt -= 0.24 * step * on;
      p.look += 0.25 * sin(beat * 0.5) * on;
      p.lift += 0.10 * step.abs() * on;
      p.nod += 0.16 * sin(beat * 2) * on;
      // One finger at the ceiling, then across to the floor.
      final up = 0.5 + 0.5 * sin(beat * 0.5);
      p.right = mix3(
        p.right,
        mix3(Vector3(0.10, 0.96, 0.42), Vector3(-0.46, 1.66, 0.16), up),
        on,
      );
      p.rightHand = euler(0, -1.45, 0.4 * step);
      p.rightCurl = 0.35;
      p.left = p.left + Vector3(0.05 * step, 0.05 * step.abs(), 0) * on;
      p.jaw = max(p.jaw, 0.38 * on * (0.6 + 0.4 * step.abs()));
      p.lids = mix(p.lids, 0.45, on);
      p.brow = 0.8 * on;
      p.ears = step * on;
      p.trunk += 0.8 * step * on;
    });
  }

  void cry() {
    _do(3.6, (p, t) {
      final on = bump(t, 0, 0.3, 3.1, 3.6);
      _faceUp(p, on);
      final sob = sin(t * 9).abs();
      p.nod += (0.16 - 0.14 * sob) * on;
      p.lean += (0.16 - 0.05 * sob) * on;
      p.lift += 0.02 * sob * on;
      p.jaw = max(p.jaw, on * (0.45 + 0.35 * sob));
      p.lids = mix(p.lids, 0.85, on);
      p.worry = on;
      p.brow = 0.7 * on;
      p.ears = -on;
      final wipe = 0.5 + 0.5 * sin(t * 4.5);
      p.right = mix3(
        p.right,
        Vector3(-0.15 + 0.07 * wipe, 1.24 - 0.03 * wipe, 0.33),
        on,
      );
      p.rightHand = euler(0.2, -1.3, 0.5);
      p.rightCurl = 0.8;
      p.trunk -= 0.6 * on;
    });
  }

  /// Hammers the table until it feels better.
  void rage() {
    _do(2.8, (p, t) {
      final on = bump(t, 0, 0.18, 2.3, 2.8);
      _faceUp(p, on);
      final fist = max(0.0, sin(t * 15));
      p.worry = mix(p.worry, -1, on);
      p.brow = mix(p.brow, -0.8, on);
      p.lean += (0.26 - 0.06 * fist) * on;
      p.right = mix3(p.right, Vector3(-0.26, 0.80 + 0.26 * fist, 0.42), on);
      p.rightHand = _fist;
      p.rightCurl = 1;
      p.jaw = max(p.jaw, on * (0.55 + 0.4 * sin(t * 24).abs()));
      p.look += 0.14 * sin(t * 31) * on;
      p.head += 0.12 * on;
      p.lift += 0.03 * (1 - fist) * on;
      p.ears = mix(p.ears, -1, on);
      p.eyes += 0.15 * on;
      p.trunk += 1.6 * on;
    });
  }

  void yawn() {
    _do(3.2, (p, t) {
      final on = bump(t, 0.1, 1.0, 1.8, 2.7);
      _faceUp(p, on);
      p.jaw = max(p.jaw, 1.05 * on);
      p.lids = mix(p.lids, 1, on);
      p.nod -= 0.36 * on;
      p.lean -= 0.18 * on;
      p.brow = 0.8 * on;
      p.ears = -0.7 * on;
      p.right = mix3(p.right, Vector3(-0.40, 1.64, 0.02), on);
      p.right.x += 0.02 * sin(t * 20) * on;
      p.rightHand = euler(0, -1.4, 0);
      p.rightCurl = 0.9;
      p.trunk += 1.1 * on;
    });
  }

  /// The kiss leaves the hand at [kissed].
  static const kissed = 0.85;
  void kiss() {
    _do(2.2, (p, t) {
      final up = bump(t, 0, 0.25, 0.6, 0.8);
      final away = bump(t, 0.7, 0.95, 1.6, 2.1);
      _faceUp(p, bump(t, 0, 0.2, 1.6, 2.1));
      p.right = mix3(p.right, Vector3(-0.05, 1.20, 0.42), up);
      p.right = mix3(p.right, Vector3(-0.20, 1.18, 0.66), away);
      p.rightHand = euler(0, mix(-1.4, 0.2, away), 0);
      p.rightCurl = 0.1;
      p.lids = mix(p.lids, 0.85, bump(t, 0, 0.2, 1.7, 2.1));
      p.tilt += 0.20 * (up + away);
      p.nod += 0.10 * up;
      p.lean += 0.10 * away;
      p.brow = 0.6;
      p.ears = up + away;
      p.jaw = max(p.jaw, 0.18 * away);
    });
  }

  // ------------------------------------------------- what things do to them

  /// A wet fish across the chops, there and back.
  void slapped() {
    _do(2.2, (p, t) {
      final there = bump(t, 0, 0.05, 0.16, 0.34);
      final back = bump(t, 0.34, 0.40, 0.50, 0.80);
      _faceUp(p, bump(t, 0, 0.05, 1.7, 2.2));
      p.look += 1.35 * there - 1.35 * back;
      p.tilt += 0.35 * there - 0.35 * back;
      p.sway += 0.12 * there - 0.12 * back;
      p.neck += 0.10 * (there + back);
      p.jaw = max(p.jaw, 0.6 * bump(t, 0, 0.05, 0.9, 1.4));
      p.lids = bump(t, 0, 0.04, 0.6, 0.8);
      p.eyes += 0.3 * bump(t, 0.7, 0.85, 1.6, 2.1);
      p.worry = 0.8;
      p.ears = 0.8 * (back - there);
      p.trunk += 1.4 * (there - back);
    });
  }

  /// Something sharp on the nose. Sits very still after the first shock.
  void prickled() {
    _do(4.6, (p, t) {
      final shock = bump(t, 0, 0.06, 0.6, 0.9);
      final still = bump(t, 0.7, 1.0, 4.0, 4.6);
      _faceUp(p, bump(t, 0, 0.1, 4.0, 4.6));
      p.lift += 0.24 * bump(t, 0, 0.10, 0.18, 0.5);
      p.eyes += 0.55 * shock + 0.30 * still;
      p.jaw = max(p.jaw, 1.0 * shock * (0.7 + 0.3 * sin(t * 34)));
      p.brow = 1;
      p.worry = 1;
      p.lids = 0;
      p.nod = mix(p.nod, 0.10, still);
      p.look = mix(p.look, 0.03 * sin(t * 27), still);
      p.right = mix3(
        p.right,
        Vector3(-0.40, 1.34 + 0.08 * sin(t * 24), 0.24),
        max(shock, still * 0.8),
      );
      p.rightHand = euler(0, -1.4, 0.4 * sin(t * 24) * shock);
      p.rightCurl = 0;
      p.ears = -1;
    });
  }

  /// Bees.
  void swat(double seconds) {
    _do(seconds, (p, t) {
      final on = bump(t, 0, 0.2, seconds - 0.4, seconds);
      _faceUp(p, on);
      p.right = mix3(
        p.right,
        Vector3(-0.12 + 0.34 * sin(t * 10.5), 1.46 + 0.16 * sin(t * 7), 0.30),
        on,
      );
      p.rightHand = euler(0, -0.6, 0.8 * sin(t * 10.5));
      p.rightCurl = 0.05;
      p.look += 0.75 * sin(t * 5.3) * on;
      p.nod += 0.22 * sin(t * 6.7) * on;
      p.lean += 0.14 * sin(t * 4.1) * on;
      p.sway += 0.10 * sin(t * 3.3) * on;
      p.neck += 0.09 * sin(t * 8).abs() * on;
      p.jaw = max(p.jaw, on * (0.35 + 0.35 * sin(t * 13).abs()));
      p.eyes += 0.2 * on;
      p.worry = on;
      p.brow = on;
      p.ears = sin(t * 21) * on;
      p.trunk += 1.5 * sin(t * 9) * on;
    });
  }

  /// Private weather: hunches under it, gets struck at [zap], dries off.
  void rainedOn(double seconds, {double zap = 2.6}) {
    _do(seconds + 1, (p, t) {
      final wet = bump(t, 0.2, 0.7, seconds - 0.2, seconds);
      final shock = bump(t, zap, zap + 0.03, zap + 0.5, zap + 0.75);
      _faceUp(p, wet, 0.10 * (1 - shock));
      p.lean += 0.12 * wet;
      p.lids = mix(p.lids, 0.55, wet);
      p.worry = wet;
      p.ears = -wet;
      p.neck -= 0.03 * wet;
      p.trunk -= 0.4 * wet;
      final jitter = sin(t * 90) * shock;
      p.lids = mix(p.lids, 0, shock);
      p.eyes += 0.7 * shock;
      p.jaw = max(p.jaw, shock);
      p.lift += 0.16 * shock;
      p.look += 0.12 * jitter;
      p.sway += 0.03 * jitter;
      p.ears = mix(p.ears, 1.3, shock);
      p.right = mix3(
        p.right,
        Vector3(-0.56, 1.30 + 0.04 * jitter, 0.16),
        shock,
      );
      p.rightHand = euler(0, -1.4, 0);
      p.rightCurl = 0;
      final dry = bump(t, seconds, seconds + 0.1, seconds + 0.7, seconds + 1);
      p.look += 0.75 * sin(t * 28) * dry;
      p.tilt += 0.3 * sin(t * 28 + 1) * dry;
      p.ears += sin(t * 28) * dry;
    });
  }

  /// What's that whistling noise?
  void dread() {
    _do(1.3, (p, t) {
      final on = ramp(t, 0, 0.2);
      p.nod = mix(p.nod, -0.62, on);
      p.look = mix(p.look, 0, on);
      p.eyes += 0.5 * ramp(t, 0.2, 0.8);
      p.lids = 0;
      p.brow = on;
      p.worry = on;
      p.jaw = max(p.jaw, 0.6 * ramp(t, 0.3, 0.8));
      p.ears = -on;
      p.neck -= 0.04 * on;
    });
  }

  /// Something very heavy, from very high up.
  void squashed() {
    _do(3.4, (p, t) {
      final flat = ramp(t, 0, 0.05) * (1 - ramp(t, 1.75, 1.82));
      _faceUp(p, ramp(t, 0, 0.05) * (1 - ramp(t, 1.9, 2.1)), -0.30);
      p.squash = flat - 0.30 * bump(t, 1.80, 1.86, 1.90, 2.1);
      p.lids = 0;
      p.eyes += 0.35 * flat;
      p.jaw = max(p.jaw, 0.25 * flat);
      p.worry = 1;
      p.brow = 0.6;
      p.look = mix(p.look, 0.4 * sin(t * 3), flat);
      p.right = mix3(p.right, Vector3(-0.42, 0.98, 0.42), flat);
      p.rightCurl = 0;
      _dizzy(p, t, bump(t, 1.95, 2.2, 2.9, 3.4));
    });
  }

  /// Something nice landed on their head.
  void preen() {
    _do(2.8, (p, t) {
      final on = bump(t, 0.1, 0.4, 2.3, 2.8);
      _faceUp(p, on);
      p.lean -= 0.14 * on;
      p.nod -= 0.10 * on;
      p.look += 0.30 * sin(t * 2.4) * on;
      p.tilt += 0.10 * sin(t * 2.4) * on;
      p.lids = mix(p.lids, 0.5, on);
      p.brow = 0.8 * on;
      p.worry -= 0.3 * on;
      p.ears = on;
      p.neck += 0.05 * on;
      p.right = mix3(p.right, Vector3(-0.17, 1.55, 0.14), on);
      p.right.y += 0.015 * sin(t * 9) * on;
      p.rightHand = euler(0, -1.2, 0.5);
      p.rightCurl = 0.55;
      p.jaw = max(p.jaw, 0.2 * on);
    });
  }

  /// Looks up at whatever just settled on their head.
  void wonder() {
    _do(2.6, (p, t) {
      final tap = bump(t, 0, 0.05, 0.12, 0.3);
      final up = bump(t, 0.3, 0.6, 2.0, 2.6);
      _faceUp(p, bump(t, 0, 0.1, 2.0, 2.6));
      p.nod += 0.35 * tap - 0.34 * up;
      p.neck -= 0.03 * tap;
      p.lids = bump(t, 0, 0.04, 0.2, 0.35);
      p.eyes += 0.18 * up;
      p.brow = up;
      p.tilt += 0.16 * sin(t * 3) * up;
      p.jaw = max(p.jaw, 0.28 * up);
      p.ears = up;
    });
  }

  /// Someone has it in for them, and they know.
  void gulp({double delay = 0}) {
    _do(1.9, (p, t) {
      final on = bump(t, 0, 0.15, 1.5, 1.9);
      final down = bump(t, 0.7, 0.85, 0.95, 1.2);
      _faceUp(p, on);
      p.eyes += 0.25 * on;
      p.lids = 0;
      p.brow = on;
      p.worry = on;
      p.neck += 0.05 * on - 0.09 * down;
      p.nod += 0.14 * down;
      p.lean -= 0.08 * on;
      p.right = mix3(p.right, Vector3(-0.07, 1.10, 0.30), on);
      p.rightHand = euler(0.4, -1.2, 0.5);
      p.rightCurl = 0.7;
      p.ears = -on;
    }, delay: delay);
  }

  /// One whole turn of the head, [way] 1 or -1.
  void headTurn(double way) {
    _do(1.3, (p, t) {
      p.spin = way * 2 * pi * ramp(t, 0.05, 1.0);
      final on = bump(t, 0, 0.1, 0.9, 1.3);
      p.neck += 0.08 * on;
      p.eyes += 0.25 * on;
      p.lids = 0;
      p.brow = on;
    });
  }

  /// Holds on while everything blows past.
  void windblown(double seconds) {
    _do(seconds, (p, t) {
      final on = bump(t, 0.1, 0.5, seconds - 0.5, seconds);
      _faceUp(p, on, 0.05);
      p.lean += (-0.20 + 0.06 * sin(t * 9)) * on;
      p.sway += 0.05 * sin(t * 23) * on;
      p.tilt += 0.16 * sin(t * 13) * on;
      p.lids = mix(p.lids, 0.7, on);
      p.jaw = max(p.jaw, on * (0.4 + 0.25 * sin(t * 31)));
      p.ears = on * sin(t * 27) * 1.2;
      p.worry = on;
      p.neck += 0.10 * on;
      p.right = mix3(p.right, Vector3(-0.26, 0.80, 0.36), on);
      p.rightCurl = 0.7;
      p.trunk += (1.4 + 0.5 * sin(t * 19)) * on;
      p.tail.x += 0.5 * sin(t * 17) * on;
    });
  }

  /// Hands over a crystal ball that floats at [orbAt].
  static final orbAt = Vector3(-0.10, 1.02, 0.52);
  void conjure() {
    _do(2.8, (p, t) {
      final on = bump(t, 0, 0.3, 2.3, 2.8);
      p.right = mix3(
        p.right,
        orbAt +
            Vector3(-0.17 + 0.05 * cos(t * 6), 0.10 + 0.05 * sin(t * 6), -0.04),
        on,
      );
      p.rightHand = euler(0.6, -0.9, 0);
      p.rightCurl = 0.2 + 0.2 * sin(t * 9);
      p.nod = mix(p.nod, 0.34, on);
      p.look = mix(p.look, -0.10, on);
      p.lean += 0.14 * on;
      p.eyes += 0.22 * on;
      p.lids = 0;
      p.brow = 0.8 * on;
      p.jaw = max(p.jaw, 0.22 * on);
    });
  }

  /// Leans over to watch a box do something odd, for as long as it takes.
  void marvel(double seconds) {
    _do(seconds, (p, t) {
      final on = bump(t, 0, 0.4, seconds - 0.4, seconds);
      p.lean += 0.10 * on;
      p.nod = mix(p.nod, 0.30, on);
      p.look = mix(p.look, 0.05 * sin(t * 2), on);
      p.eyes += 0.22 * on;
      p.lids = 0.05;
      p.brow = on;
      p.jaw = max(p.jaw, 0.30 * on);
      p.ears = on;
      p.neck += 0.04 * on;
      p.right = mix3(p.right, Vector3(-0.30, 0.80, 0.34), on);
    });
  }

  // ----------------------------------------------------- when nothing happens

  double _nextFidget = 4;

  /// Something to do while someone else is thinking.
  void fidget() {
    final all = [
      yawn,
      _scratch,
      _whistle,
      _peekOver,
      _sneeze,
      _float,
      () => headTurn(_rng.nextBool() ? 1 : -1),
      if (holdingCards) _fan,
      if (holdingCards) _fan,
    ];
    all[_rng.nextInt(all.length)]();
  }

  void _scratch() {
    _do(2.0, (p, t) {
      final on = bump(t, 0, 0.3, 1.6, 2.0);
      p.right = mix3(
        p.right,
        Vector3(-0.21 + 0.02 * sin(t * 26), 1.46 + 0.03 * sin(t * 26), 0.04),
        on,
      );
      p.rightHand = euler(-0.4, -0.9, 0.8);
      p.rightCurl = 0.6;
      p.tilt -= 0.26 * on;
      p.lids = mix(p.lids, 0.7, on);
      p.ears = 0.6 * sin(t * 26) * on;
      p.jaw = max(p.jaw, 0.15 * on);
    });
  }

  void _whistle() {
    _do(3.0, (p, t) {
      final on = bump(t, 0, 0.3, 2.6, 3.0);
      p.look = mix(p.look, 0.8 * sin(t * 1.4), on);
      p.nod = mix(p.nod, -0.32, on);
      p.jaw = max(p.jaw, on * (0.10 + 0.07 * sin(t * 11)));
      p.lids = mix(p.lids, 0.4, on);
      p.sway += 0.06 * sin(t * 5.5) * on;
      p.brow = 0.7 * on;
    });
  }

  /// A rubber neck and somebody else's cards.
  void _peekOver() {
    final side = _rng.nextBool() ? 1.0 : -1.0;
    _do(2.8, (p, t) {
      final spy = bump(t, 0.1, 0.8, 1.6, 1.9);
      final innocent = bump(t, 1.8, 2.0, 2.5, 2.8);
      p.neck += 0.34 * spy;
      p.sway -= 0.20 * side * spy;
      p.look = mix(p.look, 1.15 * side, spy);
      p.nod = mix(p.nod, 0.42, spy);
      p.eyes += 0.25 * spy;
      p.brow = 0.8 * spy;
      p.look = mix(p.look, -0.6 * side, innocent);
      p.nod = mix(p.nod, -0.35, innocent);
      p.jaw = max(p.jaw, 0.14 * innocent);
    });
  }

  void _sneeze() {
    _do(2.3, (p, t) {
      final fill = ramp(t, 0.1, 1.1) * (1 - ramp(t, 1.15, 1.22));
      final out = bump(t, 1.15, 1.22, 1.30, 1.7);
      p.nod += -0.40 * fill + 0.60 * out;
      p.lean += -0.20 * fill + 0.34 * out;
      p.jaw = max(p.jaw, 0.6 * fill + out);
      p.lids = max(p.lids, mix(0.6, 1, out) * max(fill, out));
      p.brow = fill;
      p.worry = fill;
      p.lift += 0.10 * out;
      p.head += 0.10 * fill + 0.14 * out;
      p.ears = -out;
      p.trunk += 1.0 * fill + 2.2 * out;
    });
  }

  /// Drifts off the chair, and then notices.
  void _float() {
    _do(4.8, (p, t) {
      final up = ramp(t, 0.2, 2.4) * (1 - ramp(t, 3.35, 3.55));
      final oh = bump(t, 2.9, 3.0, 3.9, 4.6);
      final calm = up * (1 - oh);
      p.lift += (0.34 + 0.025 * sin(t * 3)) * up;
      p.sway += 0.05 * sin(t * 1.9) * up;
      p.lids = mix(p.lids, 1, calm);
      p.nod = mix(p.nod, -0.08, calm);
      p.look = mix(p.look, 0, calm);
      p.right = mix3(p.right, Vector3(-0.34, 1.02, 0.30), calm);
      p.rightHand = euler(0, 0, 2.6 * calm);
      p.rightCurl = 0.4;
      p.nod += 0.5 * bump(t, 2.95, 3.1, 3.3, 3.5);
      p.eyes += 0.5 * oh;
      p.jaw = max(p.jaw, 0.8 * oh);
      p.brow = max(p.brow, oh);
      p.lids = mix(p.lids, 0, oh);
      p.squash = 0.22 * bump(t, 3.5, 3.56, 3.6, 3.8);
    });
  }

  void _fan() {
    _do(2.6, (p, t) {
      final on = bump(t, 0, 0.3, 2.2, 2.6);
      p.left = mix3(p.left, Vector3(0.20 + 0.05 * sin(t * 15), 1.08, 0.33), on);
      p.leftHand = euler(-0.5 + 0.35 * sin(t * 15) * on, -1.25, 0.3);
      p.lids = mix(p.lids, 0.6, on);
      p.look = mix(p.look, 0.35, on);
      p.nod -= 0.10 * on;
      p.jaw = max(p.jaw, 0.12 * on);
      p.ears = 0.4 * sin(t * 15) * on;
    });
  }

  /// A wink and a tap of the nose: something secret was armed.
  void scheme() {
    _do(1.8, (p, t) {
      final on = bump(t, 0, 0.25, 1.3, 1.8);
      p.right = mix3(p.right, Vector3(-0.05, 1.17, 0.42), on);
      p.right.y += 0.015 * sin(t * 16) * on;
      p.rightHand = euler(0.3, -1.4, 0.6);
      p.rightCurl = 0.8;
      p.lids = mix(p.lids, 0.5, on);
      p.look += 0.35 * sin(t * 4) * on;
      p.brow = 0.6 * on;
      p.worry -= 0.5 * on;
    });
  }

  void wave() {
    _do(1.9, (p, t) {
      final on = bump(t, 0, 0.25, 1.4, 1.9);
      p.right = mix3(
        p.right,
        Vector3(-0.36 + 0.07 * sin(t * 13), 1.36, 0.22),
        on,
      );
      p.rightHand = euler(0, -1.45, 0.3 * sin(t * 13));
      p.rightCurl = 0.05;
      p.jaw = max(p.jaw, 0.35 * on);
      p.tilt += 0.13 * on;
      p.brow = 0.7 * on;
      p.ears = on;
    });
  }

  // ------------------------------------------------------------------ living

  Pose _mood() {
    final p = Pose();
    final t = _time + _phase;
    final breath = sin(t * 1.7);
    p.lean = 0.02 + 0.018 * breath;
    p.sway = 0.025 * sin(t * 0.61);
    p.tilt = 0.05 * sin(t * 0.43);
    p.nod = 0.05 + 0.015 * sin(t * 1.7 + 0.8);
    p.jaw = 0.01;
    p.left.y += 0.008 * breath;
    p.ears = 0.25 * max(0, sin(t * 0.9) - 0.85) * 6;
    p.trunk = 0.18 * sin(t * 0.8);
    p.tail = Vector3(0.22 * sin(t * 1.3), 0.3 * sin(t * 1.1 + 1), 0);

    // Fingers drum when nothing else is going on.
    final drum = max(0.0, sin(t * 0.37 + 2) - 0.8) * 5;
    p.rightCurl = 0.12 + 0.35 * drum * (0.5 + 0.5 * sin(t * 17));

    if (!holdingCards) {
      p.left = Vector3(0.27, 0.80, 0.37);
      p.leftHand = Quaternion.identity();
      p.leftCurl = 0.15;
    }

    var g = gaze ?? Vector3(0, 0.95, 1.2);
    if (thinking) {
      // Down at the cards, up at the sky, back to the cards.
      final up = ramp(sin(t * 0.9), 0.35, 0.7);
      g = mix3(Vector3(0.12, 0.95, 0.55), Vector3(-0.5, 2.1, 1.0), up);
      p.right = Vector3(-0.07, 1.075, 0.33);
      p.right.y += 0.008 * sin(t * 6);
      p.rightHand = euler(0.35, -0.95, 0.35);
      p.rightCurl = 0.7;
      p.lean += 0.08;
      p.tilt += 0.12 * up;
      p.brow = 0.55 * up;
      p.worry = 0.25 * up - 0.2;
    } else if (!asleep) {
      g = g + _glance;
    }
    final to = g - Vector3(0, 1.32, 0.05);
    p.look += yawOf(to).clamp(-1.25, 1.25);
    p.nod += (-atan2(
      to.y,
      max(0.25, sqrt(to.x * to.x + to.z * to.z)),
    )).clamp(-0.6, 0.55);
    if (gloating) {
      p.lids = 0.4;
      p.worry = -0.4;
      p.brow = 0.4;
    }
    if (sulking) {
      p.lids = 0.42;
      p.worry = 0.9;
      p.ears = -0.8;
      p.nod += 0.16;
    }
    if (asleep) {
      final snore = sin(t * 1.1);
      p.lids = 1;
      p.nod = 0.42 + 0.06 * snore;
      p.look = 0.25;
      p.tilt = 0.22;
      p.lean = 0.14 + 0.03 * snore;
      p.jaw = 0.18 + 0.14 * snore;
      p.ears = -0.6;
    }
    if (zipped) {
      // Mmmf. Mmmmf!
      _faceUp(p, 0.75, 0.02);
      final fuss = max(0.0, sin(t * 0.8) - 0.55) * 2.2;
      p.jaw = 0.05 * fuss * sin(t * 30).abs();
      p.worry = 0.7;
      p.brow = 0.5 + 0.4 * fuss;
      p.look += 0.22 * sin(t * 15) * fuss;
      p.lift += 0.02 * sin(t * 19).abs() * fuss;
      p.eyes += 0.12 + 0.15 * fuss;
    }
    if (frozen) {
      p.sway += 0.014 * sin(t * 47);
      p.look += 0.035 * sin(t * 53);
      p.jaw = 0.10 + 0.09 * sin(t * 41);
      p.lids = 0.3;
      p.worry = 1;
      p.brow = 0.4;
      p.ears = -1;
      p.right = Vector3(0.06, 1.00, 0.27);
      p.rightHand = euler(0.9, -0.2, 0);
      p.lean += 0.10;
    }
    return p;
  }

  void _wander(double dt) {
    _nextBlink -= dt;
    if (_nextBlink <= 0) {
      _blink = 0;
      _nextBlink = 1.6 + _rng.nextDouble() * 3.6;
    }
    _blink = min(1, _blink + dt / 0.17);
    _nextGlance -= dt;
    if (_nextGlance <= 0) {
      _nextGlance = 0.8 + _rng.nextDouble() * 2.6;
      _glance = _rng.nextDouble() < 0.45
          ? Vector3.zero()
          : Vector3(
              _rng.nextDouble() * 1.6 - 0.8,
              _rng.nextDouble() * 0.5 - 0.3,
              0,
            );
    }
  }

  void tick(double elapsed) {
    var dt = elapsed;
    if (slowFor > 0) {
      slowFor -= elapsed;
      dt *= 0.28;
    }
    _time += dt;
    _wander(dt);
    if (busy || tense || thinking || asleep || frozen || zipped) {
      if (_nextFidget < 2) _nextFidget = 2 + _rng.nextDouble() * 3;
    } else if ((_nextFidget -= dt) <= 0) {
      _nextFidget = 5 + _rng.nextDouble() * 9;
      fidget();
    }
    final p = _mood();
    if (_acts.isNotEmpty) {
      final act = _acts.first;
      if (act.delay > 0) {
        act.delay -= dt;
      } else {
        act.time += dt;
        if (act.time >= act.seconds) {
          _acts.removeAt(0);
        } else {
          act.perform(p, act.time);
          // Zipped is zipped, whatever else is going on.
          if (zipped) p.jaw = min(p.jaw, 0.08);
        }
      }
    }
    final blink = sin(_blink * pi);
    void go(Spring s, double to) {
      s.target = to;
      s.tick(dt);
    }

    go(_lean, p.lean);
    go(_twist, p.twist);
    go(_sway, p.sway);
    go(_nod, p.nod);
    go(_look, p.look);
    go(_tilt, p.tilt);
    go(_jaw, p.jaw);
    go(_brow, p.brow);
    go(_worry, p.worry);
    go(_lids, p.lids);
    go(_ears, p.ears);
    go(_neck, p.neck);
    go(_head, p.head);
    go(_eyes, p.eyes);
    go(_lift, p.lift);
    go(_trunk, p.trunk);
    go(_curlL, p.leftCurl);
    go(_curlR, p.rightCurl);
    go(_squash, p.squash);
    _left.target = p.left;
    _left.tick(dt);
    _right.target = p.right;
    _right.tick(dt);
    final ease = 1 - exp(-dt * 16);
    _turnL = _slerp(_turnL, p.leftHand, ease);
    _turnR = _slerp(_turnR, p.rightHand, ease);
    _apply(p, blink);
  }

  static Quaternion _slerp(Quaternion a, Quaternion b, double t) {
    final flip = a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w < 0 ? -1.0 : 1.0;
    return Quaternion(
      mix(a.x, b.x * flip, t),
      mix(a.y, b.y * flip, t),
      mix(a.z, b.z * flip, t),
      mix(a.w, b.w * flip, t),
    )..normalize();
  }

  // ---------------------------------------------------------------- skeleton

  void _turn(String joint, Quaternion q) => _node[joint]?.rotation = q;

  void _apply(Pose p, double blink) {
    final rest = _rest;
    // Flattened from the chair up, or a pancake would be under the table.
    final flat = _squash.value.clamp(-0.5, 1.25);
    final tall = 1 - 0.52 * flat, wide = 1 + 0.42 * flat;
    model
      ..scale = Vector3(wide, tall, wide)
      ..position = Vector3(0, 0.62 * (1 - tall), 0);
    final hipsAt = rest['hips']! + Vector3(0, _lift.value, 0);
    _node['hips']!.position = hipsAt;

    final spine = euler(
      _twist.value * 0.4,
      _lean.value * 0.5,
      _sway.value * 0.5,
    );
    final chest = euler(
      _twist.value * 0.6,
      _lean.value * 0.5,
      _sway.value * 0.5,
    );
    _turn('spine', spine);
    _turn('chest', chest);

    // The neck shares the turn and keeps the head from tipping with the body.
    final yaw = _look.value - _twist.value;
    final pitch = _nod.value - _lean.value * 0.8;
    _turn('neck', euler(yaw * 0.3, pitch * 0.35, _tilt.value * 0.3));
    _turn('head', euler(yaw * 0.7 + p.spin, pitch * 0.65, _tilt.value * 0.7));
    final stretch = _neck.value;
    _node['neck']!.position = rest['neck']! + Vector3(0, stretch * 0.35, 0);
    _node['head']!.position = rest['head']! + Vector3(0, stretch * 0.65, 0);
    _node['head']!.scale = Vector3.all(max(0.5, _head.value));

    _turn('jaw', euler(0, _jaw.value.clamp(-0.05, 1.2) * 0.52, 0));
    final shut = max(_lids.value, blink).clamp(0.0, 1.0);
    for (final (side, s) in const [('L', 1.0), ('R', -1.0)]) {
      _turn('lid$side', euler(0, shut * 1.28 - 0.12, s * _worry.value * -0.16));
      final eye = _node['eye$side'];
      if (eye != null) {
        final pop = max(0.7, _eyes.value);
        eye.scale = Vector3.all(pop);
        eye.position = rest['eye$side']! + Vector3(0, 0, (pop - 1) * 0.045);
        _node['lid$side']!.scale = Vector3.all(pop);
        _node['lid$side']!.position = eye.position;
        // Eyes arrive before the head does.
        eye.rotation = euler(
          ((_look.target - _look.value) * 0.8 + 0.12 * sin(_time * 0.7)).clamp(
            -0.55,
            0.55,
          ),
          ((_nod.target - _nod.value) * 0.8).clamp(-0.4, 0.4),
          0,
        );
      }
      final brow = _node['brow$side'];
      if (brow != null) {
        brow.position =
            rest['brow$side']! + Vector3(0, _brow.value * 0.016, 0.002);
        brow.rotation = euler(0, 0, -s * _worry.value * 0.42);
      }
      final flap = _ears.value.clamp(-1.4, 1.4);
      _turn(
        'ear$side',
        kind == 'elephant'
            ? euler(s * (0.32 * flap + 0.10 * sin(_time * 1.9 + s)), 0, 0)
            : euler(0, -0.12 * flap, s * (flap < 0 ? -0.62 : -0.10) * -flap),
      );
      _turn(
        'fingers$side',
        euler(0, (s > 0 ? _curlL : _curlR).value * 1.35, 0),
      );
    }
    _turn('tail1', euler(p.tail.x, p.tail.y * 0.4, p.tail.x * 0.5));
    _turn('tail2', euler(p.tail.x * 1.2, p.tail.y * 0.5, p.tail.x * 0.9));
    final sway = 0.10 * sin(_time * 1.4 + _phase);
    for (var i = 1; i <= 3; i++) {
      _turn('trunk$i', euler(sway * i * 0.5, -_trunk.value * 0.28 * i, 0));
    }

    final chestTurn = spine * chest;
    final spineAt = hipsAt + rest['spine']!;
    final chestAt = spineAt + turn(spine, rest['chest']!);
    _reach('L', chestAt, chestTurn, _left.value, _turnL);
    _reach('R', chestAt, chestTurn, _right.value, _turnR);
  }

  /// Bends one arm so its wrist reaches [wrist]. Too far? It stretches.
  void _reach(
    String side,
    Vector3 chestAt,
    Quaternion chestTurn,
    Vector3 wrist,
    Quaternion palm,
  ) {
    final upper = _rest['fore$side']!, lower = _rest['hand$side']!;
    final shoulder = chestAt + turn(chestTurn, _rest['arm$side']!);
    final to = wrist - shoulder;
    final distance = max(0.05, to.length);
    var a = upper.length, b = lower.length;
    final stretch = max(1.0, distance / ((a + b) * 0.985));
    a *= stretch;
    b *= stretch;
    final d = distance.clamp((a - b).abs() + 0.01, (a + b) * 0.999);
    final dir = to / distance;
    final out = side == 'L' ? 1.0 : -1.0;
    var pole = Vector3(out * 0.75, -0.7, -0.25);
    pole = (pole - dir * pole.dot(dir))..normalize();
    final along = (a * a - b * b + d * d) / (2 * d);
    final off = sqrt(max(0, a * a - along * along));
    final elbow = shoulder + dir * along + pole * off;

    final armTurn =
        between(turn(chestTurn, upper), elbow - shoulder) * chestTurn;
    final foreTurn = between(turn(armTurn, lower), wrist - elbow) * armTurn;
    _turn('arm$side', chestTurn.conjugated() * armTurn);
    _turn('fore$side', armTurn.conjugated() * foreTurn);
    _node['fore$side']!.position = upper * stretch;
    _node['hand$side']!.position = lower * stretch;
    _turn('hand$side', foreTurn.conjugated() * palm);
  }
}
