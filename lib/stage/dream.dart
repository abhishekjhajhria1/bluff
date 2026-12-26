import 'dart:math';

import 'package:flutter_scene/scene.dart';

import 'math.dart';

/// The world around the table. Nothing here affects the game, but the moon
/// does like to watch.
class Dream {
  Dream(this.scene);
  final Scene scene;

  late final FmatMaterial _sea;
  late final Node _moon, _eye, _lidTop, _lidBottom;
  final List<
    ({
      Node node,
      Node mid,
      Node tail,
      double a,
      double r,
      double y,
      double speed,
    })
  >
  _fish = [];
  final List<
    ({
      Node node,
      List<Node> legs,
      List<Node> shins,
      double x,
      double z,
      double speed,
      double phase,
    })
  >
  _striders = [];
  final List<({Node node, Vector3 at, double bob, double spin, double phase})>
  _floating = [];
  Node? _doorLeaf;

  double _time = 0;

  /// 0 asleep, 1 wide awake.
  final _awake = Spring(0, stiffness: 30, damping: 7);
  final _chaos = Spring(0, stiffness: 12, damping: 6);
  final _lookX = Spring(0, stiffness: 50, damping: 11);
  final _lookY = Spring(0, stiffness: 50, damping: 11);
  Vector3 _watching = Vector3(0, 1, 0);

  static final moonAt = Vector3(-3.4, 6.6, -24);
  static const _moonSize = 3.1;

  /// Opens the moon, and fixes its eye on someone.
  void watch(Vector3 at) {
    _awake.target = 1;
    _watching = at;
  }

  void sleep() => _awake.target = 0;
  set chaos(double value) => _chaos.target = value;

  Future<void> build() async {
    _sea = await loadFmatMaterial('assets/shaders/sea.fmat');
    _sea.parameters.setVec3('moon', moonAt);
    scene.add(
      Node(
          name: 'sea',
          mesh: Mesh(
            PlaneGeometry(width: 150, depth: 150, segmentsX: 90, segmentsZ: 90),
            _sea,
          ),
        )
        ..position = Vector3(0, -4.2, -20)
        ..shadowCastingMode = ShadowCastingMode.off
        ..frustumCulled = false,
    );

    final models = await Future.wait([
      for (final n in [
        'moon',
        'fish',
        'king',
        'queen',
        'door',
        'stairs',
        'island',
      ])
        loadScene('assets/models/$n.glb'),
    ]);
    final [moon, fish, king, queen, door, stairs, island] = models;
    for (final m in models) {
      for (final n in m.meshNodes) {
        n.shadowCastingMode = ShadowCastingMode.off;
      }
    }

    _moon = moon
      ..position = moonAt
      ..scale = Vector3.all(_moonSize);
    _eye = moon.getChildByName('eye')!;
    _lidTop = moon.getChildByName('lidTop')!;
    _lidBottom = moon.getChildByName('lidBottom')!;
    scene.add(moon);

    for (var i = 0; i < 5; i++) {
      final n = i == 0 ? fish : fish.clone();
      scene.add(n);
      _fish.add((
        node: n,
        mid: n.getChildByName('mid')!,
        tail: n.getChildByName('tail')!,
        a: i * 1.31,
        r: 3.6 + (i * 1.7) % 3.1,
        y: 1.5 + (i * 0.83) % 2.0,
        speed: 0.16 + 0.05 * (i % 3),
      ));
    }

    for (final (i, m) in [king, queen].indexed) {
      scene.add(m..scale = Vector3.all(i == 0 ? 2.1 : 1.8));
      _striders.add((
        node: m,
        legs: [for (var k = 0; k < 4; k++) m.getChildByName('leg$k')!],
        shins: [for (var k = 0; k < 4; k++) m.getChildByName('shin$k')!],
        x: i == 0 ? 7 : -11,
        z: i == 0 ? -20 : -27,
        speed: i == 0 ? -0.22 : 0.17,
        phase: i * 2.0,
      ));
    }

    void float(Node n, Vector3 at, double size, double yaw, double spin) {
      scene.add(
        n
          ..position = at
          ..scale = Vector3.all(size)
          ..rotation = euler(yaw, 0, 0),
      );
      _floating.add((
        node: n,
        at: at,
        bob: 0.12 * size,
        spin: spin,
        phase: at.x,
      ));
    }

    _doorLeaf = door.getChildByName('leaf');
    float(door, Vector3(3.7, 1.0, -7.5), 1.15, -0.5, 0);
    float(stairs, Vector3(-4.6, 0.2, -10.5), 1.1, 0.4, 0.04);
    float(island, Vector3(4.6, 5.2, -13), 1.5, 0.3, 0.03);
    // One garden didn't get the message about which way is up.
    final over = island.clone();
    float(over, Vector3(-1.4, 8.9, -13), 1.0, 0.3, -0.03);
    over.rotation = Quaternion.axisAngle(Vector3(0, 0, 1), pi);
    // The same world carries on behind the camera, for when it turns around.
    float(door.clone(), Vector3(-3.0, 1.0, 9), 1.2, 2.7, 0);
    float(island.clone(), Vector3(3.6, 3.4, 11), 1.4, 0.9, 0.03);
  }

  void tick(double dt) {
    _time += dt;
    _awake.tick(dt);
    _chaos.tick(dt);
    _sea.parameters
      ..setFloat('time', _time)
      ..setFloat('chaos', _chaos.value.clamp(0.0, 1.5));

    // The lids meet in the middle; awake, they roll back into the moon.
    final open = _awake.value.clamp(0.0, 1.15);
    final blink = open > 0.7 ? max(0.0, sin(_time * 0.9) - 0.985) * 66 : 0.0;
    final gap = open * (1 - blink.clamp(0.0, 1.0));
    _lidTop.rotation = euler(0, 0.012 - 0.62 * gap, 0);
    _lidBottom.rotation = euler(0, 0.50 * gap - 0.012, 0);
    final to = _watching - moonAt;
    _lookX.target = yawOf(to);
    _lookY.target = -atan2(to.y, sqrt(to.x * to.x + to.z * to.z));
    _lookX.tick(dt);
    _lookY.tick(dt);
    // The whole moon faces us; only the eye moves.
    _moon.rotation = euler(0.15, 0.24, 0.05 * sin(_time * 0.3));
    _eye.rotation = euler(
      (_lookX.value - 0.15) * 1.6 + 0.03 * sin(_time * 3),
      (_lookY.value - 0.24) * 1.4,
      0,
    );

    for (final f in _fish) {
      final a = f.a + _time * f.speed;
      final at = Vector3(
        cos(a) * f.r,
        f.y + 0.35 * sin(_time * 0.5 + f.a * 3),
        sin(a) * f.r - 7.5,
      );
      f.node.position = at;
      final wag = sin(_time * 5 * (0.8 + f.speed) + f.a);
      f.node.rotation = euler(-a + 0.12 * wag, 0.10 * sin(_time * 0.5), 0.1);
      f.mid.rotation = euler(
        -0.28 * sin(_time * 5 * (0.8 + f.speed) + f.a - 0.9),
        0,
        0,
      );
      f.tail.rotation = euler(
        -0.5 * sin(_time * 5 * (0.8 + f.speed) + f.a - 1.8),
        0,
        0,
      );
    }

    for (final s in _striders) {
      final walk = _time * 1.5 + s.phase;
      final x = (s.x + _time * s.speed + 24) % 48 - 24;
      s.node.position = Vector3(x, -4.6 + 0.10 * sin(walk * 2), s.z);
      s.node.rotation = euler(
        s.speed < 0 ? -pi / 2 : pi / 2,
        0,
        0.03 * sin(walk),
      );
      for (var k = 0; k < 4; k++) {
        final p = walk + (k == 0 || k == 2 ? 0 : pi);
        s.legs[k].rotation = euler(0, 0.22 * sin(p), 0);
        s.shins[k].rotation = euler(0, 0.30 * max(0, cos(p)), 0);
      }
    }

    for (final f in _floating) {
      f.node.position =
          f.at + Vector3(0, f.bob * sin(_time * 0.55 + f.phase), 0);
      if (f.spin != 0 && f.node.rotation.w.abs() > 0.02) {
        f.node.rotation = euler(0.4 + _time * f.spin, 0, 0);
      }
    }
    _doorLeaf?.rotation = euler(-0.75 - 0.35 * sin(_time * 0.4), 0, 0);
  }
}
