import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart' show Offset, Size;
import 'package:flutter_scene/scene.dart';

import '../core/cards.dart';
import '../ui/art/cards.dart';
import 'math.dart';

/// Playing cards as real objects. Bigger than life so they read on a phone.
class CardFactory {
  static const width = 0.135, height = 0.189;

  final Map<String, Texture2D> _textures = {};
  late final _front = _panel(1), _behind = _panel(-1);

  /// A rounded card shape facing +Z or -Z.
  static MeshGeometry _panel(double way) {
    const corner = 0.012, steps = 4;
    final at = <Offset>[];
    for (var q = 0; q < 4; q++) {
      final cx = (q == 0 || q == 3 ? 1 : -1) * (width / 2 - corner);
      final cy = (q < 2 ? 1 : -1) * (height / 2 - corner);
      for (var i = 0; i <= steps; i++) {
        final a = (q + i / steps) * pi / 2;
        at.add(Offset(cx + cos(a) * corner, cy + sin(a) * corner));
      }
    }
    final p = <double>[0, 0, 0.0008 * way], n = <double>[0, 0, way];
    final uv = <double>[0.5, 0.5];
    for (final o in at) {
      p.addAll([o.dx, o.dy, 0.0008 * way]);
      n.addAll([0, 0, way]);
      uv.addAll([0.5 + way * o.dx / width, 0.5 - o.dy / height]);
    }
    final tri = <int>[];
    for (var i = 0; i < at.length; i++) {
      final a = 1 + i, b = 1 + (i + 1) % at.length;
      tri.addAll(way > 0 ? [0, a, b] : [0, b, a]);
    }
    return MeshGeometry.fromArrays(
      positions: Float32List.fromList(p),
      normals: Float32List.fromList(n),
      texCoords: Float32List.fromList(uv),
      indices: tri,
    );
  }

  Future<Texture2D> _paint(
    String key,
    void Function(ui.Canvas, Size) draw,
  ) async {
    final had = _textures[key];
    if (had != null) return had;
    const size = Size(200, 280);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)
      ..drawColor(const ui.Color(0xFFFFFAEC), ui.BlendMode.src);
    draw(canvas, size);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      size.width.toInt(),
      size.height.toInt(),
    );
    picture.dispose();
    final texture = await Texture2D.fromImage(image);
    image.dispose();
    return _textures[key] ??= texture;
  }

  final Map<String, PhysicallyBasedMaterial> _materials = {};
  PhysicallyBasedMaterial _material(String key) => _materials.putIfAbsent(
    key,
    () => PhysicallyBasedMaterial()
      ..metallicFactor = 0
      ..roughnessFactor = 0.55,
  );

  void _fill(String key, void Function(ui.Canvas, Size) draw) {
    final material = _material(key);
    if (material.baseColorTexture != null) return;
    _paint(key, draw).then((t) => material.baseColorTexture = t);
  }

  /// Paints these card backs ahead of time, so none appear blank.
  Future<void> ready(Set<String> backs) => Future.wait([
    for (final b in {...backs, 'sunburst'})
      _paint(
        'back:$b',
        (c, s) => paintCardBack(c, s, b),
      ).then((t) => _material('back:$b').baseColorTexture = t),
  ]);

  /// A card whose face looks along +Z and back along -Z.
  Node make({CardId? face, String back = 'sunburst'}) {
    final backKey = 'back:$back',
        faceKey =
            'face:${face == null ? '' : '${rankOf(face)}${suitOf(face)}'}';
    _fill(backKey, (c, s) => paintCardBack(c, s, back));
    if (face != null) {
      _fill(faceKey, (c, s) => paintCardFace(c, s, face));
    }
    return Node(
      name: 'card',
      mesh: Mesh.primitives(
        primitives: [
          MeshPrimitive(_front, _material(faceKey)),
          MeshPrimitive(_behind, _material(backKey)),
        ],
      ),
    );
  }

  /// A hand of cards spread like a fan. Backs look along +Z.
  Node fan(int count, String back) {
    final root = Node(name: 'fan');
    final shown = min(count, 11);
    for (var i = 0; i < shown; i++) {
      final k = shown == 1 ? 0.0 : i / (shown - 1) - 0.5;
      final spread = 0.24 + 0.075 * shown;
      final a = -k * spread;
      final pivot = Vector3(0, -0.13, 0);
      final card = make(back: back)
        ..shadowCastingMode = i == shown ~/ 2
            ? ShadowCastingMode.on
            : ShadowCastingMode.off
        ..rotation = euler(0, 0, a) * euler(pi, 0, 0);
      card.position =
          pivot + Vector3(-sin(a) * 0.19, cos(a) * 0.19, 0.0022 * i);
      root.add(card);
    }
    return root;
  }
}

/// A card on its way somewhere.
class Flight {
  Flight(
    this.node, {
    required this.from,
    required this.to,
    required this.turnFrom,
    required this.turnTo,
    this.seconds = 0.5,
    this.delay = 0,
    this.height = 0.25,
    this.spins = 0,
    this.sizeTo = 1,
    this.onLand,
  });

  final Node node;
  final Vector3 Function() from;
  final Vector3 Function() to;
  final Quaternion turnFrom, turnTo;
  final double seconds, height, spins, sizeTo;
  final void Function()? onLand;
  double delay;
  double _t = 0;
  Vector3? _start;

  /// True once it has landed.
  bool tick(double dt) {
    if (delay > 0) {
      delay -= dt;
      node.visible = false;
      return false;
    }
    node.visible = true;
    _start ??= from();
    _t = min(1, _t + dt / seconds);
    final k = _t * _t * (3 - 2 * _t);
    node.position =
        mix3(_start!, to(), k) + Vector3(0, sin(_t * pi) * height, 0);
    final flip = Quaternion(
      mix(turnFrom.x, turnTo.x, k),
      mix(turnFrom.y, turnTo.y, k),
      mix(turnFrom.z, turnTo.z, k),
      mix(turnFrom.w, turnTo.w, k),
    )..normalize();
    node.rotation = euler(spins * 2 * pi * k, 0, 0) * flip;
    node.scale = Vector3.all(mix(1, sizeTo, k));
    if (_t < 1) return false;
    onLand?.call();
    return true;
  }
}
