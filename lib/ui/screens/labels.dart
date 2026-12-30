import 'package:material_ui/material_ui.dart';

import '../../client/bluff.dart';
import '../../client/table_view.dart';
import '../../core/powers.dart';
import '../theme.dart';
import '../widgets.dart';

/// Names (and card counts) floating over the animals' heads.
class SeatLabels extends StatelessWidget {
  const SeatLabels({
    required this.view,
    this.onRemove,
    this.targeting = false,
    super.key,
  });
  final TableView view;
  final void Function(String id)? onRemove;

  /// Lights everyone up as something to aim at.
  final bool targeting;

  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context), stage = bluff.stage!;
    return LayoutBuilder(
      builder: (context, box) => ListenableBuilder(
        listenable: stage.frame,
        builder: (context, _) {
          final spots = <(SeatView, Offset)>[
            for (final s in view.seats)
              if (stage.headOnScreen(s.id, box.biggest) case final at?) (s, at),
          ];
          return AnimatedOpacity(
            opacity: stage.wide ? 1 : 0,
            duration: const Duration(milliseconds: 180),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final (s, at) in spots)
                  Positioned(
                    left: (at.dx - 60).clamp(-14.0, box.maxWidth - 106),
                    top: at.dy - 40,
                    width: 120,
                    child: Center(child: _label(s)),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _label(SeatView s) {
    final g = view.status == 'playing' ? view.game : null;
    final turn = view.turn == s.id;
    final gone = !s.bot && (!s.connected || s.away);
    final color = targeting
        ? Tint.ice
        : turn
        ? Tint.marigold
        : const Color(0xD91D1433);
    final ink = targeting || turn ? Tint.ink : Tint.paper;
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 3, 9, 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (s.premium)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Icon(
                Icons.workspace_premium_rounded,
                size: 14,
                color: turn ? Tint.ink : Tint.marigold,
              ),
            ),
          Flexible(
            child: Text(
              gone ? '${s.name} zzz' : s.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Lettering.label(15, ink),
            ),
          ),
          if (g != null && g.gagged(s.id))
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Icon(
                PowerUp.gag.icon,
                size: 15,
                color: ink,
                semanticLabel: 'zipped up',
              ),
            ),
          if (g != null) ...[
            const SizedBox(width: 6),
            Text(
              '${g.count(s.id)}',
              style: Lettering.label(17, ink, FontWeight.w700),
            ),
          ],
          if (onRemove != null)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onRemove!(s.id),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 5, 0, 5),
                child: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: ink,
                  semanticLabel: 'Remove ${s.name}',
                ),
              ),
            ),
        ],
      ),
    );
  }
}
