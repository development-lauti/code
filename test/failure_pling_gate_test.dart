import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/lauti_audio.dart';

void main() {
  group('Feature: one pling per run of unplayable items', () {
    test('Scenario: the first failure plings', () {
      expect(FailurePlingGate().tryConsume(), isTrue);
    });

    test('Scenario: further failures stay silent until something plays', () {
      final gate = FailurePlingGate();
      gate.tryConsume();

      expect(gate.tryConsume(), isFalse);
      expect(gate.tryConsume(), isFalse);
    });

    test('Scenario: a failure after a successful play plings again', () {
      final gate = FailurePlingGate();
      gate.tryConsume();
      gate.rearm();

      expect(gate.tryConsume(), isTrue);
      expect(gate.tryConsume(), isFalse);
    });
  });
}
