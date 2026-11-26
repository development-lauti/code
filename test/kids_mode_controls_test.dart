import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/sync/set_snapshot.dart';

void main() {
  group('Feature: Kids Mode controls are stored compatibly', () {
    test('Scenario: the database keeps 0/1 of the old checkbox and adds 2',
        () {
      expect(KidsModeControls.none.dbValue, 0);
      expect(KidsModeControls.buttons.dbValue, 1);
      expect(KidsModeControls.list.dbValue, 2);
      for (final v in KidsModeControls.values) {
        expect(KidsModeControls.fromDbValue(v.dbValue), v);
      }
      expect(KidsModeControls.fromDbValue(null), KidsModeControls.none);
      expect(KidsModeControls.fromDbValue(7), KidsModeControls.none);
    });

    test('Scenario: manifests from older versions only carry the boolean', () {
      expect(KidsModeControls.fromJson(null, true), KidsModeControls.buttons);
      expect(KidsModeControls.fromJson(null, false), KidsModeControls.none);
      expect(KidsModeControls.fromJson(null, null), KidsModeControls.none);
      expect(KidsModeControls.fromJson('list', true), KidsModeControls.list);
      expect(KidsModeControls.fromJson('bogus', true),
          KidsModeControls.buttons);
    });
  });

  group('Feature: coupled sets carry the Kids Mode controls', () {
    test('Scenario: the snapshot round-trips the choice and keeps the old flag',
        () {
      const snapshot = SetSnapshot(kidsModeControls: KidsModeControls.list);
      final json = snapshot.toJson();

      expect(json['isAudioControlEnabled'], isTrue,
          reason: 'older phones see audio buttons');
      expect(SetSnapshot.fromJson(json).kidsModeControls,
          KidsModeControls.list);
    });

    test(
        'Scenario: signatures of existing choices are unchanged, the list differs',
        () {
      String sig(KidsModeControls c) =>
          SetSnapshot(kidsModeControls: c).signature;
      expect(sig(KidsModeControls.none),
          isNot(sig(KidsModeControls.buttons)));
      expect(sig(KidsModeControls.list), isNot(sig(KidsModeControls.buttons)));
      expect(sig(KidsModeControls.none), _legacySignature(false));
      expect(sig(KidsModeControls.buttons), _legacySignature(true));
    });

    test('Scenario: switching to the list counts as a settings change', () {
      final diff = SetDiff.between(
          const SetSnapshot(kidsModeControls: KidsModeControls.buttons),
          const SetSnapshot(kidsModeControls: KidsModeControls.list));
      expect(diff.settingsChanged, isTrue);
    });
  });
}

/// The signature formula before the card list was added, for a set with no
/// cards and full volume.
String _legacySignature(bool audio) => crypto.sha256
    .convert(utf8.encode(['v1', 'audio=$audio', 'volume=1.0'].join('\n')))
    .toString();
