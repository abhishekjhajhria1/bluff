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
    case Throwable.slipper || Throwable.trout || Throwable.duck:
      final (word, back, front) = switch (item) {
        Throwable.trout => ('SLAP!', const Color(0xFF7FD3E8), Tint.ink),
        Throwable.duck => ('SQUEAK', const Color(0xFFFFE14D), Tint.vermilion),
        _ => ('THWACK', Tint.marigold, Tint.vermilion),
      };
      final star = Path();
      for (var i = 0; i < 20; i++) {
        final a = i * pi / 10;
        final r = i.isEven ? 50.0 : 27.0 + rng.nextDouble() * 6;
        i == 0
            ? star.moveTo(cos(a) * r, sin(a) * r)
            : star.lineTo(cos(a) * r, sin(a) * r);
      }
      star.close();
      canvas.drawPath(star, ink(back));
      canvas.drawPath(star, _line(Tint.ink.withValues(alpha: opacity), 3));
      final text = TextPainter(
        text: TextSpan(
          text: word,
          style: Lettering.shout(13.5, front.withValues(alpha: opacity)),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
      text.dispose();
    case Throwable.rose || Throwable.crown:
      final (one, two) = item == Throwable.rose
          ? (const Color(0xFFE8315B), Tint.rose)
          : (Tint.marigold, const Color(0xFFFFF0A8));
      for (var i = 0; i < 16; i++) {
        final a = rng.nextDouble() * 2 * pi;
        final r = 12 + rng.nextDouble() * 40;
        canvas.save();
        canvas.translate(cos(a) * r, sin(a) * r + drip * 60);
        canvas.rotate(a + drip * 4);
        final petal = const Rect.fromLTWH(-6, -4, 12, 8);
        item == Throwable.rose
            ? canvas.drawOval(petal, ink(i.isEven ? one : two))
            : canvas.drawRect(petal.deflate(1), ink(i.isEven ? one : two));
        canvas.restore();
      }
    case Throwable.cactus:
      // Spines, still quivering, and one consoling flower.
      for (var i = 0; i < 26; i++) {
        final a = i * 2.4, r = 6 + 40 * sqrt(i / 26);
        final from = Offset(cos(a), sin(a)) * r;
        final tilt = a + 0.5 * sin(drip * 30 + i);
        canvas.drawLine(
          from,
          from + Offset(cos(tilt), sin(tilt)) * 15,
          _line(const Color(0xFFFFF6DC).withValues(alpha: opacity), 1.8),
        );
        canvas.drawCircle(from, 3, ink(const Color(0xFF2F8F4E)));
      }
      for (var i = 0; i < 6; i++) {
        final a = i * pi / 3 + drip;
        canvas.drawCircle(
          Offset(cos(a), sin(a)) * 7,
          6,
          ink(const Color(0xFFFF5FA2)),
        );
      }
      canvas.drawCircle(Offset.zero, 5, ink(Tint.marigold));
    case Throwable.cloud:
      // Rain down the glass. Drawn much larger than the rest, so it's thin.
      for (var i = 0; i < 70; i++) {
        final x = (rng.nextDouble() - .5) * 64;
        final start = -62 + rng.nextDouble() * 110;
        final y = start + drip * (8 + rng.nextDouble() * 55);
        final w = .5 + rng.nextDouble() * .7;
        canvas.drawLine(
          Offset(x, start),
          Offset(x, y),
          _line(const Color(0xFFD9F3FF).withValues(alpha: opacity * .4), w),
        );
        canvas.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: w * 2.4, height: w * 3),
          ink(const Color(0xFFC4E9FF)),
        );
        canvas.drawCircle(
          Offset(x - w * .4, y - w * .5),
          w * .4,
          ink(Colors.white),
        );
      }
    case Throwable.anvil:
      // The screen, or so it looks, has had enough.
      const arms = 19, rings = 7;
      final points = [
        for (var i = 0; i < arms; i++)
          () {
            var a = (i + rng.nextDouble() * .8) * 2 * pi / arms;
            return [
              for (var k = 0; k < rings; k++)
                Offset.fromDirection(
                  a += (rng.nextDouble() - .5) * .16,
                  k * (2.2 + k * 1.9) * (.8 + rng.nextDouble() * .4),
                ),
            ];
          }(),
      ];
      final cracks = Path(), fine = Path();
      for (final (i, arm) in points.indexed) {
        final next = points[(i + 1) % arms];
        final reach = 3 + rng.nextInt(rings - 2);
        cracks.addPolygon(arm.sublist(0, reach), false);
        for (var k = 1; k < reach - 1; k++) {
          final shard = Path()
            ..addPolygon([arm[k], arm[k + 1], next[k + 1], next[k]], true);
          // Every splinter catches the light its own way.
          canvas.drawPath(
            shard,
            ink(Colors.white)
              ..color = Colors.white.withValues(
                alpha: opacity * .26 * pow(rng.nextDouble(), 3),
              ),
          );
          if (rng.nextDouble() < (k < 3 ? .8 : .3)) {
            fine.addPolygon([arm[k], next[k]], false);
          }
        }
      }
      final dark = _line(Tint.ink.withValues(alpha: opacity * .5), .34);
      canvas
        ..drawPath(cracks.shift(const Offset(.22, .22)), dark)
        ..drawPath(fine.shift(const Offset(.18, .18)), dark)
        ..drawPath(
          cracks,
          _line(Colors.white.withValues(alpha: opacity * .95), .3),
        )
        ..drawPath(
          fine,
          _line(Colors.white.withValues(alpha: opacity * .8), .18),
        );
      for (var i = 0; i < 26; i++) {
        canvas.drawCircle(
          Offset.fromDirection(
            rng.nextDouble() * 2 * pi,
            3.4 * rng.nextDouble(),
          ),
          .3 + rng.nextDouble() * .5,
          ink(Colors.white),
        );
      }
    case Throwable.clock:
      // It keeps time, after a fashion.
      final face = Path()
        ..addOval(Rect.fromCenter(center: Offset.zero, width: 84, height: 72));
      for (var i = 0; i < 4; i++) {
        final x = -27.0 + i * 18, length = 30 + (8 + i * 17 % 23) * 2 * drip;
        face.addRRect(
          RRect.fromLTRBR(x - 7, 0, x + 7, length, const Radius.circular(7)),
        );
      }
      canvas
        ..drawPath(face, _line(Tint.marigoldDeep.withValues(alpha: opacity), 7))
        ..drawPath(face, ink(const Color(0xFFFFFBF0)));
      for (var i = 0; i < 12; i++) {
        final a = i * pi / 6;
        final at = Offset(cos(a) * 34, sin(a) * 28 + 6 * drip * sin(a).abs());
        canvas.drawCircle(at, i % 3 == 0 ? 2.6 : 1.5, ink(Tint.ink));
      }
      for (final (turns, length, width) in const [
        (1.0, 26.0, 2.6),
        (.12, 17.0, 3.6),
      ]) {
        canvas.drawLine(
          Offset.zero,
          Offset.fromDirection(-pi / 2 + drip * 5 * turns, length),
          _line(Tint.ink.withValues(alpha: opacity), width),
        );
      }
    default:
      final (main, dot) = switch (item) {
        Throwable.egg => (const Color(0xFFFFFDF2), const Color(0xFFFFC01F)),
        Throwable.balloon => (const Color(0xFF55BDEB), const Color(0xFFD4F1FF)),
        Throwable.cake => (const Color(0xFFFFC2D2), Tint.vermilion),
        Throwable.pie => (const Color(0xFFFFF8EA), const Color(0xFFF0D9B0)),
        Throwable.hive => (const Color(0xFFF4A21C), const Color(0xFF3A2413)),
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
