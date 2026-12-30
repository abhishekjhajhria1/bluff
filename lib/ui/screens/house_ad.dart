import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../client/bluff.dart';
import '../theme.dart';
import '../widgets.dart';

/// Plays a rewarded ad, or the game's own when the ad network has none.
/// True once it was watched to the end.
Future<bool> watchAd(BuildContext context) async {
  final bluff = Bluff.of(context);
  if (bluff.busy) return false;
  final real = await bluff.ads.showRewarded();
  if (real != null) return real;
  if (!context.mounted) return false;
  return await showHouseAd(context, seconds: 10) ?? false;
}

Future<bool?> showHouseAd(BuildContext context, {required int seconds}) =>
    Navigator.of(context).push<bool>(
      PageRouteBuilder(
        pageBuilder: (_, _, _) => _HouseAd(seconds),
        transitionsBuilder: (_, a, _, child) =>
            FadeTransition(opacity: a, child: child),
      ),
    );

/// What fills an ad break when there is nobody else's ad to show.
class _HouseAd extends StatefulWidget {
  const _HouseAd(this.seconds);
  final int seconds;
  @override
  State<_HouseAd> createState() => _HouseAdState();
}

class _HouseAdState extends State<_HouseAd> {
  late int _left = widget.seconds;
  late final Timer _timer = Timer.periodic(const Duration(seconds: 1), (t) {
    setState(() => _left--);
    if (_left <= 0) t.cancel();
  });

  @override
  void initState() {
    super.initState();
    _timer.isActive;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _left <= 0,
    child: Scaffold(
      backgroundColor: Tint.vermilion,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Row(
                children: [
                  Text('A word from Bluff', style: Lettering.label(17)),
                  const Spacer(),
                  if (_left > 0)
                    Text('$_left', style: Lettering.label(26))
                  else
                    Dot(
                      icon: Icons.close_rounded,
                      label: 'Close',
                      onTap: () => Navigator.of(context).pop(true),
                    ),
                ],
              ),
              const Spacer(),
              const Portrait('lion', size: 210, color: Tint.marigold),
              const SizedBox(height: 28),
              Text(
                'The Lion King\nnever sees ads.',
                textAlign: TextAlign.center,
                style: Lettering.shout(36),
              ),
              const SizedBox(height: 14),
              Text(
                'Premium: no ad breaks, double daily coins, the Lion king, '
                'two card backs and a golden tomato to throw.',
                textAlign: TextAlign.center,
                style: Lettering.body(17),
              ),
              const Spacer(flex: 2),
              Text(
                _left > 0 ? 'Back in $_left…' : 'Thanks for waiting.',
                style: Lettering.body(15),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
