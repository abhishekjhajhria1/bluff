import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum Sfx {
  card,
  deal,
  whoosh,
  splat,
  thwack,
  splash,
  bluff,
  liar,
  honest,
  burn,
  freeze,
  power,
  turn,
  tick,
  coin,
  win,
  tap,
  squeak,
  slap,
  bees,
  thunder,
  fall,
  clang,
  warp,
  rattle,
  jackpot,
  gust,
  burp,
  zip,
  boing,
}

/// Short effects, mixed with whatever music the player already has on.
class Sounds {
  Sounds(this.enabled);

  final bool Function() enabled;
  final Map<Sfx, Future<AudioPool?>> _pools = {};

  static final _context = AudioContextConfig(
    focus: AudioContextConfigFocus.mixWithOthers,
    respectSilence: true,
  ).build();

  void play(Sfx sound, {double volume = 1}) {
    if (!enabled()) return;
    unawaited(_play(sound, volume));
  }

  Future<void> _play(Sfx sound, double volume) async {
    try {
      final pool = await (_pools[sound] ??= AudioPool.create(
        source: AssetSource('sfx/${sound.name}.wav'),
        maxPlayers: 4,
        audioContext: _context,
      ));
      await pool?.start(volume: volume);
    } catch (e) {
      // Sound is a nicety: a phone that can't play one should carry on.
      debugPrint('No sound for ${sound.name}: $e');
      _pools[sound] = Future.value();
    }
  }
}

void buzz({bool strong = false}) => unawaited(
  strong ? HapticFeedback.heavyImpact() : HapticFeedback.lightImpact(),
);
