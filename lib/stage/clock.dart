import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_scene/scene.dart';

import 'math.dart';

/// The turn timer: a pocket watch that has gone soft and slides off the table
/// as time runs out.
class MeltingClock {
  MeltingClock() {
    _place(0, 1);
    node.add(Node(mesh: Mesh(_face, _faceMaterial)));
    node.add(Node(mesh: Mesh(_rim, _gold)));
    node.add(Node(mesh: Mesh(_hands, _black)));
    _paintFace().then((t) => _faceMaterial.baseColorTexture = t);
  }

  static const _radius = 0.185, _around = 36, _rings = 9;

  /// Local +Z runs off the edge of the table; the edge is at z = 0.
  final Node node = Node(name: 'clock');

  final _faceMaterial = PhysicallyBasedMaterial()
    ..metallicFactor = 0
    ..roughnessFactor = 0.3
    ..doubleSided = true;
  final _gold = PhysicallyBasedMaterial()
    ..setBaseColor(const Color(0xFFF3B93F).toRgba())
    ..metallicFactor = 0.9
    ..roughnessFactor = 0.22;
  final _black = PhysicallyBasedMaterial()
    ..setBaseColor(const Color(0xFF21112E).toRgba())
    ..metallicFactor = 0
    ..roughnessFactor = 0.4
    ..doubleSided = true;

  late final MeshGeometry _face = _build(
    _facePoints(0),
    _faceIndex(),
    _faceUv(),
  );
  late final MeshGeometry _rim = _build(
    _rimPoints(0),
    _tubeIndex(_around, 6),
    null,
  );
  late final MeshGeometry _hands = _build(
    _handPoints(0, 1),
    _handIndex(),
    null,
  );

  static MeshGeometry _build(Float32List p, List<int> index, Float32List? uv) =>
      MeshGeometry.fromArrays(
        positions: p,
        texCoords: uv,
        indices: index,
        storage: GeometryStorage.updatable,
        bounds: Aabb3.minMax(Vector3(-0.6, -0.9, -0.6), Vector3(0.6, 0.3, 0.6)),
      );

  /// Lays the flat point (x, z) over the table's edge.
  static Vector3 _drape(double x, double z, double melt, [double up = 0]) {
    z += -0.055 + 0.13 * melt;
    const bend = 0.035;
    if (z <= 0) {
      final wave = 0.006 * sin(x * 24 + z * 18);
      return Vector3(x, 0.012 + wave.abs() + up, z);
    }
    final a = min(z / bend, pi / 2);
    final over = max(0.0, z - bend * pi / 2);
    final sag = 1 + melt * (0.8 + 0.5 * cos(x * 17));
    final narrow = 1 - 0.55 * (over / 0.3).clamp(0.0, 1.0) * (0.5 + 0.5 * melt);
    final hang = over * sag;
    return Vector3(
      x * narrow,
      0.012 - (1 - cos(a)) * bend - hang + up * cos(a),
      sin(a) * (bend + up) + 0.012 * sin(over * 30),
    );
  }

  static Float32List _facePoints(double melt) {
    final out = Float32List((1 + _rings * _around) * 3);
    var o = 0;
    void add(double x, double z) {
      final p = _drape(x, z, melt);
      out[o++] = p.x;
      out[o++] = p.y;
      out[o++] = p.z;
    }

    add(0, 0);
    for (var r = 1; r <= _rings; r++) {
      for (var i = 0; i < _around; i++) {
        final a = i / _around * 2 * pi, d = r / _rings * _radius;
        add(sin(a) * d, cos(a) * d);
      }
    }
    return out;
  }

  static List<int> _faceIndex() {
    final out = <int>[];
    for (var i = 0; i < _around; i++) {
      out.addAll([0, 1 + i, 1 + (i + 1) % _around]);
    }
    for (var r = 0; r < _rings - 1; r++) {
      for (var i = 0; i < _around; i++) {
        final a = 1 + r * _around + i, b = 1 + r * _around + (i + 1) % _around;
        out.addAll([a, a + _around, b, b, a + _around, b + _around]);
      }
    }
    return out;
  }

  static Float32List _faceUv() {
    final out = <double>[0.5, 0.5];
    for (var r = 1; r <= _rings; r++) {
      for (var i = 0; i < _around; i++) {
        final a = i / _around * 2 * pi, d = r / _rings * 0.5;
        out.addAll([0.5 + sin(a) * d, 0.5 + cos(a) * d]);
      }
    }
    return Float32List.fromList(out);
  }

  /// The gold ring around the glass.
  static Float32List _rimPoints(double melt) {
    final out = Float32List(_around * 6 * 3);
    var o = 0;
    for (var i = 0; i < _around; i++) {
      final a = i / _around * 2 * pi;
      final c = _drape(sin(a) * _radius, cos(a) * _radius, melt);
      final inner = _drape(
        sin(a) * _radius * 0.9,
        cos(a) * _radius * 0.9,
        melt,
      );
      final side = (c - inner)..normalize();
      final along =
          _drape(sin(a + 0.05) * _radius, cos(a + 0.05) * _radius, melt) - c;
      final up = side.cross(along)..normalize();
      for (var k = 0; k < 6; k++) {
        final b = k / 6 * 2 * pi;
        final p = c + side * (cos(b) * 0.015) + up * (sin(b) * 0.015);
        out[o++] = p.x;
        out[o++] = p.y;
        out[o++] = p.z;
      }
    }
    return out;
  }

  static List<int> _tubeIndex(int around, int sides) => [
    for (var i = 0; i < around; i++)
      for (var k = 0; k < sides; k++) ...[
        i * sides + k,
        (i + 1) % around * sides + k,
        i * sides + (k + 1) % sides,
        i * sides + (k + 1) % sides,
        (i + 1) % around * sides + k,
        (i + 1) % around * sides + (k + 1) % sides,
      ],
  ];

  static const _steps = 9;

  /// Two hands laid on the drooping face, so they bend with it.
  static Float32List _handPoints(double melt, double left) {
    final out = Float32List(2 * _steps * 2 * 3);
    var o = 0;
    // One sweep of the long hand is one turn.
    final long = (1 - left) * 2 * pi;
    for (final (angle, length, wide) in [
      (long, 0.80, 0.008),
      (long / 12 + 2.6, 0.52, 0.012),
    ]) {
      final dx = sin(angle), dz = -cos(angle);
      for (var i = 0; i < _steps; i++) {
        final d = (i / (_steps - 1) * (length + 0.12) - 0.12) * _radius;
        final w = wide * (1 - 0.75 * i / (_steps - 1));
        for (final s in [-1, 1]) {
          final p = _drape(
            dx * d - dz * w * s,
            dz * d + dx * w * s,
            melt,
            0.006,
          );
          out[o++] = p.x;
          out[o++] = p.y;
          out[o++] = p.z;
        }
      }
    }
    return out;
  }

  static List<int> _handIndex() => [
    for (var h = 0; h < 2; h++)
      for (var i = 0; i < _steps - 1; i++) ...[
        for (final k in const [0, 2, 1, 1, 2, 3]) h * _steps * 2 + i * 2 + k,
      ],
  ];

  double _melt = -1, _left = -1;

  void _place(double melt, double left) {
    if ((melt - _melt).abs() < 0.002 && (left - _left).abs() < 0.002) return;
    if ((melt - _melt).abs() >= 0.002) {
      _face.updatePositions(_facePoints(melt));
      _rim.updatePositions(_rimPoints(melt));
    }
    _hands.updatePositions(_handPoints(melt, left));
    _melt = melt;
    _left = left;
  }

  final _soft = Spring(0, stiffness: 26, damping: 5);
  double _time = 0;

  /// [left] is the share of the turn that remains, or null when no clock runs.
  void tick(double dt, double? left) {
    _time += dt;
    _soft.target = left == null ? 0 : pow(1 - left, 1.4) * 0.95;
    _soft.tick(dt);
    final hurry = left != null && left < 0.25 ? 0.03 * sin(_time * 18) : 0.0;
    _place(
      (_soft.value + 0.02 * sin(_time * 1.6) + hurry).clamp(0.0, 1.1),
      left ?? 1,
    );
  }

  static Future<Texture2D> _paintFace() async {
    const s = 256.0;
    final recorder = ui.PictureRecorder();
    final c = ui.Canvas(recorder)
      ..drawColor(const Color(0xFFFFF3D6), BlendMode.src);
    const mid = Offset(s / 2, s / 2);
    c.drawCircle(
      mid,
      s * 0.5,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFFFFF9EA), Color(0xFFFFE2B4)],
        ).createShader(const Rect.fromLTWH(0, 0, s, s)),
    );
    const numerals = [
      'XII', 'I', 'II', 'III', 'IV', 'V', //
      'VI', 'VII', 'VIII', 'IX', 'X', 'XI',
    ];
    for (var i = 0; i < 12; i++) {
      final a = i / 12 * 2 * pi;
      final text = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: numerals[i],
          style: const TextStyle(
            fontFamily: 'Khand',
            fontWeight: FontWeight.w700,
            fontSize: 34,
            color: Color(0xFF33183F),
          ),
        ),
      )..layout();
      c
        ..save()
        ..translate(mid.dx + sin(a) * s * 0.37, mid.dy - cos(a) * s * 0.37)
        ..rotate(a);
      text.paint(c, Offset(-text.width / 2, -text.height / 2));
      c.restore();
    }
    final image = await recorder.endRecording().toImage(s.toInt(), s.toInt());
    final texture = await Texture2D.fromImage(image);
    image.dispose();
    return texture;
  }
}
