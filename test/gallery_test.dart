import 'dart:io';
import 'dart:ui' as ui;

import 'package:bluff/core/throwables.dart';
import 'package:bluff/player/catalog.dart';
import 'package:bluff/ui/art/cards.dart';
import 'package:bluff/ui/art/splat.dart';
import 'package:bluff/ui/theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Draws every piece of art in every state, so a broken path fails here and
/// not on someone's phone. Set GALLERY=file.png to look at the result.
void main() {
  testWidgets('all the art draws', (tester) async {
    final out = Platform.environment['GALLERY'];
    if (out != null) {
      for (final f in ['Shrikhand-Regular', 'Khand-SemiBold', 'Hind-Regular']) {
        final loader = FontLoader(f.split('-').first)
          ..addFont(
            Future.value(
              ByteData.sublistView(
                File('assets/fonts/$f.ttf').readAsBytesSync(),
              ),
            ),
          );
        await loader.load();
      }
    }
    final key = GlobalKey();
    tester.view.physicalSize = const Size(1000, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: Tint.peacock,
            child: Column(
              children: [
                Row(
                  children: [
                    for (final b in backs)
                      Padding(
                        padding: const EdgeInsets.all(5),
                        child: CardBack(b.id, width: 84),
                      ),
                  ],
                ),
                Row(
                  children: [
                    for (final c in ['AS0', 'TH0', '7D0', 'QC0', '4H1'])
                      Padding(
                        padding: const EdgeInsets.all(5),
                        child: CardFace(c, width: 84),
                      ),
                  ],
                ),
                Wrap(
                  children: [
                    for (final t in Throwable.values)
                      CustomPaint(
                        size: const Size(130, 190),
                        painter: _Splat(t),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    if (out != null) {
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File(out).writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
  });
}

class _Splat extends CustomPainter {
  const _Splat(this.item);
  final Throwable item;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(65, 60);
    paintSplat(canvas, item, 100, 3, grow: 1, drip: 1);
  }

  @override
  bool shouldRepaint(_Splat old) => false;
}
