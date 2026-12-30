import 'package:material_ui/material_ui.dart';

import '../../client/bluff.dart';
import '../../core/powers.dart';
import '../../player/catalog.dart';
import '../../player/profile.dart';
import '../art/cards.dart';
import '../fx/table_fx.dart';
import '../sounds.dart';
import '../theme.dart';
import '../widgets.dart';
import 'home.dart';
import 'house_ad.dart';

enum ShopTab {
  animals('Animals'),
  cards('Cards'),
  powers('Powers'),
  supers('Supers'),
  boxes('Boxes'),
  coins('Coins'),
  premium('Premium');

  const ShopTab(this.title);
  final String title;
}

/// Opens the shop under the player's animal, which tries things on.
Future<void> openShop(
  BuildContext context, {
  ShopTab tab = ShopTab.animals,
}) async {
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
  final ShopTab tab;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return DefaultTabController(
      length: ShopTab.values.length,
      initialIndex: tab.index,
      child: SizedBox(
        height: height * .56,
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 16, bottom: 8),
                child: Builder(
                  builder: (context) =>
                      Purse(onTap: () => _go(context, ShopTab.coins)),
                ),
              ),
            ),
            Expanded(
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
                      tabs: [
                        for (final t in ShopTab.values) Tab(text: t.title),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          for (final t in ShopTab.values)
                            switch (t) {
                              ShopTab.animals => const _Looks(animals: true),
                              ShopTab.cards => const _Looks(animals: false),
                              ShopTab.powers => const _Powers(),
                              ShopTab.supers => const _Supers(),
                              ShopTab.boxes => const _Boxes(),
                              ShopTab.coins => const _CoinPacks(),
                              ShopTab.premium => const _Premium(),
                            },
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void _go(BuildContext context, ShopTab tab) =>
    DefaultTabController.of(context).animateTo(tab.index);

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
      _go(context, ShopTab.premium);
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

/// Mystery boxes, with everything that can be in them and how likely it is.
class _Boxes extends StatelessWidget {
  const _Boxes();

  @override
  Widget build(BuildContext context) {
    final p = Bluff.of(context).profile, n = p.matchesToBox;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        for (final box in Box.values) _BoxCard(box),
        Text(
          'Finish ${n == 1 ? '1 more match' : '$n more matches'} for a free '
          'Odd Box. Day 7 of the daily coins brings one too.',
          style: Lettering.label(18, Tint.ink),
        ),
        const SizedBox(height: 6),
        Text(
          'Each prize is drawn on its own with the chances above. When there '
          'is no look or super left for you to win, you get '
          '$nothingLeftCoins coins instead. Boxes are bought with coins or '
          'ads, never with money.',
          style: Lettering.body(14, Tint.ink),
        ),
      ],
    );
  }
}

class _BoxCard extends StatelessWidget {
  const _BoxCard(this.box);
  final Box box;

  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context), p = bluff.profile;
    final have = p.boxes[box] ?? 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(10, 10, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Row(
            children: [
              BoxPicture(box, size: 84),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(box.title, style: Lettering.label(23, Tint.ink)),
                    Text(
                      '${box.prizes} prizes · you have $have',
                      style: Lettering.body(14, Tint.ink),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 104,
                child: Column(
                  children: [
                    if (have > 0) ...[
                      Slab(
                        label: 'Open',
                        height: 44,
                        size: 21,
                        onTap: () {
                          Navigator.of(context).pop();
                          bluff.openBox(box);
                        },
                      ),
                      const SizedBox(height: 6),
                    ],
                    Slab(
                      label: '${box.price}',
                      icon: Icons.add_rounded,
                      height: 44,
                      size: 20,
                      color: Tint.marigold,
                      ink: Tint.ink,
                      onTap: () => _bought(bluff, p.buyBox(box)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final e in box.odds.entries)
            Padding(
              padding: const EdgeInsets.only(top: 5, left: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 46,
                    child: Text(
                      '${e.value}%',
                      style: Lettering.label(
                        18,
                        Tint.vermilionDeep,
                        FontWeight.w700,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      box.describe(e.key),
                      style: Lettering.body(15, Tint.ink),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Coins for sale, priced in ads.
class _CoinPacks extends StatelessWidget {
  const _CoinPacks();

  @override
  Widget build(BuildContext context) {
    final p = Bluff.of(context).profile;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        Text(
          'Paid for with ads, never with money',
          style: Lettering.label(21, Tint.ink),
        ),
        const SizedBox(height: 2),
        Text(
          'You start each ad yourself. Stop whenever you like: a half-paid '
          'pack waits for you. '
          '${p.adsLeft > 0 ? '${p.adsLeft} ads left today.' : 'No more ads today. Come back tomorrow.'}',
          style: Lettering.body(14.5, Tint.ink),
        ),
        const SizedBox(height: 14),
        for (final pack in adPacks) _PackRow(pack),
      ],
    );
  }
}

class _PackRow extends StatelessWidget {
  const _PackRow(this.pack);
  final AdPack pack;

  Future<void> _watch(BuildContext context) async {
    final bluff = Bluff.of(context), p = bluff.profile;
    if (!await watchAd(context)) return;
    if (!p.adTowards(pack)) {
      final left = pack.ads - p.watched(pack);
      return bluff.say(
        left == 1 ? 'One more ad to go.' : '$left more ads to go.',
      );
    }
    bluff.sounds.play(Sfx.coin);
    if (pack.box case final box?) {
      return bluff.say('The ${box.title} is yours. Open it under Boxes.');
    }
    bluff
      ..fx.add(
        CoinsFx(
          Offset(bluff.size.width / 2, bluff.size.height * .75),
          Offset(bluff.size.width - 70, bluff.size.height * .40),
        ),
      )
      ..say('+${pack.coins} coins');
  }

  @override
  Widget build(BuildContext context) {
    final p = Bluff.of(context).profile;
    final seen = p.watched(pack), box = pack.box;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 62,
            height: 62,
            child: box != null
                ? BoxPicture(box, size: 62)
                : _Heap(adPacks.indexOf(pack) + 1),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  box == null ? '${pack.coins} coins' : pack.title,
                  style: Lettering.label(23, Tint.ink),
                ),
                Text(
                  pack.ads == 1
                      ? 'for 1 ad'
                      : seen == 0
                      ? 'for ${pack.ads} ads'
                      : '$seen of ${pack.ads} ads watched',
                  style: Lettering.body(14.5, Tint.ink),
                ),
                if (pack.ads > 1)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Row(
                      children: [
                        for (var i = 0; i < pack.ads; i++)
                          Container(
                            width: 14,
                            height: 7,
                            margin: const EdgeInsets.only(right: 4),
                            decoration: BoxDecoration(
                              color: i < seen ? Tint.leaf : Tint.paperDim,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                      ],
                    ),
                  ),
                if (box != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    // What a random reward can be has to be clear before the
                    // ad that pays for it.
                    child: Text(
                      '${box.prizes} prizes, each '
                      '${[for (final e in box.odds.entries) '${e.value}% ${_short(e.key)}'].join(', ')}.',
                      style: Lettering.body(12.5, Tint.ink),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 104,
            child: Slab(
              label: 'Watch',
              sub: pack.ads == 1 ? null : 'ad ${seen + 1} of ${pack.ads}',
              icon: Icons.play_arrow_rounded,
              height: 48,
              size: 20,
              color: Tint.peacock,
              onTap: p.adsLeft > 0 ? () => _watch(context) : null,
            ),
          ),
        ],
      ),
    );
  }

  static String _short(PrizeKind kind) => switch (kind) {
    PrizeKind.ammo => 'free throws',
    PrizeKind.power => 'a power-up',
    PrizeKind.coins => 'coins',
    PrizeKind.look => 'a new look',
    PrizeKind.superPower => 'a new super',
  };
}

/// A pile of coins that grows with the pack.
class _Heap extends StatelessWidget {
  const _Heap(this.size);
  final int size;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      for (var row = 0; row < size; row++)
        for (var i = 0; i < size - row; i++)
          Positioned(
            left: 31 - 13 + (i - (size - row - 1) / 2) * 17,
            bottom: 8.0 + row * 12,
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: Tint.marigold,
                shape: BoxShape.circle,
                border: Border.all(color: Tint.marigoldDeep, width: 4),
              ),
            ),
          ),
    ],
  );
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
