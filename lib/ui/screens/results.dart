import 'package:material_ui/material_ui.dart';

import '../../client/bluff.dart';
import '../../player/catalog.dart';
import '../fx/table_fx.dart';
import '../sounds.dart';
import '../theme.dart';
import '../widgets.dart';
import 'house_ad.dart';

class ResultsScreen extends StatefulWidget {
  const ResultsScreen({super.key});
  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  bool _adDone = false;

  /// The ad break, if one is due, comes before the next match and never
  /// covers the result itself.
  Future<void> _then(VoidCallback go) async {
    final bluff = Bluff.of(context);
    if (!_adDone) {
      _adDone = true;
      await bluff.adBreak(() async {
        if (mounted) await showHouseAd(context, seconds: 5);
      });
    }
    go();
  }

  @override
  Widget build(BuildContext context) {
    final bluff = Bluff.of(context), t = bluff.view!;
    final rows = t.results!;
    final reward = bluff.reward;
    final total = reward == null ? 0 : reward.placeCoins + reward.bonus;
    final again = t.seats.length > 1;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(
          children: [
            const Align(alignment: Alignment.centerLeft, child: Purse()),
            const Spacer(),
            Flexible(
              flex: 8,
              child: Paper(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final r in rows)
                            Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: r.id == t.you
                                    ? Tint.marigold
                                    : Tint.paperDim,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 32,
                                    child: Text(
                                      '${r.place}',
                                      textAlign: TextAlign.center,
                                      style: Lettering.shout(22, Tint.ink),
                                    ),
                                  ),
                                  Portrait(r.face, size: 42),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          r.id == t.you ? 'You' : r.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Lettering.label(19, Tint.ink),
                                        ),
                                        Text(
                                          'caught ${r.caught} · '
                                          'got away with ${r.lies}',
                                          style: Lettering.body(13, Tint.ink),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    r.cards == 0 ? 'out!' : '${r.cards} left',
                                    style: Lettering.label(17, Tint.ink),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (reward != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              reward.botsOnly
                                  ? 'You earned (half, playing bots)'
                                  : 'You earned',
                              style: Lettering.label(19, Tint.ink),
                            ),
                          ),
                          Coins(bluff.doubled ? total * 2 : total, size: 24),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              reward.box
                                  ? 'And a free Odd Box. Open it from home.'
                                  : 'Free Odd Box in '
                                        '${bluff.profile.matchesToBox} more '
                                        'match${bluff.profile.matchesToBox == 1 ? '' : 'es'}',
                              style: Lettering.label(17, Tint.ink),
                            ),
                          ),
                          BoxPicture(Box.odd, size: reward.box ? 46 : 28),
                        ],
                      ),
                      if (!bluff.doubled && bluff.profile.adsLeft > 0) ...[
                        const SizedBox(height: 10),
                        Slab(
                          label: 'Watch an ad to double it',
                          icon: Icons.play_circle_fill_rounded,
                          size: 20,
                          height: 50,
                          color: Tint.marigold,
                          ink: Tint.ink,
                          onTap: () async {
                            if (!await watchAd(context) || bluff.doubled) {
                              return;
                            }
                            if (!bluff.profile.adWatched(total)) return;
                            bluff
                              ..doubled = true
                              ..sounds.play(Sfx.coin)
                              ..fx.add(
                                CoinsFx(
                                  Offset(
                                    bluff.size.width / 2,
                                    bluff.size.height * .75,
                                  ),
                                  const Offset(60, 60),
                                ),
                              );
                            _adDone = true;
                            bluff.say('+$total coins');
                          },
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (t.hosting)
              Row(
                children: [
                  Expanded(
                    child: Slab(
                      label: 'Lobby',
                      color: Tint.peacock,
                      onTap: () => _then(() => bluff.send({'t': 'lobby'})),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: Slab(
                      label: 'Rematch',
                      onTap: again
                          ? () => _then(() => bluff.send({'t': 'start'}))
                          : null,
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  Expanded(
                    child: Slab(
                      label: 'Leave',
                      color: Tint.peacock,
                      onTap: () => _then(bluff.leave),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: Paper(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        "Waiting for ${t.seat(t.host)?.name ?? 'the host'} "
                        'to deal again',
                        textAlign: TextAlign.center,
                        style: Lettering.label(18, Tint.ink),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
