import 'package:material_ui/material_ui.dart';

import '../../client/bluff.dart';
import '../../core/powers.dart';
import '../../player/catalog.dart';
import '../../player/profile.dart';
import '../art/cards.dart';
import '../sounds.dart';
import '../theme.dart';
import '../widgets.dart';
import 'home.dart';

/// Opens the shop under the player's animal, which tries things on.
Future<void> openShop(BuildContext context, {int tab = 0}) async {
  final bluff = Bluff.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.transparent,
    builder: (_) => _Shop(tab),
  );
  bluff.tryOn(null);
}

class _Shop extends StatelessWidget {
  const _Shop(this.tab);
  final int tab;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return SizedBox(
      height: height * .56,
      child: Column(
        children: [
          const Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: EdgeInsets.only(right: 16, bottom: 8),
              child: Purse(),
            ),
          ),
          Expanded(
            child: DefaultTabController(
              length: 5,
              initialIndex: tab,
              child: Container(
                decoration: const BoxDecoration(
                  color: Tint.paper,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 6),
                    TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.center,
                      labelStyle: Lettering.label(19, Tint.ink),
                      labelColor: Tint.vermilionDeep,
                      unselectedLabelColor: Tint.ink,
                      indicatorColor: Tint.vermilion,
                      dividerColor: Tint.paperDim,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 12),
                      tabs: const [
                        Tab(text: 'Animals'),
                        Tab(text: 'Cards'),
                        Tab(text: 'Powers'),
                        Tab(text: 'Supers'),
                        Tab(text: 'Premium'),
                      ],
                    ),
                    const Expanded(
                      child: TabBarView(
                        children: [
                          _Looks(animals: true),
                          _Looks(animals: false),
                          _Powers(),
                          _Supers(),
                          _Premium(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void _bought(Bluff bluff, bool ok) {
  bluff.sounds.play(ok ? Sfx.coin : Sfx.tap);
  if (!ok) bluff.say('Not enough coins yet.');
}

class _Looks extends StatelessWidget {
  const _Looks({required this.animals});
  final bool animals;

  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context), p = bluff.profile;
    final kind = animals ? faces : backs;
    final worn = animals ? p.face : p.back;
    return GridView.extent(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      maxCrossAxisExtent: 124,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: .72,
      children: [
        for (final item in kind)
          _Item(
            title: item.title,
            picked: bluff.trying == item.id || worn == item.id,
            picture: animals
                ? Portrait(item.id, size: 84)
                : CardBack(item.id, width: 58),
            tag: worn == item.id
                ? const _Tag('On')
                : p.owns(kind, item.id)
                ? const _Tag('Wear', color: Tint.leaf)
                : item.premium
                ? const _Tag('Premium', color: Tint.marigold, ink: Tint.ink)
                : _Tag(null, coins: item.price),
            onTap: () => _pick(context, bluff, kind, item),
          ),
      ],
    );
  }

  void _pick(
    BuildContext context,
    Bluff bluff,
    List<LookItem> kind,
    LookItem item,
  ) {
    final p = bluff.profile;
    if (p.owns(kind, item.id)) {
      bluff.trying = null;
      p.wear(kind, item);
      bluff.sounds.play(Sfx.card);
    } else if (item.premium) {
      if (animals) bluff.tryOn(item.id);
      DefaultTabController.of(context).animateTo(4);
    } else if (animals && bluff.trying != item.id) {
      // First tap tries it on, the second buys it.
      bluff.tryOn(item.id);
      bluff.say('Tap again to buy the ${item.title.toLowerCase()}.');
    } else {
      final ok = p.wear(kind, item);
      if (ok) bluff.trying = null;
      _bought(bluff, ok);
    }
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.coins, this.color, this.ink = Tint.paper});
  final String? text;
  final int? coins;
  final Color? color;
  final Color ink;
  @override
  Widget build(BuildContext context) => coins != null
      ? Coins(coins!, size: 18)
      : Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            color: color ?? Tint.vermilion,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(text!, style: Lettering.label(15, ink)),
        );
}

class _Item extends StatelessWidget {
  const _Item({
    required this.title,
    required this.picture,
    required this.tag,
    required this.onTap,
    required this.picked,
  });
  final String title;
  final Widget picture;
  final Widget tag;
  final VoidCallback onTap;
  final bool picked;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: picked,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: picked ? Tint.vermilion : Colors.transparent,
            width: 3,
          ),
        ),
        child: FittedBox(
          child: Column(
            children: [
              SizedBox(height: 86, child: Center(child: picture)),
              const SizedBox(height: 6),
              Text(title, style: Lettering.label(17, Tint.ink)),
              const SizedBox(height: 4),
              tag,
            ],
          ),
        ),
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.color,
    required this.title,
    required this.text,
    required this.action,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String text;
  final Widget action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      children: [
        Dot(icon: icon, label: title, onTap: null, color: color, size: 50),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Lettering.label(20, Tint.ink)),
              Text(text, style: Lettering.body(14, Tint.ink)),
            ],
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(width: 96, child: action),
      ],
    ),
  );
}

class _Powers extends StatelessWidget {
  const _Powers();
  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context), p = bluff.profile;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
      children: [
        for (final power in PowerUp.values)
          _Row(
            icon: power.icon,
            color: power.color,
            title: '${power.title} · you have ${p.tray[power]}',
            text: power.blurb,
            action: Slab(
              label: '${power.price}',
              icon: Icons.add_rounded,
              height: 44,
              size: 20,
              color: Tint.marigold,
              ink: Tint.ink,
              onTap: () => _bought(bluff, p.buyPowerUp(power)),
            ),
          ),
        Text(
          'Up to $maxPowerUpsPerMatch a match, and every match deals you one '
          'free.',
          style: Lettering.body(14, Tint.ink),
        ),
        const SizedBox(height: 14),
        const AdCoins(),
      ],
    );
  }
}

class _Supers extends StatelessWidget {
  const _Supers();
  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context), p = bluff.profile;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
      children: [
        Text(
          'You bring one super to the table. It charges when you catch lies, '
          'get away with them, or take the pile.',
          style: Lettering.body(15, Tint.ink),
        ),
        const SizedBox(height: 16),
        for (final s in SuperPower.values)
          _Row(
            icon: s.icon,
            color: Tint.vermilion,
            title: s.title,
            text: s.blurb,
            action: Slab(
              label: p.superPower == s
                  ? 'On'
                  : p.ownsSuper(s)
                  ? 'Use'
                  : '${s.price}',
              icon: p.ownsSuper(s) ? null : Icons.lock_open_rounded,
              height: 44,
              size: 20,
              color: p.ownsSuper(s) ? Tint.leaf : Tint.marigold,
              ink: p.ownsSuper(s) ? Tint.paper : Tint.ink,
              onTap: p.superPower == s
                  ? null
                  : () => _bought(bluff, p.chooseSuper(s)),
            ),
          ),
      ],
    );
  }
}

class _Premium extends StatelessWidget {
  const _Premium();

  static const _perks = [
    (Icons.block_rounded, 'No ads between matches'),
    (Icons.savings_rounded, 'Double daily coins'),
    (Icons.pets_rounded, 'The Lion king'),
    (Icons.style_rounded, 'Gold leaf and Midnight card backs'),
    (Icons.sports_baseball_rounded, 'A golden tomato, free to throw'),
  ];

  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context);
    final Profile p = bluff.profile;
    return ListenableBuilder(
      listenable: bluff.store,
      builder: (context, _) {
        final store = bluff.store;
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
          children: [
            for (final (icon, text) in _perks)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Icon(icon, color: Tint.vermilionDeep, size: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(text, style: Lettering.label(20, Tint.ink)),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            Text(
              'Pay once, keep it. It never makes you luckier at the table.',
              style: Lettering.body(15, Tint.ink),
            ),
            const SizedBox(height: 16),
            Slab(
              label: p.premium
                  ? "You're Premium"
                  : store.price == null
                  ? 'Not on sale here yet'
                  : 'Get Premium · ${store.price}',
              color: Tint.marigold,
              ink: Tint.ink,
              onTap: p.premium || store.price == null || store.busy
                  ? null
                  : store.buy,
            ),
            if (!p.premium)
              TextButton(
                onPressed: store.busy ? null : store.restore,
                child: Text(
                  'Restore my purchase',
                  style: Lettering.label(17, Tint.ink),
                ),
              ),
            if (store.notice != null)
              Text(
                store.notice!,
                textAlign: TextAlign.center,
                style: Lettering.body(15, Tint.vermilionDeep),
              ),
          ],
        );
      },
    );
  }
}
