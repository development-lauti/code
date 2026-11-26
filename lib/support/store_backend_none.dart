import 'package:lauti/support/store_backend.dart';

/// No store: the F-Droid build, which links to a donation page instead.
StoreBackend createStoreBackend() => _NoStore();

class _NoStore implements StoreBackend {
  @override
  Future<bool> start(
          Future<void> Function(String productId) onPurchased) async =>
      false;

  @override
  Future<List<StoreProduct>> query(Set<String> ids) async => const [];

  @override
  Future<void> buy(StoreProduct product) async {}
}
