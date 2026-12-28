import 'package:material_ui/material_ui.dart';

import '../client/bluff.dart';
import '../core/powers.dart';
import '../core/throwables.dart';
import '../player/catalog.dart';
import 'art/cards.dart';
import 'sounds.dart';
import 'theme.dart';

/// A chunky button with a lip that it sinks into when pressed.
class Slab extends StatefulWidget {
  const Slab({
    required this.label,
    required this.onTap,
    this.color = Tint.vermilion,
    this.ink = Tint.paper,
    this.icon,
    this.sub,
    this.size = 24,
    this.height = 60,
    super.key,
  });
  final String label;
  final VoidCallback? onTap;
  final Color color;
  final Color ink;
  final IconData? icon;
  final String? sub;
  final double size;
  final double height;

  @override
  State<Slab> createState() => _SlabState();
}

class _SlabState extends State<Slab> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    final color = on ? widget.color : const Color(0xFF8E8496);
    final ink = on ? widget.ink : const Color(0xFFD9D2DD);
    final lip = Color.lerp(color, Tint.ink, .42)!;
    const depth = 5.0;
    void press(bool v) => setState(() => _down = v);
    return Semantics(
      button: true,
      enabled: on,
      label: widget.sub == null
          ? widget.label
          : '${widget.label}, ${widget.sub}',
      excludeSemantics: true,
      onTap: widget.onTap,
      child: GestureDetector(
        onTapDown: on ? (_) => press(true) : null,
        onTapCancel: on ? () => press(false) : null,
        onTapUp: on ? (_) => press(false) : null,
        onTap: on
            ? () {
                Bluff.of(context).sounds.play(Sfx.tap);
                buzz();
                widget.onTap!();
              }
            : null,
        child: SizedBox(
          height: widget.height + depth,
          child: Stack(
            children: [
              Positioned.fill(
                top: depth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: lip,
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
              AnimatedPositioned(
                duration: const Duration(milliseconds: 60),
                left: 0,
                right: 0,
                top: _down ? depth : 0,
                height: widget.height,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.icon != null) ...[
                            Icon(widget.icon, color: ink, size: widget.size),
                            const SizedBox(width: 8),
                          ],
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.label,
                                style: Lettering.label(
                                  widget.size,
                                  ink,
                                  FontWeight.w700,
                                ),
                              ),
                              if (widget.sub != null)
                                Text(
                                  widget.sub!,
                                  style: Lettering.body(12.5, ink),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A sheet of cream paper that things are written on.
class Paper extends StatelessWidget {
  const Paper({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color = Tint.paper,
    this.radius = 22,
    super.key,
  });
  final Widget child;
  final EdgeInsets padding;
  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: const [
        BoxShadow(
          color: Color(0x591D1433),
          blurRadius: 22,
          offset: Offset(0, 9),
        ),
      ],
    ),
    child: Padding(padding: padding, child: child),
  );
}

/// A dark round button that sits straight on the scene.
class Dot extends StatelessWidget {
  const Dot({
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = 46,
    this.color = const Color(0xD91D1433),
    this.ink = Tint.paper,
    this.badge = false,
    super.key,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double size;
  final Color color;
  final Color ink;
  final bool badge;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      onTap: onTap == null
          ? null
          : () {
              Bluff.of(context).sounds.play(Sfx.tap);
              onTap!();
            },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(icon, color: ink, size: size * .5),
          ),
          if (badge)
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: Tint.vermilion,
                  shape: BoxShape.circle,
                  border: Border.all(color: Tint.paper, width: 2),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class Coins extends StatelessWidget {
  const Coins(this.amount, {this.size = 22, this.color = Tint.ink, super.key});
  final int amount;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: size * .92,
        height: size * .92,
        decoration: BoxDecoration(
          color: Tint.marigold,
          shape: BoxShape.circle,
          border: Border.all(color: Tint.marigoldDeep, width: size * .13),
        ),
      ),
      SizedBox(width: size * .28),
      Text('$amount', style: Lettering.label(size, color, FontWeight.w700)),
    ],
  );
}

/// The player's balance. Counts up when coins arrive.
class Purse extends StatelessWidget {
  const Purse({this.onTap, super.key});

  /// Where to get more, if there's somewhere to go from here.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final coins = Container(
      height: 46,
      padding: EdgeInsets.fromLTRB(14, 0, onTap == null ? 14 : 8, 0),
      decoration: BoxDecoration(
        color: const Color(0xD91D1433),
        borderRadius: BorderRadius.circular(23),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder(
            tween: IntTween(end: Bluff.of(context).profile.coins),
            duration: const Duration(milliseconds: 700),
            builder: (_, n, _) => Coins(n, color: Tint.paper),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 8),
            const Icon(Icons.add_circle_rounded, color: Tint.marigold),
          ],
        ],
      ),
    );
    if (onTap == null) return coins;
    return Semantics(
      button: true,
      label: '${Bluff.of(context).profile.coins} coins. Get more',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () {
          Bluff.of(context).sounds.play(Sfx.tap);
          onTap!();
        },
        child: coins,
      ),
    );
  }
}

/// A photograph of an animal, as built for the 3D table.
class Portrait extends StatelessWidget {
  const Portrait(this.face, {this.size = 48, this.color, super.key});
  final String face;
  final double size;
  final Color? color;

  static const _behind = {
    'tiger': Color(0xFF8FC7B5),
    'elephant': Color(0xFFF3B8A0),
    'bear': Color(0xFFA9C8DE),
    'fox': Color(0xFF9FBFA0),
    'gorilla': Color(0xFFF2C76B),
    'panda': Color(0xFFE59AA8),
    'crocodile': Color(0xFFD7B4E0),
    'lion': Color(0xFF86A9D6),
  };

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .28),
    child: Container(
      width: size,
      height: size,
      color: color ?? _behind[face] ?? Tint.paperDim,
      child: Image.asset(
        'assets/portraits/$face.png',
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const Icon(Icons.pets, color: Tint.ink),
      ),
    ),
  );
}

class BoxPicture extends StatelessWidget {
  const BoxPicture(this.box, {this.size = 48, super.key});
  final Box box;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/portraits/${box.model}.png',
    width: size,
    height: size,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) =>
        Icon(Icons.redeem_rounded, color: Tint.vermilion, size: size * .8),
  );
}

/// Something out of a box.
class PrizePicture extends StatelessWidget {
  const PrizePicture(this.prize, {this.size = 60, super.key});
  final Prize prize;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: Center(
      child: switch (prize.kind) {
        PrizeKind.coins => Container(
          width: size * .8,
          height: size * .8,
          decoration: BoxDecoration(
            color: Tint.marigold,
            shape: BoxShape.circle,
            border: Border.all(color: Tint.marigoldDeep, width: size * .1),
          ),
        ),
        PrizeKind.ammo => ThrowableIcon(
          Throwable.values.byName(prize.id),
          size: size,
        ),
        PrizeKind.power => _disc(
          PowerUp.values.byName(prize.id).icon,
          PowerUp.values.byName(prize.id).color,
        ),
        PrizeKind.superPower => _disc(
          SuperPower.values.byName(prize.id).icon,
          Tint.vermilion,
        ),
        PrizeKind.look =>
          faces.any((f) => f.id == prize.id)
              ? Portrait(prize.id, size: size)
              : CardBack(prize.id, width: size * .68),
      },
    ),
  );

  Widget _disc(IconData icon, Color color) => Container(
    width: size * .88,
    height: size * .88,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    child: Icon(icon, color: Tint.paper, size: size * .48),
  );
}

class ThrowableIcon extends StatelessWidget {
  const ThrowableIcon(this.item, {this.size = 36, super.key});
  final Throwable item;
  final double size;
  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/portraits/${item.name}.png',
    width: size,
    height: size,
  );
}

extension PowerIcon on PowerUp {
  IconData get icon => switch (this) {
    PowerUp.peek => Icons.visibility_rounded,
    PowerUp.shield => Icons.beach_access_rounded,
    PowerUp.freeze => Icons.ac_unit_rounded,
    PowerUp.swap => Icons.swap_horiz_rounded,
    PowerUp.reverse => Icons.cached_rounded,
    PowerUp.trap => Icons.flag_rounded,
    PowerUp.gag => Icons.voice_over_off_rounded,
    PowerUp.dare => Icons.sports_mma_rounded,
    PowerUp.spy => Icons.blur_circular_rounded,
    PowerUp.hole => Icons.cyclone_rounded,
  };
  Color get color => switch (this) {
    PowerUp.peek => const Color(0xFF7A55D9),
    PowerUp.shield => const Color(0xFFC93F78),
    PowerUp.freeze => const Color(0xFF1F86B8),
    PowerUp.swap => const Color(0xFF23875A),
    PowerUp.reverse => const Color(0xFF0E7C86),
    PowerUp.trap => const Color(0xFFC62A20),
    PowerUp.gag => const Color(0xFFB2459B),
    PowerUp.dare => const Color(0xFFB4560A),
    PowerUp.spy => const Color(0xFF4F46C8),
    PowerUp.hole => const Color(0xFF5C6680),
  };
}

extension SuperIcon on SuperPower {
  IconData get icon => switch (this) {
    SuperPower.xray => Icons.flash_on_rounded,
    SuperPower.wildfire => Icons.local_fire_department_rounded,
    SuperPower.potato => Icons.outdoor_grill_rounded,
    SuperPower.mirror => Icons.flip_rounded,
    SuperPower.burp => Icons.bubble_chart_rounded,
    SuperPower.tornado => Icons.tornado_rounded,
  };
}

extension EmoteLook on Emote {
  IconData get icon => switch (this) {
    Emote.laugh => Icons.sentiment_very_satisfied_rounded,
    Emote.sweat => Icons.water_drop_rounded,
    Emote.wave => Icons.waving_hand_rounded,
    Emote.dance => Icons.music_note_rounded,
    Emote.cry => Icons.sentiment_very_dissatisfied_rounded,
    Emote.rage => Icons.whatshot_rounded,
    Emote.yawn => Icons.bedtime_rounded,
    Emote.kiss => Icons.favorite_rounded,
  };

  /// What goes in the speech bubble.
  String get line => switch (this) {
    Emote.laugh => 'Ha ha ha!',
    Emote.sweat => 'Gulp.',
    Emote.wave => 'Hello!',
    Emote.dance => 'Woo hoo!',
    Emote.cry => 'Waaah!',
    Emote.rage => 'Grrrr!',
    Emote.yawn => 'Yaaawn',
    Emote.kiss => 'Mwah!',
  };
}

/// Slides a paper sheet up over the scene.
Future<T?> openSheet<T>(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x661D1433),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: Tint.paper,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          // Always leaves some table showing above, to tap and close.
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .86,
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Not part of the scrolling, so it can be pulled down.
                  Container(
                    width: 44,
                    height: 5,
                    margin: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: Tint.ink.withValues(alpha: .25),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                      child: Builder(builder: builder),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

class SheetTitle extends StatelessWidget {
  const SheetTitle(this.text, {this.line, super.key});
  final String text;
  final String? line;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text, style: Lettering.shout(28, Tint.ink)),
        if (line != null) ...[
          const SizedBox(height: 6),
          Text(line!, style: Lettering.body(15, Tint.ink)),
        ],
      ],
    ),
  );
}

class GameTitle extends StatelessWidget {
  const GameTitle({super.key});
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Transform.rotate(
      angle: -.05,
      child: Semantics(
        header: true,
        label: 'Bluff',
        excludeSemantics: true,
        child: Stack(
          children: [
            for (final y in [9.0, 0.0])
              Transform.translate(
                offset: Offset(0, y),
                child: Text(
                  'Bluff',
                  style: Lettering.shout(104).copyWith(
                    foreground: Paint()
                      ..color = Tint.ink
                      ..style = PaintingStyle.stroke
                      ..strokeWidth = 17
                      ..strokeJoin = StrokeJoin.round,
                  ),
                ),
              ),
            Text('Bluff', style: Lettering.shout(104, Tint.marigold)),
          ],
        ),
      ),
    ),
  );
}
