import 'dart:math';

import 'package:flutter_scene/scene.dart';

import 'math.dart';

class _Bit {
  _Bit(this.node, this.at, this.speed, this.size, this.life, this.pull);
  final Node node;
  Vector3 at;
  Vector3 speed;
  final double size, life, pull;
  double age = 0;
}

class _Trick {
  _Trick(this.nodes, this.seconds, this.act, this.end);
  final List<Node> nodes;
  final double seconds;
  final void Function(double t) act;
  final void Function()? end;
  double t = 0;
}

/// Props in motion: showers of small ones, and big ones following a script.
class Bits {
  Bits(this._scene, this._props);

  final Scene _scene;
  final Map<String, Node> _props;
  final _rng = Random();
  final List<_Bit> _bits = [];
  final List<_Trick> _tricks = [];
  static const _most = 90;

  /// A copy of a prop, not in the scene yet. [shadow] off suits small things.
  Node make(String prop, {double size = 1, bool shadow = true}) {
    final n = _props[prop]!.clone()..scale = Vector3.all(size);
    if (!shadow) {
      for (final m in n.meshNodes) {
        m.shadowCastingMode = ShadowCastingMode.off;
      }
    }
    return n;
  }

  /// Throws [count] small copies of [prop] into the air from [at].
  void burst(
    String prop,
    Vector3 at, {
    int count = 8,
    double out = 1.2,
    double up = 2.2,
    double pull = 5,
    double life = 0.9,
    double size = 1,
    Vector3? along,
  }) {
    for (var i = 0; i < count && _bits.length < _most; i++) {
      final a = _rng.nextDouble() * 2 * pi, r = sqrt(_rng.nextDouble()) * out;
      final node = make(prop, size: 0.01, shadow: false)
        ..position = at
        ..rotation = euler(a, _rng.nextDouble() * 3, 0);
      _scene.add(node);
      _bits.add(
        _Bit(
          node,
          at,
          Vector3(
                cos(a) * r,
                up * (0.6 + 0.6 * _rng.nextDouble()),
                sin(a) * r,
              ) +
              (along ?? Vector3.zero()),
          size * (0.7 + 0.6 * _rng.nextDouble()),
          life * (0.7 + 0.5 * _rng.nextDouble()),
          pull,
        ),
      );
    }
  }

  /// Runs [act] for a while and takes [nodes] away afterwards.
  void trick(
    double seconds,
    void Function(double t) act, {
    List<Node> nodes = const [],
    void Function()? end,
  }) {
    act(0);
    _tricks.add(_Trick(nodes, seconds, act, end));
  }

  void tick(double dt) {
    for (final b in _bits.toList()) {
      b.age += dt;
      if (b.age >= b.life) {
        b.node.detach();
        _bits.remove(b);
        continue;
      }
      b.speed.y -= b.pull * dt;
      b.at += b.speed * dt;
      b.node
        ..position = b.at
        ..rotation = euler(b.age * 7, b.age * 5, 0)
        ..scale = Vector3.all(
          max(0.01, b.size * bump(b.age / b.life, 0, 0.12, 0.65, 1)),
        );
    }
    for (final t in _tricks.toList()) {
      // One trick's end may clear the rest.
      if (!_tricks.contains(t)) continue;
      t.t += dt;
      if (t.t < t.seconds) {
        t.act(t.t);
        continue;
      }
      t.act(t.seconds);
      _tricks.remove(t);
      for (final n in t.nodes) {
        n.detach();
      }
      t.end?.call();
    }
  }

  void clear() {
    for (final b in _bits) {
      b.node.detach();
    }
    _bits.clear();
    for (final t in _tricks) {
      for (final n in t.nodes) {
        n.detach();
      }
    }
    _tricks.clear();
  }
}
