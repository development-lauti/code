import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:lauti/stats/stats_service.dart';
import 'package:lauti/support/store_backend.dart';
import 'package:lauti/support/store_backend_select.dart';
import 'package:shared_preferences/shared_preferences.dart';

// One-time (consumable) product IDs, created in Google Play Console.
// Note the naming is inconsistent (as created in the console) — €1/€2 have
// an underscore before the amount, €5/€10 don't.
class SupportService {
  static SupportService? _instance;
  static SupportService get instance => _instance ??= SupportService._();
  SupportService._();

  static const _keyLastOneTime = 'support_last_one_time';

  // Debug builds skip the store and record donations locally without payment.
  static const bool _useDummy = kDebugMode;

  static const _idsByAmount = {
    1: 'support_1eur',
    2: 'support_2eur',
    5: 'support5eur',
    10: 'support10eur',
  };

  static final _oneTimeIds = _idsByAmount.values.toSet();

  static final _amountByProductId = {
    for (final e in _idsByAmount.entries) e.value: e.key,
  };

  bool _initialized = false;
  bool _storeAvailable = false;
  DateTime? _lastOneTime;
  final StoreBackend _store = createStoreBackend();
  List<StoreProduct> _products = [];
  VoidCallback? _onChanged;
  VoidCallback? _onDonated;

  bool get storeAvailable => _storeAvailable;

  @visibleForTesting
  void resetForTest() {
    _initialized = false;
    _storeAvailable = false;
    _lastOneTime = null;
    _products = [];
    _onChanged = null;
    _onDonated = null;
  }

  bool get showThankYou {
    if (_lastOneTime == null) return false;
    return DateTime.now().difference(_lastOneTime!) < const Duration(days: 30);
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    await _loadState();

    if (_useDummy) {
      _storeAvailable = true;
      return;
    }

    if (!Platform.isAndroid && !Platform.isIOS) return;

    _storeAvailable = await _store.start(_handleSuccess);
    if (!_storeAvailable) return;
    _products = await _store.query(_oneTimeIds);
    _onChanged?.call();
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final lastMs = prefs.getInt(_keyLastOneTime);
    if (lastMs != null) {
      final last = DateTime.fromMillisecondsSinceEpoch(lastMs);
      if (DateTime.now().difference(last) < const Duration(days: 30)) {
        _lastOneTime = last;
      } else {
        // 30-day window passed — invite them to support again
        await prefs.remove(_keyLastOneTime);
      }
    }
  }

  Future<void> buy(StoreProduct product) => _store.buy(product);

  /// Debug-only stand-in for a real purchase: records [euros] without payment.
  Future<void> buyDummy(int euros) async {
    await _recordDonation(euros.toDouble());
    _onChanged?.call();
  }

  Future<void> _recordDonation(double? amount) async {
    final prefs = await SharedPreferences.getInstance();
    _lastOneTime = DateTime.now();
    await prefs.setInt(_keyLastOneTime, _lastOneTime!.millisecondsSinceEpoch);
    _onDonated?.call();
    if (amount != null) {
      unawaited(StatsService.instance.addDonation(amount));
    }
  }

  Future<void> _handleSuccess(String productId) async {
    if (!_oneTimeIds.contains(productId)) return;
    // Use the store's actual charged price (which may include tax on top of
    // the nominal tier amount) rather than the fixed per-tier amount, so
    // lifetime stats reflect what was really paid.
    final product = _products.where((p) => p.id == productId).firstOrNull;
    final amount =
        product?.rawPrice ?? _amountByProductId[productId]?.toDouble();
    await _recordDonation(amount);
    _onChanged?.call();
  }

  StoreProduct? productFor(int euros) {
    final id = _idsByAmount[euros];
    if (id == null) return null;
    return _products.where((p) => p.id == id).firstOrNull;
  }

  /// Products fetched from the store, sorted by their euro tier and carrying
  /// the store's own localized price string (e.g. "$1.99", "1,00 €").
  List<StoreProduct> get products {
    final sorted = [..._products];
    sorted.sort(
      (a, b) => (_amountByProductId[a.id] ?? 0)
          .compareTo(_amountByProductId[b.id] ?? 0),
    );
    return sorted;
  }

  int? amountFor(StoreProduct product) => _amountByProductId[product.id];

  void onChange(VoidCallback callback) => _onChanged = callback;

  /// Fired once whenever a donation has been recorded; pass null to unregister.
  void onDonated(VoidCallback? callback) => _onDonated = callback;
}
