/// The app store that sells the Support donations. The Play build uses
/// Google Play Billing (`store_backend_play.dart`); the F-Droid build, which
/// can't ship Play Billing, uses a stub that is never available
/// (`store_backend_none.dart`). `store_backend_select.dart` picks one, and
/// `scripts/fdroid_prepare.sh` switches it for F-Droid.
abstract class StoreBackend {
  /// Connects to the store. Returns whether it can sell anything. When it
  /// can, [onPurchased] runs for every completed purchase before the store
  /// is told the purchase is handled.
  Future<bool> start(Future<void> Function(String productId) onPurchased);

  /// The store's products among [ids], with localized prices.
  Future<List<StoreProduct>> query(Set<String> ids);

  /// Starts the store's purchase flow for [product] (a consumable).
  Future<void> buy(StoreProduct product);
}

class StoreProduct {
  final String id;

  /// Localized price as the store shows it, e.g. "1,00 €".
  final String price;

  /// The price as a number, tax included.
  final double rawPrice;

  const StoreProduct(
      {required this.id, required this.price, required this.rawPrice});
}
