import 'dart:math';

import 'package:flutter_scene/scene.dart';

import '../ui/sounds.dart';
import 'bits.dart';
import 'math.dart';

/// A mystery box with shoes on, from dropping in to being sent home.
class BoxShow {
  BoxShow(this.node, this._bits, this._sound, this.at)
    : _lid = node.getChildByName('lid')!,
      _tongue = node.getChildByName('tongue')!,
      _eyes = [
        node.getChildByName('eyeL')!,
        node.getChildByName('eyeR')!, //
      ],
      _shoes = [
        node.getChildByName('shoeL')!,
        node.getChildByName('shoeR')!, //
      ],
      _body = node.getChildByName('body')! {
    _shoesAt = [for (final s in _shoes) s.position];
    _bodyAt = _body.position;
    tick(0);
  }

  final Node node;
  final Bits _bits;
  final void Function(Sfx) _sound;

  /// Where on the table it stands.
  final Vector3 at;

  final Node _lid, _tongue, _body;
  final List<Node> _eyes, _shoes;
  late final List<Vector3> _shoesAt;
  late final Vector3 _bodyAt;

  final _open = Spring(0, stiffness: 240, damping: 9);
  final _lick = Spring(0.2, stiffness: 90, damping: 9);
  final _squash = Spring(0, stiffness: 380, damping: 11);
  final _wobble = Spring(0, stiffness: 300, damping: 7);

  static const size = 1.12;
  static const _falling = 0.55;

  /// How long the lid takes to give way after the last tap.
  static const strain = 0.55;

  double _t = 0;
  double _burstAt = double.infinity;
  bool _landed = false, _burst = false;
  int pokes = 0;
  List<String> _prizes = const [];
  bool _rare = false;

  bool get ready => _t > _falling + 0.25 && _burstAt == double.infinity;

  /// Taps it. It doesn't mind, much.
  void poke() {
    pokes++;
    _sound(pokes.isOdd ? Sfx.rattle : Sfx.squeak);
    _wobble.speed += (pokes.isOdd ? 1 : -1) * (4.0 + 1.5 * pokes);
    _squash.speed += 5;
    _open.speed += 3.2 + pokes;
    _bits.burst(
      'star',
      at + Vector3(0, 0.36, 0.1),
      count: 3 + 2 * pokes,
      out: 0.8,
      up: 1.7,
      size: 0.7,
    );
  }

  /// Gives in. [prizes] are the props that rise out of it.
  void burst(List<String> prizes, {bool rare = false}) {
    _prizes = prizes;
    _rare = rare;
    _burstAt = _t + strain;
    _sound(Sfx.rattle);
  }

  void _pop() {
    _burst = true;
    _open
      ..target = 1
      ..speed = 22;
    _squash.speed = -14;
    _lick.target = 1;
    _sound(_rare ? Sfx.jackpot : Sfx.win);
    final mouth = at + Vector3(0, 0.34, 0.02);
    _bits
      ..burst('coin', mouth, count: 12, out: 0.9, up: 3.3, size: 0.8, life: 1.3)
      ..burst('star', mouth, count: _rare ? 22 : 12, out: 1.2, up: 3, life: 1.3)
      ..burst('puff', mouth, count: 6, out: 0.8, up: 1, pull: 0.5, size: 1.6);
    if (_rare) {
      _bits.burst('heart', mouth, count: 10, out: 1, up: 2.6, life: 1.6);
    }
    for (final (i, name) in _prizes.indexed) {
      final n = _bits.make(name, size: 0.01);
      node.parent?.add(n);
      final side = (i - (_prizes.length - 1) / 2) * 0.31;
      final big = switch (name) {
        'coin' => 2.0,
        'star' => 3.0,
        'orb' => 1.0,
        _ => 1.25,
      };
      _bits.trick(9, (t) {
        final up = ramp(t, 0.1 * i, 0.55 + 0.1 * i);
        final gone = 1 - ramp(t, 8.6, 9);
        n
          ..position =
              at +
              Vector3(
                side * up,
                0.22 + (0.50 - side.abs() * 0.3) * up + 0.02 * sin(t * 2 + i),
                0.05 + 0.08 * up,
              )
          ..rotation = euler(t * 1.6 + i, 0, 0.12 * sin(t * 1.7 + i))
          ..scale = Vector3.all(max(0.01, big * up * gone));
      }, nodes: [n]);
    }
  }

  void tick(double dt) {
    _t += dt;
    if (!_landed && _t >= _falling) {
      _landed = true;
      _squash.speed = 11;
      _sound(Sfx.boing);
      _bits.burst('puff', at, count: 7, out: 1.4, up: 0.5, pull: 0.4);
    }
    if (_t >= _burstAt && !_burst) _pop();

    final straining = _burstAt.isFinite && !_burst;
    if (straining) {
      _squash.target = 0.55;
      _wobble.speed += sin(_t * 70) * 90 * dt;
    } else {
      _squash.target = 0;
    }
    // Every so often the lid lets a little out.
    final itch = _burst ? 0.0 : max(0.0, sin(_t * 2.1) - 0.82) * 1.1;
    _open.target = _burst ? 1 : itch;
    _lick.target = _burst ? 1 : (itch > 0.02 ? 0.9 : 0.15);
    for (final s in [_open, _lick, _squash, _wobble]) {
      s.tick(dt);
    }

    final drop = _t < _falling
        ? 2.2 * (1 - pow(_t / _falling, 2).toDouble())
        : 0.0;
    final breath = 0.02 * sin(_t * 3);
    final flat = _squash.value.clamp(-0.8, 1.2);
    final tall = 1 - 0.34 * flat + breath, wide = 1 + 0.22 * flat - breath / 2;
    node
      ..position = at + Vector3(0, drop, 0)
      ..rotation = euler(
        0.10 * sin(_t * 0.9),
        0,
        0.16 * _wobble.value.clamp(-1.6, 1.6),
      )
      ..scale = Vector3(size * wide, size * tall, size * wide);

    // Shifts its weight from one shoe to the other.
    for (final (i, s) in _shoes.indexed) {
      final lift = max(0.0, sin(_t * 5 + i * pi)) * (_burst ? 0.035 : 0.018);
      s.position = _shoesAt[i] + Vector3(0, lift, 0);
      s.rotation = euler(0, -lift * 6, 0);
    }
    _body.position = _bodyAt + Vector3(0, 0.008 * sin(_t * 10).abs(), 0);
    _lid.rotation = euler(0, -1.75 * _open.value.clamp(-0.03, 1.25), 0);
    _tongue.scale = Vector3(1, 1, _lick.value.clamp(0.1, 1.4));
    final blink = (_t % 2.9) < 0.12 || straining ? 0.15 : 1.0;
    for (final (i, e) in _eyes.indexed) {
      e
        ..rotation = euler(
          0.4 * sin(_t * 1.3),
          0.2 * sin(_t * 1.9 + i * 0.3),
          0,
        )
        ..scale = Vector3(1, blink, 1);
    }
  }
}
