import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/throwables.dart';
import '../theme.dart';

Paint _fill(Color c) => Paint()..color = c;
Paint _line(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// What a thing leaves behind when it lands. [grow] 0-1 spreads it, [drip] 0-1
/// lets it run down.
void paintSplat(
  Canvas canvas,
  Throwable item,
  double size,
  int seed, {
  required double grow,
  required double drip,
  double opacity = 1,
}) {
  final rng = Random(seed);
  Paint ink(Color c) => _fill(c.withValues(alpha: opacity));
  canvas.save();
  canvas.scale(size / 100 * grow);
  switch (item) {
    case Throwable.slipper:
      final star = Path();
      for (var i = 0; i < 20; i++) {
        final a = i * pi / 10;
        final r = i.isEven ? 50.0 : 27.0 + rng.nextDouble() * 6;
        i == 0
            ? star.moveTo(cos(a) * r, sin(a) * r)
            : star.lineTo(cos(a) * r, sin(a) * r);
      }
      star.close();
      canvas.drawPath(star, ink(Tint.marigold));
      canvas.drawPath(star, _line(Tint.ink.withValues(alpha: opacity), 3));
      final text = TextPainter(
        text: TextSpan(
          text: 'THWACK',
          style: Lettering.shout(17, Tint.vermilion.withValues(alpha: opacity)),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
      text.dispose();
    case Throwable.rose:
      for (var i = 0; i < 16; i++) {
        final a = rng.nextDouble() * 2 * pi;
        final r = 12 + rng.nextDouble() * 40;
        canvas.save();
        canvas.translate(cos(a) * r, sin(a) * r + drip * 60);
        canvas.rotate(a + drip * 4);
        canvas.drawOval(
          const Rect.fromLTWH(-6, -4, 12, 8),
          ink(i.isEven ? const Color(0xFFE8315B) : Tint.rose),
        );
        canvas.restore();
      }
    default:
      final (main, dot) = switch (item) {
        Throwable.egg => (const Color(0xFFFFFDF2), const Color(0xFFFFC01F)),
        Throwable.balloon => (const Color(0xFF55BDEB), const Color(0xFFD4F1FF)),
        Throwable.cake => (const Color(0xFFFFC2D2), Tint.vermilion),
        Throwable.goldTomato => (
          const Color(0xFFF2B01E),
          const Color(0xFFFFF0A8),
        ),
        _ => (Tint.vermilion, const Color(0xFFFFD27A)),
      };
      // A lumpy blob with drops thrown clear of it.
      final blob = Path();
      const lobes = 11;
      final radii = [
        for (var i = 0; i < lobes; i++) 27 + rng.nextDouble() * 20,
      ];
      Offset at(int i) {
        final a = i * 2 * pi / lobes;
        return Offset(cos(a), sin(a)) * radii[i % lobes];
      }

      Offset mid(int i) => (at(i) + at(i + 1)) / 2;
      blob.moveTo(mid(0).dx, mid(0).dy);
      for (var i = 1; i <= lobes; i++) {
        blob.quadraticBezierTo(at(i).dx, at(i).dy, mid(i).dx, mid(i).dy);
      }
      canvas.drawPath(blob, ink(main));
      for (var i = 0; i < 9; i++) {
        final a = rng.nextDouble() * 2 * pi;
        final r = 44 + rng.nextDouble() * 22;
        canvas.drawCircle(
          Offset(cos(a) * r, sin(a) * r),
          2 + rng.nextDouble() * 5,
          ink(main),
        );
      }
      for (var i = 0; i < 4; i++) {
        final x = -24.0 + i * 16 + rng.nextDouble() * 6;
        final w = 5 + rng.nextDouble() * 4;
        final length = (24 + rng.nextDouble() * 50) * drip + 14;
        canvas.drawRRect(
          RRect.fromLTRBR(
            x - w / 2,
            0,
            x + w / 2,
            14 + length,
            Radius.circular(w),
          ),
          ink(main),
        );
        canvas.drawCircle(Offset(x, 14 + length), w * .8, ink(main));
      }
      if (item == Throwable.egg) {
        canvas.drawCircle(Offset(2, 2 + drip * 10), 17, ink(dot));
        canvas.drawCircle(
          Offset(-4, -4 + drip * 10),
          4,
          ink(const Color(0xFFFFF3C4)),
        );
      } else {
        for (var i = 0; i < 8; i++) {
          final a = rng.nextDouble() * 2 * pi;
          final r = rng.nextDouble() * 24;
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset(cos(a) * r, sin(a) * r),
              width: 5,
              height: 3.4,
            ),
            ink(dot),
          );
        }
      }
  }
  canvas.restore();
}
