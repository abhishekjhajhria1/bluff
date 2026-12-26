import 'package:material_ui/material_ui.dart';

import '../../client/bluff.dart';
import '../../client/table_view.dart';
import '../../core/table_host.dart';
import '../theme.dart';
import '../widgets.dart';
import 'labels.dart';

class LobbyScreen extends StatelessWidget {
  const LobbyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context), t = bluff.view!;
    final code = bluff.session?.code, host = t.hosting;
    final full = t.seats.length >= 8;
    return Stack(
      children: [
        if (bluff.stage != null)
          SeatLabels(
            view: t,
            onRemove: host ? (id) => bluff.send({'t': 'kick', 'id': id}) : null,
          ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Dot(
                      icon: Icons.arrow_back_rounded,
                      label: 'Leave the table',
                      onTap: bluff.leave,
                    ),
                    Expanded(
                      child: Center(
                        child: code == null
                            ? Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xD91D1433),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  host
                                      ? 'Practice table'
                                      : "${t.seat(t.host)?.name ?? 'The host'}'s table",
                                  style: Lettering.label(20),
                                ),
                              )
                            : _Code(code),
                      ),
                    ),
                    const SizedBox(width: 46),
                  ],
                ),
                const Spacer(),
                if (bluff.stage == null) _SeatList(t),
                const Spacer(flex: 2),
                Paper(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (host) ...[
                        _Choice(
                          'Cards each',
                          Settings.cardChoices,
                          t.settings.cardsEach,
                          (v) => bluff.send({'t': 'settings', 'cardsEach': v}),
                        ),
                        _Choice(
                          'Seconds a turn',
                          Settings.secondChoices,
                          t.settings.turnSeconds,
                          (v) =>
                              bluff.send({'t': 'settings', 'turnSeconds': v}),
                        ),
                        _Choice(
                          'Powers',
                          const [true, false],
                          t.settings.powers,
                          (v) => bluff.send({'t': 'settings', 'powers': v}),
                          name: (v) => v ? 'On' : 'Off',
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Slab(
                                label: full ? 'Full' : 'Add a bot',
                                size: 21,
                                color: Tint.peacock,
                                onTap: full
                                    ? null
                                    : () => bluff.send({'t': 'bot'}),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: Slab(
                                label: 'Deal the cards',
                                onTap: t.seats.length < 2
                                    ? null
                                    : () => bluff.send({'t': 'start'}),
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        Text(
                          t.status == 'playing' ? 'A match is on' : "You're in",
                          style: Lettering.shout(26, Tint.ink),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${t.settings.cardsEach} cards each, '
                          '${t.settings.turnSeconds} seconds a turn, powers '
                          '${t.settings.powers ? 'on' : 'off'}. '
                          "${t.seat(t.host)?.name ?? 'The host'} deals when "
                          "everyone's here.",
                          style: Lettering.body(16, Tint.ink),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Code extends StatelessWidget {
  const _Code(this.code);
  final String code;
  @override
  Widget build(BuildContext context) => Paper(
    radius: 18,
    padding: const EdgeInsets.fromLTRB(22, 9, 22, 8),
    child: Semantics(
      label: 'Room code ${code.split('').join(' ')}',
      excludeSemantics: true,
      child: Column(
        children: [
          Text('Room code', style: Lettering.label(15, Tint.ink)),
          Text(
            code,
            style: Lettering.label(
              44,
              Tint.vermilionDeep,
              FontWeight.w700,
            ).copyWith(letterSpacing: 9, height: 1),
          ),
        ],
      ),
    ),
  );
}

class _SeatList extends StatelessWidget {
  const _SeatList(this.view);
  final TableView view;
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 12,
    runSpacing: 12,
    children: [
      for (final s in view.seats)
        Column(
          children: [
            Portrait(s.face, size: 68),
            const SizedBox(height: 4),
            Text(s.name, style: Lettering.label(16)),
          ],
        ),
    ],
  );
}

class _Choice<T> extends StatelessWidget {
  const _Choice(this.label, this.options, this.value, this.onPick, {this.name});
  final String label;
  final List<T> options;
  final T value;
  final ValueChanged<T> onPick;
  final String Function(T)? name;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Expanded(child: Text(label, style: Lettering.label(19, Tint.ink))),
        for (final o in options)
          Semantics(
            button: true,
            selected: o == value,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onPick(o),
              child: Container(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 40),
                margin: const EdgeInsets.only(left: 6),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: o == value ? Tint.ink : Tint.paperDim,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  name?.call(o) ?? '$o',
                  style: Lettering.label(
                    19,
                    o == value ? Tint.paper : Tint.ink,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
