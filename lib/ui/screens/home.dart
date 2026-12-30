import 'package:material_ui/material_ui.dart';

import '../../client/bluff.dart';
import '../../client/session.dart';
import '../../net/discovery.dart';
import '../../net/room_code.dart';
import '../../player/catalog.dart';
import '../sounds.dart';
import '../theme.dart';
import '../widgets.dart';
import 'house_ad.dart';
import 'shop.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context), p = bluff.profile;
    final wide = MediaQuery.sizeOf(context).width > 640;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(
          children: [
            Row(
              children: [
                Purse(onTap: () => openShop(context, tab: ShopTab.coins)),
                const Spacer(),
                if (!p.premium) ...[
                  Dot(
                    icon: Icons.workspace_premium_rounded,
                    label: 'Premium',
                    color: Tint.marigold,
                    ink: Tint.ink,
                    onTap: () => openShop(context, tab: ShopTab.premium),
                  ),
                  const SizedBox(width: 8),
                ],
                Dot(
                  icon: Icons.settings_rounded,
                  label: 'Settings',
                  onTap: () => openSheet(context, (_) => const _Settings()),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const GameTitle(),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: bluff.stage?.poke,
                child: bluff.stage == null
                    ? Center(child: Portrait(p.face, size: 190))
                    : const SizedBox.expand(),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 460 : 600),
              child: Column(
                children: [
                  _Tray(
                    children: [
                      _Shortcut(
                        Icons.today_rounded,
                        'Daily',
                        badge: p.dailyReady,
                        () => openSheet(context, (_) => const _Daily()),
                      ),
                      _Shortcut(
                        Icons.flag_rounded,
                        'Missions',
                        badge: p.missions.any(
                          (m) => !m.claimed && m.progress >= m.mission.goal,
                        ),
                        () => openSheet(context, (_) => const _Missions()),
                      ),
                      _Shortcut(
                        Icons.redeem_rounded,
                        'Boxes',
                        badge: p.boxes.values.any((n) => n > 0),
                        () => openShop(context, tab: ShopTab.boxes),
                      ),
                      _Shortcut(
                        Icons.storefront_rounded,
                        'Shop',
                        () => openShop(context),
                      ),
                      _Shortcut(
                        Icons.menu_book_rounded,
                        'Rules',
                        () => openSheet(context, (_) => const Rules()),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Slab(
                    label: 'Host a table',
                    icon: Icons.wifi_tethering_rounded,
                    onTap: bluff.busy
                        ? null
                        : () => _named(context, bluff.hostTable),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Slab(
                          label: 'Join',
                          icon: Icons.login_rounded,
                          color: Tint.marigold,
                          ink: Tint.ink,
                          onTap: () => _named(
                            context,
                            () => openSheet(context, (_) => const _Join()),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Slab(
                          label: 'Practice',
                          icon: Icons.smart_toy_rounded,
                          color: Tint.peacock,
                          onTap: bluff.busy
                              ? null
                              : () => _named(context, bluff.practise),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A name is asked for once, right before it's first needed.
  static Future<void> _named(
    BuildContext context,
    Future<void> Function() then,
  ) async {
    final p = Bluff.of(context).profile;
    if (p.name.isEmpty) {
      await openSheet<void>(context, (_) => const _Name());
      if (p.name.isEmpty) return;
    }
    await then();
  }
}

class _Tray extends StatelessWidget {
  const _Tray({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
    decoration: BoxDecoration(
      color: const Color(0xD91D1433),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(children: [for (final c in children) Expanded(child: c)]),
  );
}

class _Shortcut extends StatelessWidget {
  const _Shortcut(this.icon, this.label, this.onTap, {this.badge = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool badge;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        Bluff.of(context).sounds.play(Sfx.tap);
        onTap();
      },
      child: Column(
        children: [
          Dot(
            icon: icon,
            label: label,
            onTap: null,
            size: 44,
            badge: badge,
            color: const Color(0x33FFF0CC),
          ),
          const SizedBox(height: 3),
          Text(label, style: Lettering.label(15)),
        ],
      ),
    ),
  );
}

class _Name extends StatefulWidget {
  const _Name();
  @override
  State<_Name> createState() => _NameState();
}

class _NameState extends State<_Name> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    if (_name.text.trim().isEmpty) return;
    Bluff.of(context).profile.rename(_name.text);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SheetTitle(
        "What's your name?",
        line: 'It floats over your animal.',
      ),
      NameField(controller: _name, onDone: (_) => _save(), autofocus: true),
      const SizedBox(height: 14),
      Slab(label: 'Sit down', onTap: _save),
    ],
  );
}

class NameField extends StatelessWidget {
  const NameField({
    required this.controller,
    required this.onDone,
    this.autofocus = false,
    super.key,
  });
  final TextEditingController controller;
  final ValueChanged<String> onDone;
  final bool autofocus;
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autofocus: autofocus,
    maxLength: 14,
    textCapitalization: TextCapitalization.words,
    textInputAction: TextInputAction.done,
    onSubmitted: onDone,
    style: Lettering.label(24, Tint.ink),
    cursorColor: Tint.vermilion,
    decoration: fieldStyle('Your name'),
  );
}

InputDecoration fieldStyle(String label) => InputDecoration(
  hintText: label,
  hintStyle: Lettering.body(
    20,
    Tint.ink.withValues(alpha: .6),
  ).copyWith(letterSpacing: 0),
  counterText: '',
  filled: true,
  fillColor: Colors.white,
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide.none,
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: Tint.vermilion, width: 3),
  ),
);

class _Join extends StatefulWidget {
  const _Join();
  @override
  State<_Join> createState() => _JoinState();
}

class _JoinState extends State<_Join> {
  final _finder = TableFinder()..start();
  final _code = TextEditingController();
  String? _problem;
  bool _trying = false;

  @override
  void dispose() {
    _finder.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _join(Future<TableSession> Function() how) async {
    if (_trying) return;
    setState(() {
      _trying = true;
      _problem = null;
    });
    final problem = await Bluff.of(context).join(how);
    if (!mounted) return;
    if (problem == null) return Navigator.of(context).pop();
    setState(() {
      _trying = false;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = Bluff.of(context).profile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTitle('Join a table', line: 'Everyone on the same Wi-Fi.'),
        TextField(
          controller: _code,
          maxLength: RoomCode.length,
          textCapitalization: TextCapitalization.characters,
          autocorrect: false,
          enableSuggestions: false,
          textAlign: TextAlign.center,
          style: Lettering.label(
            38,
            Tint.ink,
            FontWeight.w700,
          ).copyWith(letterSpacing: 14),
          cursorColor: Tint.vermilion,
          decoration: fieldStyle('Room code'),
          onChanged: (_) => setState(() => _problem = null),
          onSubmitted: (v) => _join(() => TableSession.joinCode(p, v)),
        ),
        const SizedBox(height: 10),
        Slab(
          label: _trying ? 'Looking…' : 'Join with code',
          onTap:
              _trying ||
                  RoomCode.normalize(_code.text).length != RoomCode.length
              ? null
              : () => _join(() => TableSession.joinCode(p, _code.text)),
        ),
        if (_problem != null) ...[
          const SizedBox(height: 12),
          Text(_problem!, style: Lettering.body(15, Tint.vermilionDeep)),
        ],
        const SizedBox(height: 22),
        Text('Tables nearby', style: Lettering.label(20, Tint.ink)),
        const SizedBox(height: 8),
        ValueListenableBuilder(
          valueListenable: _finder,
          builder: (_, tables, _) => tables.isEmpty
              ? Text(
                  'None yet. They show up here by themselves. If yours '
                  "doesn't, type its code.",
                  style: Lettering.body(15, Tint.ink),
                )
              : Column(
                  children: [
                    for (final t in tables)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Slab(
                          label: "${t.host}'s table",
                          color: Tint.peacock,
                          icon: Icons.table_restaurant_rounded,
                          onTap: _trying
                              ? null
                              : () =>
                                    _join(() => TableSession.joinNearby(p, t)),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _Daily extends StatelessWidget {
  const _Daily();
  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context), p = bluff.profile;
    final day = p.dailyReady ? p.nextStreakDay : p.streak;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTitle(
          'Daily coins',
          line: 'Come back every day and the pile grows.',
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 1; i <= dailyCoins.length; i++)
              _Day(
                i,
                dailyCoins[i - 1] * (p.premium ? 2 : 1),
                box: i == dailyCoins.length,
                done: i < day || i == day && !p.dailyReady,
                now: p.dailyReady && i == day.clamp(1, dailyCoins.length),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Slab(
          label: p.dailyReady
              ? 'Take ${p.dailyAmount} coins${p.dailyBox ? ' and a box' : ''}'
              : 'Come back tomorrow',
          color: Tint.marigold,
          ink: Tint.ink,
          onTap: p.dailyReady
              ? () {
                  final box = p.dailyBox;
                  bluff.say(
                    '+${p.claimDaily()} coins${box ? ' and an Odd Box' : ''}',
                  );
                }
              : null,
        ),
        const SizedBox(height: 10),
        const AdCoins(),
      ],
    );
  }
}

class _Day extends StatelessWidget {
  const _Day(
    this.day,
    this.coins, {
    required this.box,
    required this.done,
    required this.now,
  });
  final int day;
  final int coins;
  final bool box;
  final bool done;
  final bool now;
  @override
  Widget build(BuildContext context) => Container(
    width: 74,
    padding: const EdgeInsets.symmetric(vertical: 9),
    decoration: BoxDecoration(
      color: now
          ? Tint.vermilion
          : done
          ? Tint.leaf
          : Tint.paperDim,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      children: [
        Text(
          'Day $day',
          style: Lettering.label(15, now || done ? Tint.paper : Tint.ink),
        ),
        const SizedBox(height: 4),
        if (done)
          const Icon(Icons.check_rounded, color: Tint.paper, size: 20)
        else
          FittedBox(
            child: Row(
              children: [
                Coins(coins, size: 18, color: now ? Tint.paper : Tint.ink),
                if (box) const BoxPicture(Box.odd, size: 22),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Trades an ad for coins, a few times a day.
class AdCoins extends StatelessWidget {
  const AdCoins({super.key});
  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context), left = bluff.profile.adsLeft;
    final pack = adPacks.first;
    return Slab(
      label: left > 0
          ? 'Watch an ad for ${pack.coins} coins'
          : 'No more ads today',
      sub: left > 0 ? '$left left today' : null,
      size: 20,
      icon: Icons.play_circle_fill_rounded,
      color: Tint.peacock,
      onTap: left > 0
          ? () async {
              if (await watchAd(context) && bluff.profile.adTowards(pack)) {
                bluff.say('+${pack.coins} coins');
              }
            }
          : null,
    );
  }
}

class _Missions extends StatelessWidget {
  const _Missions();
  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context), p = bluff.profile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTitle('Missions', line: 'Three new ones every day.'),
        for (final m in p.missions)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m.mission.title,
                        style: Lettering.label(20, Tint.ink),
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: m.progress / m.mission.goal,
                          minHeight: 11,
                          color: Tint.leaf,
                          backgroundColor: Tint.paperDim,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${m.progress} of ${m.mission.goal}',
                        style: Lettering.body(13, Tint.ink),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                SizedBox(
                  width: 104,
                  child: Slab(
                    height: 46,
                    size: 20,
                    label: m.claimed ? 'Done' : '+${m.mission.coins}',
                    color: Tint.marigold,
                    ink: Tint.ink,
                    onTap: !m.claimed && m.progress >= m.mission.goal
                        ? () => bluff.say('+${p.claimMission(m.index)} coins')
                        : null,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Settings extends StatefulWidget {
  const _Settings();
  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  TextEditingController? _name;

  @override
  void dispose() {
    _name?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context), p = bluff.profile;
    final name = _name ??= TextEditingController(text: p.name);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTitle('Settings'),
        NameField(controller: name, onDone: p.rename),
        const SizedBox(height: 10),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Sound', style: Lettering.label(20, Tint.ink)),
          value: p.sound,
          activeTrackColor: Tint.leaf,
          onChanged: p.setSound,
        ),
        const SizedBox(height: 6),
        Text(
          '${p.matches} matches · ${p.wins} won · ${p.caught} lies caught · '
          '${p.lies} lies told',
          style: Lettering.body(14, Tint.ink),
        ),
        const SizedBox(height: 14),
        Slab(
          label: 'Done',
          onTap: () {
            if (name.text.trim().isNotEmpty) p.rename(name.text);
            Navigator.of(context).pop();
          },
        ),
      ],
    );
  }
}

class Rules extends StatelessWidget {
  const Rules({super.key});

  static const _steps = [
    ('Empty your hand first', 'Everyone gets the same number of cards.'),
    (
      'Say what they are',
      'Put 1 to 4 cards face down and name them: "3 Kings". They can be '
          'anything.',
    ),
    (
      'Everyone adds the same',
      'The next player adds more Kings (or says they did), or passes.',
    ),
    (
      'Call BLUFF!',
      "Don't believe the last cards? Call it. If it was a lie, the liar takes "
          'the whole pile. If it was true, you do.',
    ),
    (
      'Everyone passed?',
      'The pile falls into the black hole and whoever played last names a new '
          'card.',
    ),
    (
      'Last call',
      'When someone plays their last cards, you get 8 seconds to call them. '
          'Nobody does, or they were honest? They win.',
    ),
    (
      'Use your powers',
      'Every match deals you a free power-up, and you can bring more. Your '
          'super charges as you lie, catch liars and pick up the pile.',
    ),
    (
      'Make a scene',
      'Tap an animal at any time to throw something at it. The smiley makes '
          'your own animal laugh, sweat or yawn, whether you mean it or not.',
    ),
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SheetTitle('How to play'),
      for (final (title, text) in _steps)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Lettering.label(21, Tint.vermilionDeep)),
              const SizedBox(height: 2),
              Text(text, style: Lettering.body(16, Tint.ink)),
            ],
          ),
        ),
      Slab(label: 'Got it', onTap: () => Navigator.of(context).pop()),
    ],
  );
}
