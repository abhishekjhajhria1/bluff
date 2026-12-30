import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../client/bluff.dart';
import '../../client/table_view.dart';
import '../../core/cards.dart';
import '../../core/powers.dart';
import '../../core/table_host.dart';
import '../../core/throwables.dart';
import '../art/cards.dart';
import '../sounds.dart';
import '../theme.dart';
import '../widgets.dart';
import 'home.dart';
import 'labels.dart';

/// Asks before walking out on a match.
Future<void> confirmLeave(BuildContext context) async {
  final bluff = Bluff.of(context), t = bluff.view;
  if (t?.status != 'playing') return bluff.leave();
  final others = t!.seats.any((s) => !s.bot && s.id != t.you);
  final go = await openSheet<bool>(
    context,
    (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle(
          'Leave the match?',
          line: t.hosting && others
              ? "You're hosting, so the table closes for everyone."
              : others
              ? 'A bot plays your cards. You can come back with the same code.'
              : "This match won't count.",
        ),
        Slab(label: 'Keep playing', onTap: () => Navigator.pop(context, false)),
        const SizedBox(height: 10),
        Slab(
          label: 'Leave',
          color: Tint.ink,
          onTap: () => Navigator.pop(context, true),
        ),
      ],
    ),
  );
  if (go == true) bluff.leave();
}

/// A power or super being looked at or aimed.
class _Tool {
  const _Tool.power(PowerUp this.power) : superPower = null;
  const _Tool.superPower(SuperPower this.superPower) : power = null;
  final PowerUp? power;
  final SuperPower? superPower;

  String get title => power?.title ?? superPower!.title;
  String get blurb => power?.blurb ?? superPower!.blurb;
  IconData get icon => power?.icon ?? superPower!.icon;
  Color get color => power?.color ?? Tint.vermilion;

  bool get aimed => power?.aimed ?? superPower == SuperPower.potato;

  /// Cards that must be picked first.
  (int, int) get cards => (power?.needsCard ?? false)
      ? (1, 1)
      : superPower == SuperPower.potato
      ? (1, 2)
      : (0, 0);
}

class TableScreen extends StatefulWidget {
  const TableScreen({super.key});
  @override
  State<TableScreen> createState() => _TableScreenState();
}

class _TableScreenState extends State<TableScreen> {
  final Set<CardId> _picked = {};
  String? _named;
  _Tool? _tool;
  _Drawer? _drawer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // So the drawer opens with its pictures already there.
    for (final t in Throwable.values) {
      precacheImage(
        AssetImage('assets/portraits/${t.name}.png'),
        context,
        onError: (_, _) {},
      );
    }
  }

  void _tapSeat(String id) {
    final tool = _tool;
    tool == null || !tool.aimed
        ? Bluff.of(context).throwAt(id)
        : _use(tool, target: id);
  }

  void _use(_Tool tool, {String? target}) {
    final bluff = Bluff.of(context), cards = _picked.toList();
    final (least, most) = tool.cards;
    if (most > 0 && (cards.length < least || cards.length > most)) {
      return bluff.say(
        most == 1 ? 'Pick one card first.' : 'Pick one or two cards first.',
      );
    }
    bluff.send(
      tool.power != null
          ? {
              't': 'power',
              'power': tool.power!.name,
              'target': target,
              'card': most > 0 ? cards.first : null,
            }
          : {
              't': 'super',
              'target': target,
              'cards': tool.aimed ? cards : const <String>[],
            },
    );
    setState(() {
      _tool = null;
      if (most > 0) {
        _picked.clear();
        _named = null;
      }
    });
  }

  void _pick(CardId card) {
    final bluff = Bluff.of(context);
    setState(() {
      if (_picked.remove(card)) {
        if (_picked.isEmpty) _named = null;
        return;
      }
      if (_picked.length == 4) {
        bluff.say('Four cards at most.');
        return;
      }
      _picked.add(card);
      _named ??= rankOf(card);
    });
    bluff.sounds.play(Sfx.tap, volume: .5);
    buzz();
  }

  void _play(GameView g) {
    Bluff.of(
      context,
    ).send({'t': 'play', 'cards': _picked.toList(), 'rank': g.rank ?? _named});
    setState(() {
      _picked.clear();
      _named = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context), t = bluff.view!;
    final shown = bluff.shown!, g = shown.game, stage = bluff.stage;
    if (g != null) _picked.removeWhere((c) => !g.me.cards.contains(c));
    final leading = t.myTurn && g?.rank == null && _picked.isNotEmpty;
    return LayoutBuilder(
      builder: (context, box) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) {
                final id = stage?.hit(d.localPosition, box.biggest);
                if (id != null) _tapSeat(id);
              },
            ),
          ),
          if (stage != null)
            Positioned.fill(
              child: IgnorePointer(
                child: SeatLabels(
                  view: shown,
                  targeting: _tool?.aimed ?? false,
                ),
              ),
            ),
          SafeArea(
            minimum: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  _Top(view: shown),
                  if (stage == null) ...[
                    const SizedBox(height: 14),
                    _FlatSeats(
                      view: shown,
                      aiming: _tool?.aimed ?? false,
                      onTap: _tapSeat,
                    ),
                    Expanded(
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: bluff.reveal != null
                              ? _FlatReveal(bluff.reveal!)
                              : _FlatPile(g?.pile ?? 0),
                        ),
                      ),
                    ),
                  ] else
                    const Spacer(),
                  if (g != null) ...[
                    _Prompt(view: t),
                    const SizedBox(height: 6),
                    if (_tool != null)
                      _ToolCard(
                        tool: _tool!,
                        onUse: () => _use(_tool!),
                        onClose: () => setState(() => _tool = null),
                      )
                    else if (_drawer == _Drawer.ammo)
                      _Ammo(onDone: () => setState(() => _drawer = null))
                    else if (_drawer == _Drawer.emotes)
                      _Emotes(onDone: () => setState(() => _drawer = null))
                    else if (leading)
                      _RankPicker(
                        named: _named,
                        onPick: (r) => setState(() => _named = r),
                      )
                    else
                      _Tools(
                        game: g,
                        onTool: (tool) => setState(() => _tool = tool),
                        onDrawer: (d) => setState(() => _drawer = d),
                      ),
                    const SizedBox(height: 6),
                    _Hand(
                      cards: t.dealing ? const [] : g.me.cards,
                      picked: _picked,
                      rank: g.rank,
                      onTap: _pick,
                    ),
                    const SizedBox(height: 8),
                    _actions(bluff, t, g),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actions(Bluff bluff, TableView t, GameView g) {
    if (t.me.away) {
      return Slab(
        label: "I'm back",
        sub: 'The table is playing for you',
        onTap: () => bluff.send({'t': 'back'}),
      );
    }
    final rank = g.rank ?? _named, n = _picked.length;
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: Slab(
            label: 'Pass',
            color: Tint.peacock,
            onTap: t.myTurn && g.lastPlay != null && !g.me.dared
                ? () => bluff.send({'t': 'pass'})
                : null,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 4,
          child: Slab(
            label: 'BLUFF!',
            size: 27,
            onTap: t.canCall
                ? () => bluff.send({'t': 'call', 'play': g.lastPlay!.id})
                : null,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 4,
          child: Slab(
            label: 'Play',
            sub: n == 0 || rank == null ? null : 'as ${claimText(n, rank)}',
            color: Tint.marigold,
            ink: Tint.ink,
            onTap: t.myTurn && n > 0 && rank != null ? () => _play(g) : null,
          ),
        ),
      ],
    );
  }
}

class _Top extends StatelessWidget {
  const _Top({required this.view});
  final TableView view;

  @override
  Widget build(BuildContext context) {
    final g = view.game, rank = g?.rank;
    return Row(
      children: [
        Dot(
          icon: Icons.close_rounded,
          label: 'Leave the match',
          onTap: () => confirmLeave(context),
        ),
        Expanded(
          child: Center(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: g == null
                  ? const SizedBox.shrink()
                  : Container(
                      key: ValueKey(
                        '$rank ${g.pile} ${g.trapped} ${g.clockwise}',
                      ),
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      decoration: BoxDecoration(
                        color: const Color(0xD91D1433),
                        borderRadius: BorderRadius.circular(23),
                      ),
                      child: Center(
                        widthFactor: 1,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            children: [
                              Icon(
                                g.clockwise
                                    ? Icons.rotate_right_rounded
                                    : Icons.rotate_left_rounded,
                                size: 21,
                                color: g.clockwise ? Tint.paper : Tint.ice,
                                semanticLabel: g.clockwise
                                    ? 'Play goes clockwise.'
                                    : 'Play goes anticlockwise.',
                              ),
                              const SizedBox(width: 8),
                              Text(
                                rank == null ? 'New round' : rankName(rank, 2),
                                style: Lettering.shout(
                                  21,
                                  rank == null ? Tint.paper : Tint.marigold,
                                ),
                              ),
                              if (g.pile > 0) ...[
                                const SizedBox(width: 12),
                                Text(
                                  '${g.pile} in the pile',
                                  style: Lettering.label(17),
                                ),
                              ],
                              if (g.trapped) ...[
                                const SizedBox(width: 6),
                                Icon(
                                  PowerUp.trap.icon,
                                  size: 20,
                                  color: const Color(0xFFFF8A73),
                                  semanticLabel: 'Booby trapped',
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
        Dot(
          icon: Icons.question_mark_rounded,
          label: 'Rules',
          onTap: () => openSheet(context, (_) => const Rules()),
        ),
      ],
    );
  }
}

/// What's going on and how long is left.
class _Prompt extends StatefulWidget {
  const _Prompt({required this.view});
  final TableView view;
  @override
  State<_Prompt> createState() => _PromptState();
}

class _PromptState extends State<_Prompt> {
  late final Timer _timer;
  int _ticked = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 200), (_) => _beat());
  }

  void _beat() {
    final bluff = Bluff.of(context);
    final left = bluff.session?.clock?.seconds.ceil() ?? 99;
    if (widget.view.myTurn && left <= 5 && left > 0 && left != _ticked) {
      bluff.sounds.play(Sfx.tick);
    }
    _ticked = left;
    setState(() {});
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  (String, bool) get _words {
    final t = widget.view, g = t.game!, play = g.lastPlay;
    if (t.paused) return ("The host's phone is asleep. Hang on…", false);
    if (t.dealing) return ('Dealing…', false);
    if (t.reveal != null || t.status == 'results') return ('', false);
    if (t.myTurn) {
      if (g.me.dared && g.lastPlay != null) {
        return (
          'Double dared! No passing. ${rankName(g.rank!, 2)}, or so you say.',
          true,
        );
      }
      return g.rank == null
          ? ('You lead. Pick 1 to 4 cards and name them anything.', true)
          : ('Your turn. Add ${rankName(g.rank!, 2)}, or pretend to.', true);
    }
    if (play != null) {
      final claim = claimText(play.count, play.rank);
      if (play.by == t.you) {
        return (
          g.phase == 'lastCall'
              ? 'Your last cards! Will anyone call you?'
              : 'You said $claim. Keep a straight face.',
          false,
        );
      }
      if (g.phase == 'lastCall') {
        return ('${t.nameOf(play.by)} is out! $claim? Last chance.', true);
      }
      if (g.phase == 'claim') {
        final said = '${t.nameOf(play.by)} says $claim';
        return g.me.gagged
            ? ("$said, and you're zipped up.", false)
            : ('$said. True?', true);
      }
    }
    return ('${t.nameOf(g.turn)} is thinking…', false);
  }

  @override
  Widget build(BuildContext context) {
    final (words, hot) = _words;
    if (words.isEmpty) return const SizedBox(height: 40);
    final clock = Bluff.of(context).session?.clock;
    final seen = widget.view.game!.lastPlay?.seen ?? const [];
    final ink = hot ? Tint.ink : Tint.paper;
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: hot ? Tint.paper : const Color(0xD91D1433),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 7, 12, 5),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(words, style: Lettering.label(18.5, ink)),
                  ),
                ),
                for (final c in seen)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: CardFace(c, width: 24),
                  ),
                if (seen.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Icon(Icons.visibility_rounded, color: ink, size: 18),
                  ),
                if (widget.view.myTurn && clock != null)
                  Text(
                    ' ${clock.seconds.ceil()}',
                    style: Lettering.label(
                      21,
                      clock.seconds < 6 ? Tint.vermilion : ink,
                      FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: clock?.fraction ?? 0,
              child: Container(
                height: 4,
                color: hot ? Tint.vermilion : Tint.marigold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What can take the place of the tools for a moment.
enum _Drawer { ammo, emotes }

class _Tools extends StatelessWidget {
  const _Tools({
    required this.game,
    required this.onTool,
    required this.onDrawer,
  });
  final GameView game;
  final ValueChanged<_Tool> onTool;
  final ValueChanged<_Drawer> onDrawer;

  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context), me = game.me;
    final ready = me.charge >= fullCharge;
    // Only what can be used, with the free one of the match up front.
    final have = [
      for (final p in PowerUp.values)
        if (me.stock(p) > 0 || p == PowerUp.shield && me.shield) p,
    ];
    if (me.gift case final gift? when have.remove(gift)) have.insert(0, gift);
    final row = Row(
      children: [
        Semantics(
          button: true,
          label: 'Choose what to throw. Now: ${bluff.ammo.title}',
          child: GestureDetector(
            onTap: () {
              bluff.sounds.play(Sfx.tap);
              onDrawer(_Drawer.ammo);
            },
            child: Container(
              width: 52,
              height: 52,
              padding: const EdgeInsets.all(5),
              decoration: const BoxDecoration(
                color: Tint.paper,
                shape: BoxShape.circle,
              ),
              child: ThrowableIcon(bluff.ammo),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Dot(
          icon: Icons.add_reaction_rounded,
          label: 'Make a face',
          size: 52,
          onTap: () => onDrawer(_Drawer.emotes),
        ),
        const SizedBox(width: 4),
        if (!game.powersOn)
          const Spacer()
        else ...[
          Expanded(
            child: have.isEmpty
                ? Text(
                    'No power-ups left',
                    textAlign: TextAlign.center,
                    style: Lettering.label(16),
                  )
                : Align(
                    alignment: Alignment.centerRight,
                    child: SizedBox(
                      height: 56,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        shrinkWrap: true,
                        children: [
                          for (final p in have)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(6, 4, 0, 4),
                              child: _PowerDot(
                                power: p,
                                stock: me.usesLeft == 0 ? 0 : me.stock(p),
                                gift: me.gift == p,
                                armed: p == PowerUp.shield && me.shield,
                                onTap: () => me.usesLeft == 0
                                    ? bluff.say(
                                        'You used all $maxPowerUpsPerMatch '
                                        'power-ups this match.',
                                      )
                                    : me.stock(p) == 0
                                    ? bluff.say('${p.title} is ready.')
                                    : onTool(_Tool.power(p)),
                              ),
                            ),
                          const SizedBox(width: 6),
                        ],
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: 6),
          _SuperDot(
            power: me.superPower,
            charge: me.charge / fullCharge,
            armed: me.mirror,
            onTap: () => ready
                ? onTool(_Tool.superPower(me.superPower))
                : bluff.say(
                    '${me.superPower.title} is at ${me.charge}%. Catch lies or '
                    'get away with them to charge it.',
                  ),
          ),
        ],
      ],
    );
    // The buttons shrink a little on phones too narrow for all of them.
    return LayoutBuilder(
      builder: (context, box) => FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(width: max(box.maxWidth, 346), child: row),
      ),
    );
  }
}

class _PowerDot extends StatelessWidget {
  const _PowerDot({
    required this.power,
    required this.stock,
    required this.gift,
    required this.armed,
    required this.onTap,
  });
  final PowerUp power;
  final int stock;
  final bool gift;
  final bool armed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Opacity(
        opacity: stock > 0 || armed ? 1 : .55,
        child: Dot(
          icon: power.icon,
          label: '${power.title}, $stock left',
          color: armed ? Tint.leaf : power.color,
          size: 48,
          onTap: onTap,
        ),
      ),
      if (stock > 0)
        Positioned(
          right: -4,
          bottom: -3,
          child: IgnorePointer(
            child: Container(
              constraints: const BoxConstraints(minWidth: 20),
              height: 20,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: gift ? Tint.marigold : Tint.paper,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$stock',
                style: Lettering.label(15, Tint.ink, FontWeight.w700),
              ),
            ),
          ),
        ),
    ],
  );
}

class _SuperDot extends StatelessWidget {
  const _SuperDot({
    required this.power,
    required this.charge,
    required this.armed,
    required this.onTap,
  });
  final SuperPower power;
  final double charge;
  final bool armed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 60,
    height: 60,
    child: Stack(
      alignment: Alignment.center,
      children: [
        SizedBox(
          width: 58,
          height: 58,
          child: TweenAnimationBuilder(
            tween: Tween<double>(end: charge.clamp(0, 1)),
            duration: const Duration(milliseconds: 600),
            builder: (_, v, _) => CircularProgressIndicator(
              value: v,
              strokeWidth: 6,
              color: Tint.marigold,
              backgroundColor: const Color(0xD91D1433),
            ),
          ),
        ),
        Dot(
          icon: power.icon,
          label: '${power.title}, ${(charge * 100).round()}% charged',
          size: 46,
          color: armed
              ? Tint.leaf
              : charge >= 1
              ? Tint.vermilion
              : const Color(0xFF584D6B),
          onTap: onTap,
        ),
      ],
    ),
  );
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({
    required this.tool,
    required this.onUse,
    required this.onClose,
  });
  final _Tool tool;
  final VoidCallback onUse;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Paper(
    radius: 16,
    padding: const EdgeInsets.all(8),
    child: Row(
      children: [
        Dot(
          icon: tool.icon,
          label: tool.title,
          color: tool.color,
          size: 44,
          onTap: null,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tool.blurb, style: Lettering.body(14, Tint.ink)),
              if (tool.aimed || tool.cards.$2 > 0)
                Text(switch (tool.cards) {
                  (1, 1) when !tool.aimed => 'Pick a card, then press Use.',
                  (1, 1) => 'Pick a card, then tap a player.',
                  (1, 2) => 'Pick 1 or 2 cards, then tap a player.',
                  _ => 'Tap a player.',
                }, style: Lettering.label(17, Tint.vermilionDeep)),
            ],
          ),
        ),
        if (!tool.aimed) ...[
          const SizedBox(width: 8),
          SizedBox(
            width: 74,
            child: Slab(label: 'Use', height: 42, size: 20, onTap: onUse),
          ),
        ],
        IconButton(
          onPressed: onClose,
          tooltip: 'Not now',
          icon: const Icon(Icons.close_rounded, color: Tint.ink),
        ),
      ],
    ),
  );
}

/// Everything there is to throw, all in view.
class _Ammo extends StatelessWidget {
  const _Ammo({required this.onDone});
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context), p = bluff.profile;
    final items = [
      for (final t in Throwable.values)
        if (!t.premium || p.premium) t,
    ];
    return _DrawerPaper(
      title: 'Throw what?',
      onDone: onDone,
      cells: [
        for (final item in items)
          () {
            final free = p.pockets[item] ?? 0;
            final can = free > 0 || p.coins >= item.price;
            final cost = free > 0
                ? '$free free'
                : item.price == 0
                ? 'free'
                : '${item.price} coins';
            return Semantics(
              button: true,
              selected: bluff.ammo == item,
              label: '${item.title}, $cost',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  bluff
                    ..pickAmmo(item)
                    ..say('Now tap an animal.');
                  onDone();
                },
                child: Opacity(
                  opacity: can ? 1 : .45,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      children: [
                        ThrowableIcon(item, size: 38),
                        if (free > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            decoration: BoxDecoration(
                              color: Tint.leaf,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text('×$free', style: Lettering.label(14)),
                          )
                        else if (item.price == 0)
                          Text('free', style: Lettering.label(14, Tint.ink))
                        else
                          Coins(item.price, size: 14),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }(),
      ],
    );
  }
}

/// What the player's own animal can be made to do, meant or not.
class _Emotes extends StatelessWidget {
  const _Emotes({required this.onDone});
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context);
    return _DrawerPaper(
      title: 'Make a face. Nobody has to know if you mean it.',
      onDone: onDone,
      columns: 4,
      cells: [
        for (final e in Emote.values)
          Semantics(
            button: true,
            label: e.title,
            excludeSemantics: true,
            child: GestureDetector(
              onTap: () {
                bluff
                  ..sounds.play(Sfx.tap)
                  ..emote(e);
                onDone();
              },
              child: Container(
                height: 44,
                margin: const EdgeInsets.all(2),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: Tint.paperDim,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    children: [
                      Icon(e.icon, color: Tint.vermilionDeep, size: 22),
                      const SizedBox(width: 5),
                      Text(e.title, style: Lettering.label(18, Tint.ink)),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _DrawerPaper extends StatelessWidget {
  const _DrawerPaper({
    required this.title,
    required this.cells,
    required this.onDone,
    this.columns = 8,
  });
  final String title;
  final List<Widget> cells;
  final VoidCallback onDone;
  final int columns;

  @override
  Widget build(BuildContext context) => Paper(
    radius: 16,
    padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
    child: Column(
      children: [
        Row(
          children: [
            const SizedBox(width: 4),
            Expanded(child: Text(title, style: Lettering.label(17, Tint.ink))),
            IconButton(
              onPressed: onDone,
              tooltip: 'Not now',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close_rounded, color: Tint.ink),
            ),
          ],
        ),
        for (var i = 0; i < cells.length; i += columns)
          Row(
            children: [
              for (var k = i; k < i + columns; k++)
                Expanded(
                  child: k < cells.length ? cells[k] : const SizedBox.shrink(),
                ),
            ],
          ),
      ],
    ),
  );
}

class _RankPicker extends StatelessWidget {
  const _RankPicker({required this.named, required this.onPick});
  final String? named;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => Paper(
    radius: 16,
    padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
    child: Column(
      children: [
        Text('Say they are', style: Lettering.label(15, Tint.ink)),
        const SizedBox(height: 4),
        for (final row in [ranks.take(7), ranks.skip(7)])
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                for (final r in row)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: r == named,
                      label: rankName(r, 2),
                      excludeSemantics: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          buzz();
                          onPick(r);
                        },
                        child: Container(
                          height: 36,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: r == named ? Tint.vermilion : Tint.paperDim,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            rankLabel(r),
                            style: Lettering.label(
                              21,
                              r == named ? Tint.paper : Tint.ink,
                              FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// The player's own cards, overlapping in as many rows as they need.
class _Hand extends StatelessWidget {
  const _Hand({
    required this.cards,
    required this.picked,
    required this.rank,
    required this.onTap,
  });
  final List<CardId> cards;
  final Set<CardId> picked;
  final String? rank;
  final ValueChanged<CardId> onTap;

  static const _suitNames = {
    'S': 'spades',
    'H': 'hearts',
    'D': 'diamonds',
    'C': 'clubs',
  };

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final n = cards.length, width = min(box.maxWidth, 620.0);
      final w = n > 26 ? 50.0 : 60.0, h = w / cardAspect;
      const lift = 16.0, least = 26.0;
      final fits = ((width - w) / least).floor() + 1;
      final rows = max(1, min(3, (n / fits).ceil()));
      final each = (n / rows).ceil();
      final step = each < 2 ? 0.0 : min(w * .82, (width - w) / (each - 1));
      const rowStep = 44.0;
      return SizedBox(
        height: lift + h + rowStep * (rows - 1),
        width: box.maxWidth,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (var i = 0; i < n; i++)
              () {
                final row = i ~/ each, col = i % each;
                final inRow = row == rows - 1 ? n - each * row : each;
                final left =
                    (box.maxWidth - w - step * (inRow - 1)) / 2 + step * col;
                final card = cards[i], up = picked.contains(card);
                final match = rank != null && rankOf(card) == rank;
                return AnimatedPositioned(
                  key: ValueKey(card),
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  left: left,
                  top: rowStep * row + (up ? 0 : lift),
                  child: Semantics(
                    button: true,
                    selected: up,
                    label:
                        '${rankName(rankOf(card), 1)} of '
                        '${_suitNames[suitOf(card)]}',
                    child: GestureDetector(
                      onTap: () => onTap(card),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(w * .14),
                          boxShadow: [
                            BoxShadow(
                              color: up || match
                                  ? Tint.marigold
                                  : const Color(0x401D1433),
                              blurRadius: up || match ? 0 : 5,
                              spreadRadius: up ? 3 : (match ? 2 : 0),
                            ),
                          ],
                        ),
                        child: CardFace(card, width: w),
                      ),
                    ),
                  ),
                );
              }(),
          ],
        ),
      );
    },
  );
}

/// The table for phones that can't draw it in 3D.
class _FlatSeats extends StatelessWidget {
  const _FlatSeats({
    required this.view,
    required this.aiming,
    required this.onTap,
  });
  final TableView view;
  final bool aiming;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final g = view.game;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 12,
      runSpacing: 10,
      children: [
        for (final s in view.seats)
          if (s.id != view.you)
            GestureDetector(
              onTap: () => onTap(s.id),
              child: Column(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        width: 4,
                        color: aiming
                            ? Tint.ice
                            : view.turn == s.id
                            ? Tint.marigold
                            : Colors.transparent,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Portrait(s.face, size: 62),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xD91D1433),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${s.name}  ${g?.count(s.id) ?? 0}',
                          style: Lettering.label(16),
                        ),
                        if (g != null && g.gagged(s.id))
                          Padding(
                            padding: const EdgeInsets.only(left: 5),
                            child: Icon(
                              PowerUp.gag.icon,
                              size: 16,
                              color: Tint.paper,
                              semanticLabel: 'zipped up',
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

class _FlatReveal extends StatelessWidget {
  const _FlatReveal(this.call);
  final Json call;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (final c in (call['cards']! as List).cast<CardId>())
        Padding(
          padding: const EdgeInsets.all(4),
          child: CardFace(c, width: 70),
        ),
    ],
  );
}

class _FlatPile extends StatelessWidget {
  const _FlatPile(this.count);
  final int count;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 130,
    width: 170,
    child: Stack(
      alignment: Alignment.center,
      children: [
        for (var i = 0; i < min(count, 14); i++)
          Transform.translate(
            offset: Offset(sin(i * 7.3) * 26, cos(i * 4.1) * 16),
            child: Transform.rotate(
              angle: i * 2.4,
              child: const CardBack('sunburst', width: 62),
            ),
          ),
      ],
    ),
  );
}
