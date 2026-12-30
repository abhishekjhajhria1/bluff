import 'package:material_ui/material_ui.dart';

import '../../client/bluff.dart';
import '../../core/powers.dart';
import '../../player/catalog.dart';
import '../theme.dart';
import '../widgets.dart';

/// A mystery box on the table, waiting to be tapped open.
class BoxScreen extends StatelessWidget {
  const BoxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context), box = bluff.opening!;
    final won = bluff.prizes, left = bluff.profile.boxes[box] ?? 0;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(
          children: [
            Row(
              children: [
                const Purse(),
                const Spacer(),
                Dot(
                  icon: Icons.close_rounded,
                  label: 'Close',
                  onTap: bluff.closeBox,
                ),
              ],
            ),
            Expanded(
              child: Semantics(
                button: won == null,
                label: won == null ? 'Tap the ${box.title} open' : null,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: bluff.tapBox,
                  child: bluff.stage == null
                      ? Center(child: _FlatBox(box, bluff.boxTaps))
                      : const SizedBox.expand(),
                ),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                child: won == null
                    ? _Hint(box: box, taps: bluff.boxTaps)
                    : _Won(box: box, prizes: won, left: left),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.box, required this.taps});
  final Box box;
  final int taps;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 40),
    padding: const EdgeInsets.fromLTRB(22, 10, 22, 12),
    decoration: BoxDecoration(
      color: const Color(0xD91D1433),
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      children: [
        Text(switch (taps) {
          0 => 'Tap the box',
          1 => 'Something moved',
          2 => 'Once more',
          _ => 'Stand back',
        }, style: Lettering.shout(26)),
        const SizedBox(height: 10),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < Bluff.tapsToOpen; i++)
              Container(
                width: 26,
                height: 8,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  color: i < taps ? Tint.marigold : const Color(0x55FFF0CC),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class _Won extends StatelessWidget {
  const _Won({required this.box, required this.prizes, required this.left});
  final Box box;
  final List<Prize> prizes;
  final int left;

  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Paper(
          padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, p) in prizes.indexed)
                Expanded(
                  child: TweenAnimationBuilder(
                    tween: Tween<double>(begin: 0, end: 1),
                    duration: Duration(milliseconds: 420 + i * 180),
                    curve: Interval(i * .25, 1, curve: Curves.easeOutBack),
                    builder: (_, v, child) =>
                        Transform.scale(scale: v, child: child),
                    child: _PrizeTile(p),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Slab(
                label: 'Done',
                color: Tint.peacock,
                onTap: bluff.closeBox,
              ),
            ),
            if (left > 0) ...[
              const SizedBox(width: 10),
              Expanded(
                child: Slab(
                  label: 'Open another',
                  sub: left == 1 ? '1 left' : '$left left',
                  onTap: () => bluff.openBox(box),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _PrizeTile extends StatelessWidget {
  const _PrizeTile(this.prize);
  final Prize prize;

  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          PrizePicture(prize, size: 64),
          const SizedBox(height: 6),
          Text(
            prize.title,
            textAlign: TextAlign.center,
            style: Lettering.label(19, Tint.ink),
          ),
          Text(
            switch (prize.kind) {
              PrizeKind.ammo => 'to throw for free',
              PrizeKind.power => 'power-up',
              PrizeKind.superPower => 'new super',
              PrizeKind.look => 'new look',
              PrizeKind.coins => 'in your purse',
            },
            textAlign: TextAlign.center,
            style: Lettering.body(13, Tint.ink),
          ),
          if (prize.rare) ...[
            const SizedBox(height: 6),
            Slab(
              label: prize.kind == PrizeKind.look ? 'Wear it' : 'Use it',
              height: 38,
              size: 19,
              color: Tint.marigold,
              ink: Tint.ink,
              onTap: () {
                bluff.closeBox();
                _putOn(bluff);
              },
            ),
          ],
        ],
      ),
    );
  }

  void _putOn(Bluff bluff) {
    final p = bluff.profile;
    if (prize.kind == PrizeKind.superPower) {
      p.chooseSuper(SuperPower.values.byName(prize.id));
      bluff.say('${prize.title} comes with you to the table.');
      return;
    }
    for (final kind in [faces, backs]) {
      for (final item in kind) {
        if (item.id == prize.id) p.wear(kind, item);
      }
    }
  }
}

/// The box for phones that can't draw the 3D one.
class _FlatBox extends StatelessWidget {
  const _FlatBox(this.box, this.taps);
  final Box box;
  final int taps;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    key: ValueKey(taps),
    tween: Tween<double>(begin: taps == 0 ? 0 : 1, end: 0),
    duration: const Duration(milliseconds: 420),
    builder: (_, v, child) => Transform.rotate(
      angle: .22 * v * (taps.isEven ? 1 : -1),
      child: Transform.scale(scale: 1 + .25 * v, child: child),
    ),
    child: taps < Bluff.tapsToOpen
        ? BoxPicture(box, size: 200)
        : const Icon(
            Icons.auto_awesome_rounded,
            color: Tint.marigold,
            size: 150,
          ),
  );
}
