import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../player/profile.dart';
import 'config.dart';

/// Sells Premium through the App Store or Google Play: one purchase, kept for
/// good, restored on new phones by the store itself.
class PremiumStore extends ChangeNotifier {
  PremiumStore(this.profile);

  final Profile profile;
  StreamSubscription<List<PurchaseDetails>>? _purchases;
  ProductDetails? _product;

  /// Localised price from the store, or null while Premium can't be bought.
  String? get price => _product?.price;
  bool busy = false;

  /// Something to tell the player about the last attempt.
  String? notice;

  static bool get supported => Platform.isAndroid || Platform.isIOS;

  Future<void> start() async {
    if (!supported) return;
    try {
      final store = InAppPurchase.instance;
      _purchases ??= store.purchaseStream.listen(
        _handle,
        onError: (Object _) => _finish('The store had a problem. Try again.'),
      );
      if (!await store.isAvailable()) return;
      final found = await store.queryProductDetails({
        MoneyConfig.premiumProduct,
      });
      _product = found.productDetails.firstOrNull;
      notifyListeners();
      // Google Play hands back what this account owns without asking anything.
      // On iOS a restore can prompt for a password, so it waits for the button.
      if (Platform.isAndroid) await store.restorePurchases();
    } catch (e) {
      debugPrint('Store did not start: $e');
    }
  }

  Future<void> buy() async {
    final product = _product;
    if (product == null || busy) return;
    busy = true;
    notice = null;
    notifyListeners();
    try {
      await InAppPurchase.instance.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
      );
    } catch (_) {
      _finish('The store had a problem. Try again.');
    }
  }

  Future<void> restore() async {
    if (!supported || busy) return;
    busy = true;
    notice = null;
    notifyListeners();
    try {
      await InAppPurchase.instance.restorePurchases();
      // Restored purchases arrive on the stream. Silence means there are none.
      await Future<void>.delayed(const Duration(seconds: 3));
      _finish(profile.premium ? 'Premium is on.' : 'No purchase to restore.');
    } catch (_) {
      _finish('The store had a problem. Try again.');
    }
  }

  Future<void> _handle(List<PurchaseDetails> purchases) async {
    for (final p in purchases) {
      if (p.productID == MoneyConfig.premiumProduct) {
        switch (p.status) {
          case PurchaseStatus.purchased || PurchaseStatus.restored:
            profile.setPremium(true);
            _finish('Premium is on. Thank you!');
          case PurchaseStatus.pending:
            _finish('Waiting for the store to confirm your payment.');
          case PurchaseStatus.canceled:
            _finish(null);
          case PurchaseStatus.error:
            _finish('The payment did not go through.');
        }
      }
      if (p.pendingCompletePurchase) {
        await InAppPurchase.instance.completePurchase(p);
      }
    }
  }

  void _finish(String? message) {
    busy = false;
    notice = message;
    notifyListeners();
  }

  @override
  void dispose() {
    _purchases?.cancel();
    super.dispose();
  }
}
