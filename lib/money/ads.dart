import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'config.dart';

/// Loads and shows AdMob ads on phones. Everywhere it can't (no internet, no
/// ad available, desktop builds) it reports `null` or false, and the caller
/// falls back to a house ad.
class Ads {
  bool _started = false;
  RewardedAd? _rewarded;
  InterstitialAd? _interstitial;
  bool _loadingRewarded = false;
  bool _loadingInterstitial = false;
  int _matches = 0;

  static bool get supported => Platform.isAndroid || Platform.isIOS;

  /// Asks for ad consent where the law requires it, then starts loading.
  Future<void> start() async {
    if (!supported || _started) return;
    _started = true;
    try {
      await _askConsent();
      if (!await ConsentInformation.instance.canRequestAds()) {
        _started = false;
        return;
      }
      await MobileAds.instance.initialize();
      await MobileAds.instance.updateRequestConfiguration(
        RequestConfiguration(maxAdContentRating: MaxAdContentRating.pg),
      );
      _loadRewarded();
      _loadInterstitial();
    } catch (e) {
      debugPrint('Ads did not start: $e');
      _started = false;
    }
  }

  Future<void> _askConsent() {
    final done = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () => ConsentForm.loadAndShowConsentFormIfRequired((_) {
        if (!done.isCompleted) done.complete();
      }),
      (_) {
        if (!done.isCompleted) done.complete();
      },
    );
    return done.future;
  }

  void _loadRewarded() {
    if (_loadingRewarded || _rewarded != null) return;
    _loadingRewarded = true;
    RewardedAd.load(
      adUnitId: MoneyConfig.rewardedAdUnit,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _loadingRewarded = false;
          _rewarded = ad;
        },
        onAdFailedToLoad: (_) => _loadingRewarded = false,
      ),
    );
  }

  void _loadInterstitial() {
    if (_loadingInterstitial || _interstitial != null) return;
    _loadingInterstitial = true;
    InterstitialAd.load(
      adUnitId: MoneyConfig.interstitialAdUnit,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _loadingInterstitial = false;
          _interstitial = ad;
        },
        onAdFailedToLoad: (_) => _loadingInterstitial = false,
      ),
    );
  }

  /// Shows a rewarded ad. True if watched to the end, false if skipped, null
  /// if there was no ad to show.
  Future<bool?> showRewarded() async {
    final ad = _rewarded;
    _rewarded = null;
    if (ad == null) {
      unawaited(start());
      if (_started) _loadRewarded();
      return null;
    }
    final done = Completer<bool?>();
    var earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _loadRewarded();
        if (!done.isCompleted) done.complete(earned);
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        _loadRewarded();
        if (!done.isCompleted) done.complete(null);
      },
    );
    await ad.show(onUserEarnedReward: (_, _) => earned = true);
    return done.future;
  }

  /// Whether the match that just ended should be followed by an ad.
  bool interstitialDue() =>
      ++_matches % MoneyConfig.matchesPerInterstitial == 0;

  /// Shows a full-screen ad and waits for it to close. False if there was
  /// none to show.
  Future<bool> showInterstitial() async {
    final ad = _interstitial;
    _interstitial = null;
    if (ad == null) {
      if (_started) _loadInterstitial();
      return false;
    }
    final done = Completer<bool>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _loadInterstitial();
        if (!done.isCompleted) done.complete(true);
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        _loadInterstitial();
        if (!done.isCompleted) done.complete(false);
      },
    );
    await ad.show();
    return done.future;
  }
}
