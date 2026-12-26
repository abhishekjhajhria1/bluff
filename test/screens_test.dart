import 'dart:convert';
import 'dart:io';

import 'package:bluff/client/bluff.dart';
import 'package:bluff/client/table_view.dart';
import 'package:bluff/core/cards.dart';
import 'package:bluff/core/throwables.dart';
import 'package:bluff/player/catalog.dart';
import 'package:bluff/player/profile.dart';
import 'package:bluff/stage/stage.dart';
import 'package:bluff/ui/art/cards.dart';
import 'package:bluff/ui/screens/results.dart';
import 'package:bluff/ui/shell.dart';
import 'package:bluff/ui/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Plays through the real screens without the 3D table, which is also what a
/// phone that can't draw it gets.
Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final f in ['Shrikhand-Regular', 'Khand-SemiBold', 'Hind-Regular']) {
    final font = FontLoader(f.split('-').first)
      ..addFont(
        Future.value(
          ByteData.sublistView(File('assets/fonts/$f.ttf').readAsBytesSync()),
        ),
      );
    await font.load();
  }

  late Bluff bluff;

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    String name = 'Asha',
    double text = 1,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final profile = Profile.from(
      jsonEncode({'name': name, 'sound': false}),
      save: (_) async {},
    );
    bluff = Bluff(profile: profile, stage: null);
    await tester.pumpWidget(BluffApp(bluff));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> close(WidgetTester tester) async {
    bluff.leave();
    await tester.pumpWidget(const SizedBox());
    // Closing waits on streams, which only finish outside the fake clock.
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(seconds: 3));
    }
  }

  /// Time for a sheet to slide in or out.
  Future<void> slide(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  /// Lets the bots play until [done].
  Future<void> until(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 6000 && !done(); i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(done(), isTrue);
  }

  // A small old phone, a tall one, and a tablet, with normal and large text.
  for (final (size, text) in const [
    (Size(320, 568), 1.0),
    (Size(390, 844), 1.0),
    (Size(390, 844), 1.3),
    (Size(820, 1180), 1.0),
  ]) {
    testWidgets('everything fits at $size, text x$text', (tester) async {
      await open(tester, size: size, text: text);
      for (final sheet in ['Daily', 'Missions', 'Rules', 'Join']) {
        await tester.tap(find.text(sheet));
        await slide(tester);
        expect(tester.takeException(), isNull, reason: sheet);
        expect(find.byType(SheetTitle), findsOneWidget, reason: sheet);
        await tester.tapAt(const Offset(8, 30));
        await slide(tester);
      }
      await tester.tap(find.text('Shop'));
      await slide(tester);
      for (final tab in ['Cards', 'Powers', 'Supers', 'Premium']) {
        await tester.tap(find.text(tab).first);
        await slide(tester);
        expect(tester.takeException(), isNull, reason: tab);
      }
      await tester.tapAt(const Offset(8, 30));
      await slide(tester);

      await tester.tap(find.text('Practice'));
      await until(tester, () => bluff.view?.myTurn ?? false);
      expect(tester.takeException(), isNull);
      await until(tester, () => bluff.place == Place.results);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ResultsScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  testWidgets('a newcomer is asked their name once', (tester) async {
    await open(tester, name: '');
    await tester.tap(find.text('Practice'));
    await tester.pump(const Duration(seconds: 1));
    expect(bluff.session, isNull);
    await slide(tester);
    await tester.enterText(find.byType(EditableText), '  Ravi ');
    await tester.tap(find.text('Sit down'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(bluff.profile.name, 'Ravi');
    expect(bluff.place, Place.table);
    await close(tester);
  });

  testWidgets('cards can be played as something they are not', (tester) async {
    await open(tester);
    await tester.tap(find.text('Practice'));
    await until(tester, () => bluff.view?.myTurn ?? false);
    final before = bluff.view!.game!;
    final round = before.rank;
    final card = before.me.cards.firstWhere((c) => rankOf(c) != round);
    await tester.tapAt(
      tester.getTopLeft(
            find.byWidgetPredicate((w) => w is CardFace && w.card == card),
          ) +
          const Offset(8, 20),
    );
    await tester.pump(const Duration(milliseconds: 300));
    var claim = round;
    if (round == null) {
      // Leading: name them as something else.
      claim = ranks.firstWhere((r) => r != rankOf(card));
      await tester.tap(find.bySemanticsLabel(rankName(claim, 2)).first);
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('as ${claimText(1, claim!)}'), findsOneWidget);
    await tester.tap(find.text('Play'));
    await tester.pump(const Duration(milliseconds: 100));
    final after = bluff.view!.game!;
    expect(after.me.cards, isNot(contains(card)));
    expect(after.lastPlay!.rank, claim);
    expect(after.lastPlay!.count, 1);
    await close(tester);
  });

  testWidgets('a reveal keeps its verdict until the cards turn over', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Practice'));
    await until(
      tester,
      () => (bluff.view?.canCall ?? false) && bluff.view!.game!.pile > 0,
    );
    final TableView before = bluff.view!;
    final pile = before.game!.pile;
    await tester.tap(find.text('BLUFF!'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(bluff.view!.game!.pile, 0);
    expect(bluff.shown!.game!.pile, pile);
    expect(bluff.shown!.game!.me.cards, before.game!.me.cards);
    expect(bluff.view!.myTurn, isFalse);
    final wait = Stage.pileMoves(before.game!.lastPlay!.count) + 0.4;
    await tester.pump(Duration(milliseconds: (wait * 1000).round()));
    expect(bluff.shown!.game!.pile, 0);
    await close(tester);
  });

  testWidgets('trying on an animal costs nothing', (tester) async {
    await open(tester);
    await tester.tap(find.text('Shop'));
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(find.text('Gorilla'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Gorilla'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(bluff.trying, 'gorilla');
    expect(bluff.profile.coins, startingCoins);
    await tester.tap(find.text('Gorilla'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(bluff.notice, contains('Not enough coins'));
    expect(bluff.profile.face, 'tiger');
    await tester.tapAt(const Offset(8, 30));
    await slide(tester);
    expect(bluff.trying, isNull);
    await tester.pump(const Duration(seconds: 5));
    await close(tester);
  });

  testWidgets('every animal and throwable has its picture', (tester) async {
    for (final n in [
      ...faces.map((f) => f.id),
      ...Throwable.values.map((t) => t.name),
    ]) {
      expect(File('assets/portraits/$n.png').existsSync(), isTrue, reason: n);
    }
    for (final f in faces) {
      expect(File('assets/models/${f.id}.glb').existsSync(), isTrue);
    }
  });
}
