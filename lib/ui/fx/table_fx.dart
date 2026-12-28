import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/throwables.dart';
import '../art/splat.dart';
import '../theme.dart';
import 'fx.dart';

Duration _ms(int ms) => Duration(milliseconds: ms);

/// You got hit: it covers your own screen and runs down the glass.
class ScreenSplat extends Fx {
  ScreenSplat(this.item, this.seed) : super(_ms(2400));
  final Throwable item;
  final int seed;

  @override
  void paint(Canvas canvas, Size size, double t) {
    final rng = Random(seed);
    final blobs = switch (item) {
      Throwable.slipper ||
      Throwable.rose ||
      Throwable.crown ||
      Throwable.duck ||
      Throwable.trout ||
      Throwable.clock ||
      Throwable.cloud ||
      Throwable.anvil ||
      Throwable.pie => 1,
      _ => 3,
    };
    final wide = switch (item) {
      Throwable.anvil || Throwable.cloud => 1.7,
      Throwable.pie => 1.25,
      _ => .8,
    };
    for (var i = 0; i < blobs; i++) {
      final p = span(t, i * .04, 1);
      if (p <= 0) continue;
      canvas.save();
      canvas.translate(
        size.width * (.25 + rng.nextDouble() * .5),
        size.height * (.2 + rng.nextDouble() * .3) + p * p * 60,
      );
      paintSplat(
        canvas,
        item,
        size.width * (i == 0 ? wide : .42),
        seed + i,
        grow: Curves.easeOutBack.transform(span(p, 0, .12)),
        drip: p * 1.4,
        opacity: .92 * fadeAfter(p, .55),
      );
      canvas.restore();
    }
  }
}

class _Spark {
  _Spark(Random rng, {double spread = 1, double up = 1})
    : x = (rng.nextDouble() - .5) * spread,
      vx = (rng.nextDouble() - .5) * spread,
      vy = -(.4 + rng.nextDouble()) * up,
      size = .4 + rng.nextDouble() * .6,
      late = rng.nextDouble(),
      tone = rng.nextDouble();
  final double x, vx, vy, size, late, tone;
}

/// A word that pops up in a speech bubble and floats off.
class SayFx extends Fx {
  SayFx(
    this.at,
    this.text, {
    this.color = Tint.paper,
    this.ink = Tint.ink,
    this.size = 19,
    super.delay,
    super.onStart,
    int ms = 1300,
  }) : super(_ms(ms));
  final Offset at;
  final String text;
  final Color color;
  final Color ink;
  final double size;

  @override
  void paint(Canvas canvas, Size box, double t) {
    final o = fadeAfter(t, .75);
    final label = TextPainter(
      text: TextSpan(
        text: text,
        style: Lettering.shout(size, ink.withValues(alpha: o)),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 220);
    final w = label.width + 22, h = label.height + 12;
    // Keep the bubble on screen for players at the edges.
    final x = at.dx
        .clamp(w / 2 + 6, max(w / 2 + 6, box.width - w / 2 - 6))
        .toDouble();
    canvas.translate(x, at.dy - 18 * t);
    canvas.scale(Curves.elasticOut.transform(span(t, 0, .4)));
    final bubble = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: w, height: h),
          const Radius.circular(12),
        ),
      )
      ..moveTo(-7 + (at.dx - x), h / 2 - 1)
      ..lineTo(at.dx - x, h / 2 + 10)
      ..lineTo(7 + (at.dx - x), h / 2 - 1)
      ..close();
    canvas.drawPath(bubble, fill(color, o));
    label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
    label.dispose();
  }
}

/// Paper confetti over the whole screen.
class ConfettiFx extends Fx {
  ConfettiFx({super.onStart, super.delay}) : super(_ms(4200));
  late final _bits = List.generate(
    130,
    (i) => _Spark(Random(i), spread: 1, up: 1),
  );
  static const _colors = [
    Tint.vermilion,
    Tint.marigold,
    Tint.paper,
    Tint.leaf,
    Tint.rose,
    Tint.ice,
  ];

  @override
  void paint(Canvas canvas, Size size, double t) {
    for (var i = 0; i < _bits.length; i++) {
      final b = _bits[i];
      final p = span(t, b.late * .3, 1);
      if (p <= 0) continue;
      final x =
          size.width * (.5 + b.x * 1.1 + b.vx * .3 * p) + sin(p * 14 + i) * 12;
      final y = size.height * (-.06 + p * p * .5 + p * (.5 + b.size * .4));
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p * 10 * b.vx + i);
      canvas.scale(1, cos(p * 18 + i));
      canvas.drawRect(
        Rect.fromCenter(center: Offset.zero, width: 9, height: 14 * b.size),
        fill(_colors[i % _colors.length], fadeAfter(p, .85)),
      );
      canvas.restore();
    }
  }
}

/// Coins jumping into a purse.
class CoinsFx extends Fx {
  CoinsFx(this.from, this.to, {super.onStart, super.delay}) : super(_ms(1100));
  final Offset from, to;

  @override
  void paint(Canvas canvas, Size size, double t) {
    final rng = Random(6);
    for (var i = 0; i < 12; i++) {
      final spread = Offset(rng.nextDouble() - .5, rng.nextDouble() - .5) * 90;
      final p = Curves.easeInCubic.transform(span(t, i * .03, .6 + i * .03));
      if (p <= 0 || p >= 1) continue;
      final at = arc(from + spread * (1 - p) * min(1, p * 8), to, p, 40);
      canvas.drawCircle(at, 9, fill(Tint.marigoldDeep));
      canvas.drawCircle(at, 6.5, fill(Tint.marigold));
    }
  }
}

/// A word the whole table hears, stamped across the middle of the screen.
class ShoutFx extends Fx {
  ShoutFx(this.word, this.line, this.color) : super(_ms(1700));
  final String word;
  final String line;
  final Color color;

  static TextPainter _lay(String text, TextStyle style, double width) =>
      TextPainter(
        text: TextSpan(text: text, style: style),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: width);

  @override
  void paint(Canvas canvas, Size size, double t) {
    final o = fadeAfter(t, .82);
    final wide = size.width * .94;
    var px = min(92.0, size.width * .23);
    TextPainter layer(Paint paint) => _lay(
      word,
      Lettering.shout(px).copyWith(foreground: paint),
      size.width * 3,
    );
    var face = layer(fill(color, o));
    if (face.width > wide) {
      px *= wide / face.width;
      face.dispose();
      face = layer(fill(color, o));
    }
    final edge = layer(
      Paint()
        ..color = Tint.ink.withValues(alpha: o)
        ..style = PaintingStyle.stroke
        ..strokeWidth = px * .17
        ..strokeJoin = StrokeJoin.round,
    );
    final pop = t < .09
        ? 2.1 - 1.1 * Curves.easeOutCubic.transform(t / .09)
        : 1 + .05 * sin(min(1, (t - .09) * 9) * pi);
    canvas
      ..translate(size.width / 2, size.height * .215)
      ..rotate(-.075)
      ..scale(pop);
    final at = Offset(-face.width / 2, -face.height / 2);
    edge
      ..paint(canvas, at + Offset(0, px * .07))
      ..paint(canvas, at);
    face.paint(canvas, at);
    edge.dispose();
    if (line.isNotEmpty) {
      final sub = _lay(
        line,
        Lettering.label(19, Tint.ink.withValues(alpha: o)),
        wide,
      );
      final box = Rect.fromCenter(
        center: Offset(0, face.height / 2 + 12),
        width: sub.width + 26,
        height: sub.height + 8,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(6)),
        fill(Tint.paper, o),
      );
      sub
        ..paint(canvas, box.center - Offset(sub.width / 2, sub.height / 2))
        ..dispose();
    }
    face.dispose();
  }
}
