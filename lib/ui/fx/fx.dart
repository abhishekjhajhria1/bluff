import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// One animation on the overlay. [paint] gets `t` from 0 to 1 and must depend
/// on nothing else, so any frame can be drawn at any time.
abstract class Fx {
  Fx(this.duration, {this.delay = Duration.zero, this.onStart});

  final Duration duration;
  final Duration delay;

  /// Runs when the delay is over: the place for sounds.
  final void Function()? onStart;

  /// Something to do partway through, such as a tomato landing.
  final List<({double at, void Function() run})> cues = [];

  void paint(Canvas canvas, Size size, double t);

  Duration _began = Duration.zero;
  bool _started = false;
  int _cue = 0;
}

/// Holds the running effects. Add to it from anywhere in the table.
class FxStage extends ChangeNotifier {
  final List<Fx> _fx = [];
  final List<Fx> _incoming = [];
  void Function()? _wake;
  Duration _now = Duration.zero;

  bool get idle => _fx.isEmpty && _incoming.isEmpty;

  void add(Fx fx) {
    _incoming.add(fx);
    _wake?.call();
  }

  void clear() {
    _fx.clear();
    _incoming.clear();
    notifyListeners();
  }

  void _tick(Duration now) {
    _now = now;
    for (final fx in _incoming) {
      fx._began = now + fx.delay;
    }
    _fx.addAll(_incoming);
    _incoming.clear();
    // Cues may add more effects, which wait in _incoming until the next tick.
    for (final fx in _fx.toList()) {
      if (now < fx._began) continue;
      if (!fx._started) {
        fx._started = true;
        fx.onStart?.call();
      }
      final t = _progress(fx);
      while (fx._cue < fx.cues.length && t >= fx.cues[fx._cue].at) {
        fx.cues[fx._cue++].run();
      }
    }
    _fx.removeWhere((fx) => now >= fx._began + fx.duration);
    notifyListeners();
  }

  double _progress(Fx fx) =>
      ((_now - fx._began).inMicroseconds / fx.duration.inMicroseconds).clamp(
        0.0,
        1.0,
      );
}

/// Draws a [FxStage] over its child. Costs nothing while the stage is idle.
class FxLayer extends StatefulWidget {
  const FxLayer({required this.stage, required this.child, super.key});
  final FxStage stage;
  final Widget child;
  @override
  State<FxLayer> createState() => _FxLayerState();
}

class _FxLayerState extends State<FxLayer> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((elapsed) {
    widget.stage._tick(_base + elapsed);
    if (widget.stage.idle) {
      _base += elapsed;
      _ticker.stop();
    }
  });
  Duration _base = Duration.zero;

  @override
  void initState() {
    super.initState();
    widget.stage._wake = () {
      if (mounted && !_ticker.isActive) _ticker.start();
    };
    if (!widget.stage.idle) _ticker.start();
  }

  @override
  void dispose() {
    widget.stage._wake = null;
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(painter: _StagePainter(widget.stage)),
        ),
      ),
    ],
  );
}

class _StagePainter extends CustomPainter {
  _StagePainter(this.stage) : super(repaint: stage);
  final FxStage stage;
  @override
  void paint(Canvas canvas, Size size) {
    for (final fx in stage._fx) {
      if (!fx._started) continue;
      canvas.save();
      fx.paint(canvas, size, stage._progress(fx));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_StagePainter old) => old.stage != stage;
}

// ------------------------------------------------------------ shared helpers

Paint fill(Color c, [double opacity = 1]) =>
    Paint()..color = c.withValues(alpha: c.a * opacity.clamp(0, 1));

/// A point on an arc from [a] to [b] that peaks [height] above the straight
/// line.
Offset arc(Offset a, Offset b, double t, double height) =>
    Offset.lerp(a, b, t)! - Offset(0, sin(t * pi) * height);

/// Re-maps [t] so that it runs 0 to 1 between [from] and [to].
double span(double t, double from, double to) =>
    ((t - from) / (to - from)).clamp(0.0, 1.0);

/// Full until [from], then fades out by the end.
double fadeAfter(double t, double from) => 1 - span(t, from, 1);
