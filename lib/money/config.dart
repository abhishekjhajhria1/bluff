import 'dart:io';

/// Fill these in before release. Everything here is a Google **test** ad unit:
/// it shows sample ads and earns nothing. Real IDs come from the AdMob
/// console. The AdMob *app* IDs live in the native projects:
/// `android/app/src/main/AndroidManifest.xml` and `ios/Runner/Info.plist`.
abstract final class MoneyConfig {
  static String get rewardedAdUnit => Platform.isIOS
      ? 'ca-app-pub-3940256099942544/1712485313'
      : 'ca-app-pub-3940256099942544/5224354917';

  static String get interstitialAdUnit => Platform.isIOS
      ? 'ca-app-pub-3940256099942544/4411468910'
      : 'ca-app-pub-3940256099942544/1033173712';

  /// Create a non-consumable product with this ID in App Store Connect and an
  /// in-app product with the same ID in Google Play Console. The price is set
  /// there.
  static const premiumProduct = 'bluff_premium';

  /// A full-screen ad follows every this many matches.
  static const matchesPerInterstitial = 2;
}
