import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/stats/stats_service.dart';
import 'package:lauti/support/support_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/harness.dart';

const _key = 'support_last_one_time';

void main() {
  useLautiHarness();
  final service = SupportService.instance;
  setUp(service.resetForTest);
  tearDown(service.resetForTest);

  Future<void> givenDonationDaysAgo(int days) async {
    final at = DateTime.now().subtract(Duration(days: days));
    SharedPreferences.setMockInitialValues(
        {_key: at.millisecondsSinceEpoch});
  }

  group('Feature: thank-you after a donation', () {
    test('Scenario: new user has not donated → no thank-you', () async {
      await service.initialize();
      expect(service.showThankYou, isFalse);
    });

    test('Scenario: debug builds skip the store and report it available',
        () async {
      await service.initialize();
      expect(service.storeAvailable, isTrue);
      expect(service.products, isEmpty);
      expect(service.productFor(5), isNull);
      expect(service.productFor(3), isNull);
    });

    test('Scenario: donating → thank-you shown, persisted, stats updated, '
        'listeners fired', () async {
      await service.initialize();
      var changed = 0, donated = 0;
      service.onChange(() => changed++);
      service.onDonated(() => donated++);

      await service.buyDummy(5);
      await Future<void>.delayed(Duration.zero);

      expect(service.showThankYou, isTrue);
      expect(changed, 1);
      expect(donated, 1);
      expect(StatsService.instance.totalDonatedEuros, 5);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(_key), isNotNull);
    });

    test('Scenario: thank-you survives an app restart', () async {
      await service.initialize();
      await service.buyDummy(1);
      service.resetForTest();
      await service.initialize();
      expect(service.showThankYou, isTrue);
    });

    test('Scenario: donation 29 days ago → still thanked', () async {
      await givenDonationDaysAgo(29);
      await service.initialize();
      expect(service.showThankYou, isTrue);
    });

    test('Scenario: donation 31 days ago → thank-you cleared, user invited '
        'again', () async {
      await givenDonationDaysAgo(31);
      await service.initialize();
      expect(service.showThankYou, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(_key), isFalse);
    });

    test('Scenario: initialize is idempotent', () async {
      await service.initialize();
      await service.buyDummy(2);
      await service.initialize(); // must not reload/clear state
      expect(service.showThankYou, isTrue);
    });

    test('Scenario: onDonated(null) unregisters', () async {
      await service.initialize();
      var donated = 0;
      service.onDonated(() => donated++);
      service.onDonated(null);
      await service.buyDummy(1);
      expect(donated, 0);
    });
  });
}
