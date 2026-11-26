import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:lauti/support/store_backend.dart';

/// Google Play Billing. The only file that imports `in_app_purchase`, so the
/// F-Droid build can drop the plugin (see `scripts/fdroid_prepare.sh`).
StoreBackend createStoreBackend() => _PlayStore();

class _PlayStore implements StoreBackend {
  final _details = <String, ProductDetails>{};

  @override
  Future<bool> start(
      Future<void> Function(String productId) onPurchased) async {
    final iap = InAppPurchase.instance;
    if (!await iap.isAvailable()) return false;
    iap.purchaseStream.listen((purchases) async {
      for (final purchase in purchases) {
        if (purchase.status == PurchaseStatus.purchased ||
            purchase.status == PurchaseStatus.restored) {
          await onPurchased(purchase.productID);
        }
        if (purchase.pendingCompletePurchase) {
          await iap.completePurchase(purchase);
        }
      }
    }, onError: (_) {});
    return true;
  }

  @override
  Future<List<StoreProduct>> query(Set<String> ids) async {
    final response = await InAppPurchase.instance.queryProductDetails(ids);
    for (final p in response.productDetails) {
      _details[p.id] = p;
    }
    return [
      for (final p in response.productDetails)
        StoreProduct(id: p.id, price: p.price, rawPrice: p.rawPrice),
    ];
  }

  @override
  Future<void> buy(StoreProduct product) async {
    final details = _details[product.id];
    if (details == null) return;
    await InAppPurchase.instance
        .buyConsumable(purchaseParam: PurchaseParam(productDetails: details));
  }
}
