import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/cards.dart';
import '../theme.dart';

const cardAspect = 58 / 82;

bool _isRed(String suit) => suit == 'H' || suit == 'D';

/// Draws a suit symbol centred on [c] inside a [size] square.
void paintSuit(Canvas canvas, String suit, Offset c, double size, Color color) {
  final paint = Paint()..color = color;
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.scale(size / 100);
  switch (suit) {
    case 'D':
      canvas.drawPath(
        Path()
          ..moveTo(0, -50)
          ..quadraticBezierTo(14, -20, 38, 0)
          ..quadraticBezierTo(14, 20, 0, 50)
          ..quadraticBezierTo(-14, 20, -38, 0)
          ..quadraticBezierTo(-14, -20, 0, -50),
        paint,
      );
    case 'H':
      canvas.drawPath(_heart, paint);
    case 'S':
      canvas.save();
      canvas.translate(0, -6);
      canvas.scale(1, -1);
      canvas.drawPath(_heart, paint);
      canvas.restore();
      canvas.drawPath(_stem, paint);
    case 'C':
      canvas.drawCircle(const Offset(0, -24), 21, paint);
      canvas.drawCircle(const Offset(-24, 9), 21, paint);
      canvas.drawCircle(const Offset(24, 9), 21, paint);
      canvas.drawCircle(const Offset(0, 0), 12, paint);
      canvas.drawPath(_stem, paint);
  }
  canvas.restore();
}

final _heart = Path()
  ..moveTo(0, 46)
  ..cubicTo(-14, 26, -46, 6, -46, -18)
  ..cubicTo(-46, -44, -10, -48, 0, -20)
  ..cubicTo(10, -48, 46, -44, 46, -18)
  ..cubicTo(46, 6, 14, 26, 0, 46);

final _stem = Path()
  ..moveTo(-4, 4)
  ..quadraticBezierTo(-4, 34, -18, 48)
  ..lineTo(18, 48)
  ..quadraticBezierTo(4, 34, 4, 4)
  ..close();

void paintCardFace(Canvas canvas, Size size, CardId card) {
  final w = size.width;
  final rrect = RRect.fromRectAndRadius(
    Offset.zero & size,
    Radius.circular(w * 0.11),
  );
  canvas.drawRRect(rrect, Paint()..color = const Color(0xFFFFF9EA));
  canvas.drawRRect(
    rrect.deflate(0.5),
    Paint()
      ..color = Tint.ink.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1,
  );
  final suit = suitOf(card);
  final color = _isRed(suit) ? Tint.vermilion : Tint.ink;
  final label = TextPainter(
    text: TextSpan(
      text: rankLabel(rankOf(card)),
      style: Lettering.label(
        w * 0.46,
        color,
        FontWeight.w700,
      ).copyWith(height: 1, letterSpacing: rankOf(card) == 'T' ? -w * 0.03 : 0),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  label.paint(canvas, Offset(w * 0.09, w * 0.08));
  label.dispose();
  paintSuit(canvas, suit, Offset(w * 0.23, w * 0.68), w * 0.25, color);
  paintSuit(canvas, suit, Offset(w * 0.63, size.height * 0.7), w * 0.56, color);
}

void paintCardBack(Canvas canvas, Size size, String back) {
  final w = size.width, h = size.height;
  final outer = RRect.fromRectAndRadius(
    Offset.zero & size,
    Radius.circular(w * 0.11),
  );
  final (base, mark) = switch (back) {
    'checks' => (Tint.ink, Tint.marigold),
    'waves' => (Tint.peacock, Tint.ice),
    'eyes' => (Tint.marigold, Tint.ink),
    'peacock' => (const Color(0xFF0F7E6E), Tint.marigold),
    'gold' => (const Color(0xFFD99A12), const Color(0xFFFFE9A6)),
    'midnight' => (const Color(0xFF14102B), const Color(0xFFB9A7FF)),
    _ => (Tint.vermilion, Tint.marigold),
  };
  canvas.drawRRect(outer, Paint()..color = Tint.paper);
  final inner = outer.deflate(w * 0.055);
  canvas.save();
  canvas.clipRRect(inner);
  canvas.drawRect(Offset.zero & size, Paint()..color = base);
  final fill = Paint()..color = mark;
  final line = Paint()
    ..color = mark
    ..style = PaintingStyle.stroke
    ..strokeWidth = w * 0.03;
  final c = Offset(w / 2, h / 2);
  switch (back) {
    case 'checks':
      final s = w / 5;
      for (var y = 0; y * s < h; y++) {
        for (var x = y.isEven ? 0 : 1; x < 6; x += 2) {
          final m = Offset(x * s + s / 2, y * s + s / 2);
          canvas.drawPath(
            Path()..addPolygon([
              m.translate(0, -s * .62),
              m.translate(s * .62, 0),
              m.translate(0, s * .62),
              m.translate(-s * .62, 0),
            ], true),
            fill,
          );
        }
      }
    case 'waves':
      final r = w / 5;
      for (var y = 0; y < 12; y++) {
        for (var x = -1; x < 6; x++) {
          final m = Offset(x * r * 1.6 + (y.isOdd ? r * .8 : 0), y * r * .75);
          canvas.drawCircle(m, r * .8, Paint()..color = base);
          canvas.drawCircle(m, r * .76, line);
          canvas.drawCircle(m, r * .4, line);
        }
      }
    case 'eyes':
      for (var y = 0; y < 5; y++) {
        for (var x = 0; x < 3; x++) {
          final m = Offset(
            w * (0.2 + x * 0.32) + (y.isOdd ? -w * .16 : 0),
            h * (0.1 + y * 0.2),
          );
          final e = w * .13;
          canvas.drawPath(
            Path()
              ..moveTo(m.dx - e, m.dy)
              ..quadraticBezierTo(m.dx, m.dy - e * 1.3, m.dx + e, m.dy)
              ..quadraticBezierTo(m.dx, m.dy + e * 1.3, m.dx - e, m.dy),
            Paint()..color = Tint.paper,
          );
          canvas.drawCircle(m, e * .48, fill);
        }
      }
    case 'peacock':
      for (var y = 6; y >= 0; y--) {
        for (var x = -1; x < 4; x++) {
          final m = Offset(
            w * (0.14 + x * 0.36) + (y.isOdd ? w * .18 : 0),
            h * (0.02 + y * .17),
          );
          canvas.drawOval(
            Rect.fromCenter(center: m, width: w * .36, height: w * .46),
            Paint()..color = base,
          );
          canvas.drawOval(
            Rect.fromCenter(center: m, width: w * .33, height: w * .43),
            line,
          );
          canvas.drawCircle(m.translate(0, w * .05), w * .09, fill);
          canvas.drawCircle(
            m.translate(0, w * .06),
            w * .05,
            Paint()..color = Tint.ink,
          );
        }
      }
    case 'midnight':
      final rng = Random(4);
      for (var i = 0; i < 26; i++) {
        canvas.drawCircle(
          Offset(rng.nextDouble() * w, rng.nextDouble() * h),
          w * (.008 + rng.nextDouble() * .018),
          fill,
        );
      }
      canvas.drawCircle(c, w * .22, Paint()..color = Tint.paper);
      canvas.drawCircle(
        c.translate(w * .09, -w * .05),
        w * .19,
        Paint()..color = base,
      );
    default:
      for (var i = 0; i < 16; i++) {
        final a = i * pi / 8, b = a + pi / 16;
        canvas.drawPath(
          Path()
            ..moveTo(c.dx, c.dy)
            ..lineTo(c.dx + cos(a) * h, c.dy + sin(a) * h)
            ..lineTo(c.dx + cos(b) * h, c.dy + sin(b) * h)
            ..close(),
          fill,
        );
      }
      canvas.drawCircle(c, w * .22, Paint()..color = Tint.paper);
      _paintFlame(canvas, c.translate(0, w * .02), w * .34, base);
  }
  canvas.restore();
  canvas.drawRRect(
    outer.deflate(0.5),
    Paint()
      ..color = Tint.ink.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1,
  );
}

void _paintFlame(Canvas canvas, Offset c, double size, Color color) {
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.scale(size / 100);
  canvas.drawPath(flamePath, Paint()..color = color);
  canvas.restore();
}

/// A flame about 100 units tall, centred on the origin.
final flamePath = Path()
  ..moveTo(4, -50)
  ..cubicTo(10, -26, 34, -12, 34, 16)
  ..cubicTo(34, 38, 18, 50, 0, 50)
  ..cubicTo(-18, 50, -34, 38, -34, 16)
  ..cubicTo(-34, 0, -24, -8, -20, -22)
  ..cubicTo(-12, -14, -10, -8, -8, -2)
  ..cubicTo(2, -14, 6, -30, 4, -50)
  ..close();

class CardFace extends StatelessWidget {
  const CardFace(this.card, {this.width = 58, super.key});
  final CardId card;
  final double width;
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(width, width / cardAspect),
    painter: _CardPainter(face: card),
  );
}

class CardBack extends StatelessWidget {
  const CardBack(this.back, {this.width = 58, super.key});
  final String back;
  final double width;
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(width, width / cardAspect),
    painter: _CardPainter(back: back),
  );
}

class _CardPainter extends CustomPainter {
  const _CardPainter({this.face, this.back});
  final CardId? face;
  final String? back;
  @override
  void paint(Canvas canvas, Size size) => face != null
      ? paintCardFace(canvas, size, face!)
      : paintCardBack(canvas, size, back!);
  @override
  bool shouldRepaint(_CardPainter old) => old.face != face || old.back != back;
}
