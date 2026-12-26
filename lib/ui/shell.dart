import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart' show SceneView;
import 'package:material_ui/material_ui.dart';

import '../client/bluff.dart';
import 'art/cards.dart';
import 'fx/fx.dart';
import 'screens/home.dart';
import 'screens/lobby.dart';
import 'screens/results.dart';
import 'screens/table.dart';
import 'theme.dart';
import 'widgets.dart';

class BluffApp extends StatelessWidget {
  const BluffApp(this.bluff, {super.key});
  final Bluff bluff;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Bluff',
    debugShowCheckedModeBanner: false,
    theme: bluffTheme(),
    // The 3D scene lives under the navigator, so it carries on while screens
    // and sheets come and go. Effects and messages go over everything.
    builder: (context, child) => BluffScope(
      bluff: bluff,
      child: Builder(
        builder: (context) {
          bluff.size = MediaQuery.sizeOf(context);
          return AnnotatedRegion(
            value: SystemUiOverlayStyle.light,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _Backdrop(bluff),
                FxLayer(stage: bluff.fx, child: child!),
                const _Notice(),
              ],
            ),
          );
        },
      ),
    ),
    home: const _Screens(),
  );
}

class _Backdrop extends StatelessWidget {
  const _Backdrop(this.bluff);
  final Bluff bluff;

  @override
  Widget build(BuildContext context) {
    final stage = bluff.stage;
    if (stage == null) return const _Sky();
    return RepaintBoundary(
      child: SceneView(
        stage.scene,
        cameraBuilder: (_) => stage.camera,
        onTick: (_, dt) => bluff.tick(dt),
        // Shaders compile behind the sky, not in the first seconds of play.
        warmUp: true,
        loadingBuilder: (_, _) => const _Sky(),
      ),
    );
  }
}

class _Sky extends StatelessWidget {
  const _Sky();
  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/models/sky.jpg',
    fit: BoxFit.cover,
    excludeFromSemantics: true,
  );
}

/// Shown while the animals take their seats.
class Splash extends StatelessWidget {
  const Splash({super.key});
  @override
  Widget build(BuildContext context) => const Directionality(
    textDirection: TextDirection.ltr,
    child: ColoredBox(
      color: Tint.ink,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _Sky(),
          Center(
            child: Padding(padding: EdgeInsets.all(24), child: GameTitle()),
          ),
        ],
      ),
    ),
  );
}

class _Screens extends StatelessWidget {
  const _Screens();

  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context), place = bluff.place;
    return PopScope(
      canPop: place == Place.home,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) confirmLeave(context);
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: false,
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          // The screen on its way out has no table to describe any more.
          layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
          child: KeyedSubtree(
            key: ValueKey(place),
            child: switch (place) {
              Place.home => const HomeScreen(),
              Place.lobby => const LobbyScreen(),
              Place.table => const TableScreen(),
              Place.results => const ResultsScreen(),
            },
          ),
        ),
      ),
    );
  }
}

/// One short message at a time, near the top where no button is.
class _Notice extends StatelessWidget {
  const _Notice();

  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context);
    final lost = bluff.session?.reconnecting ?? false;
    final text = lost ? 'Lost the Wi-Fi. Getting back in…' : bluff.notice;
    return IgnorePointer(
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 64, 20, 0),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: text == null
                  ? const SizedBox.shrink()
                  : Material(
                      key: ValueKey(text),
                      color: Tint.ink,
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Semantics(
                                liveRegion: true,
                                child: Text(text, style: Lettering.label(18)),
                              ),
                            ),
                            if (!lost)
                              for (final c in bluff.noticeCards)
                                Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: CardFace(c, width: 34),
                                ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
