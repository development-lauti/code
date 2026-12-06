import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_set_overview.dart';
import 'package:lauti/export_import/lauti_exporter.dart';
import 'package:lauti/lauti_tile.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'support/harness.dart';
import 'support/pump_app.dart';

/// Hands out a canned file instead of opening a native dialog.
class _FakeFilePicker extends FilePicker with MockPlatformInterfaceMixin {
  String? path;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    final p = path;
    if (p == null) return null;
    return FilePickerResult([
      PlatformFile(path: p, name: p.split('/').last, size: 0),
    ]);
  }
}

void main() {
  final h = useLautiHarness(password: true);
  late _FakeFilePicker picker;
  late Directory tmp;

  setUp(() {
    picker = _FakeFilePicker();
    FilePicker.platform = picker;
    tmp = Directory.systemTemp.createTempSync('lauti_overview');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => tmp.path);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'), null);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    tmp.deleteSync(recursive: true);
  });

  Future<void> real(WidgetTester tester, FutureOr<void> Function() body) async {
    await tester.runAsync(() async {
      await body();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
  }

  Future<Lauti> givenLauti(WidgetTester tester,
      {List<String> sets = const []}) async {
    late Lauti lauti;
    await real(tester, () async {
      lauti = Lauti();
      for (final id in sets) {
        lauti.setOverview.addSet(id);
      }
    });
    return lauti;
  }

  Future<Lauti> givenOverview(WidgetTester tester,
      {List<String> sets = const []}) async {
    final lauti = await givenLauti(tester, sets: sets);
    await pumpLauti(tester, LautiSetOverviewWidget(lauti: lauti));
    await real(tester, () {});
    await tester.pumpAndSettle();
    return lauti;
  }

  Future<void> openAddDialog(WidgetTester tester, Lauti lauti) async {
    lauti.setOverview.requestAddSet();
    await tester.pumpAndSettle();
  }

  group('Feature: set overview', () {
    testWidgets('Scenario: without sets an empty state explains it',
        (tester) async {
      await givenOverview(tester);

      expect(find.byType(LautiEmptyState), findsOneWidget);
      expect(find.byType(LautiSetOverviewItemWidget), findsNothing);
    });

    testWidgets('Scenario: each set is listed with its card count',
        (tester) async {
      final lauti = await givenLauti(tester, sets: ['Bedtime', 'Car']);
      await real(tester, () async {
        lauti.chooseSet('Bedtime');
        h.nfc.attachCard('card-1');
        await Future<void>.delayed(const Duration(milliseconds: 5));
        h.nfc.attachCard('card-2');
      });
      await pumpLauti(tester, LautiSetOverviewWidget(lauti: lauti));
      await real(tester, () {});
      await tester.pumpAndSettle();

      expect(find.byType(LautiSetOverviewItemWidget), findsNWidgets(2));
      // Each row opens its set, so each shows the chevron.
      expect(find.byType(RowChevron), findsNWidgets(2));
      expect(find.text('Bedtime'), findsOneWidget);
      expect(find.text('Car'), findsOneWidget);
      expect(find.text('2 cards'), findsOneWidget);
      expect(find.text('0 cards'), findsOneWidget);
      // No last-played time on the row.
      expect(find.text('never'), findsNothing);
      expect(find.byIcon(Icons.access_time), findsNothing);
    });
  });

  group('Feature: creating a set', () {
    testWidgets('Scenario: a new name is added and listed', (tester) async {
      final lauti = await givenOverview(tester);

      await openAddDialog(tester, lauti);
      await tester.enterText(find.byType(TextField), '  Bedtime ');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      await real(
          tester, () => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pumpAndSettle();

      expect(lauti.setOverview.sets.map((s) => s.setId), ['Bedtime']);
      expect(find.text('Bedtime'), findsOneWidget);
    });

    testWidgets('Scenario: Add stays disabled while the name is empty',
        (tester) async {
      final lauti = await givenOverview(tester);

      await openAddDialog(tester, lauti);

      final add = tester.widget<TextButton>(find.widgetWithText(TextButton, 'Add'));
      expect(add.onPressed, isNull);
    });

    testWidgets('Scenario: an existing name is refused', (tester) async {
      final lauti = await givenOverview(tester, sets: ['Bedtime']);

      await openAddDialog(tester, lauti);
      await tester.enterText(find.byType(TextField), 'Bedtime');
      await tester.pumpAndSettle();

      expect(find.textContaining('already exists'), findsOneWidget);
      final add = tester.widget<TextButton>(find.widgetWithText(TextButton, 'Add'));
      expect(add.onPressed, isNull);
    });

    testWidgets('Scenario: cancel adds nothing', (tester) async {
      final lauti = await givenOverview(tester);

      await openAddDialog(tester, lauti);
      await tester.enterText(find.byType(TextField), 'Bedtime');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(lauti.setOverview.sets, isEmpty);
      expect(find.byType(BottomSheet), findsNothing);
    });
  });

  group('Feature: deleting a set', () {
    Future<void> swipeDelete(WidgetTester tester) async {
      await tester.drag(find.byType(LautiSetOverviewItemWidget), const Offset(-200, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.delete));
      await tester.pumpAndSettle();
    }

    testWidgets('Scenario: Undo keeps the set', (tester) async {
      final lauti = await givenOverview(tester, sets: ['Bedtime']);

      await swipeDelete(tester);
      expect(find.byType(LautiSetOverviewItemWidget), findsNothing);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(find.byType(LautiSetOverviewItemWidget), findsOneWidget);
      expect(lauti.setOverview.sets, hasLength(1));
    });

    testWidgets('Scenario: without Undo the set is removed', (tester) async {
      final lauti = await givenOverview(tester, sets: ['Bedtime']);

      await swipeDelete(tester);
      await real(tester, () async {
        await tester.pump(const Duration(seconds: 3));
      });
      await tester.pumpAndSettle();

      expect(lauti.setOverview.sets, isEmpty);
      expect(find.byType(LautiEmptyState), findsOneWidget);
    });
  });

  group('Feature: importing a set', () {
    Future<String> givenExportFile(WidgetTester tester) async {
      late String path;
      await real(tester, () async {
        final lauti = Lauti();
        lauti.setOverview.addSet('Original');
        final set = lauti.getOrCreateSet('Original');
        lauti.chooseSet('Original');
        // Load first: load() would drop a scan not yet saved to the DB.
        await set.load();
        h.nfc.attachCard('card-1');
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final bytes = await LautiExporter.buildArchiveBytes(set);
        path = (File('${tmp.path}/export.lauti')..writeAsBytesSync(bytes)).path;
      });
      return path;
    }

    testWidgets('Scenario: cancelling the file picker does nothing',
        (tester) async {
      final lauti = await givenOverview(tester);
      picker.path = null;

      await real(tester, lauti.setOverview.requestImport);
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('Scenario: a file that is not a set shows an error',
        (tester) async {
      final lauti = await givenOverview(tester);
      picker.path = (File('${tmp.path}/junk.lauti')..writeAsStringSync('nope')).path;

      await real(tester, lauti.setOverview.requestImport);
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(lauti.setOverview.sets, isEmpty);
    });

    testWidgets('Scenario: a valid file is imported under the confirmed name',
        (tester) async {
      final file = await givenExportFile(tester);
      final lauti = await givenOverview(tester);
      picker.path = file;

      await real(tester, lauti.setOverview.requestImport);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Imported');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle(); // dialog pops, the import starts
      await real(tester, () async {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await tester.pumpAndSettle();

      expect(lauti.setOverview.sets.map((s) => s.setId), contains('Imported'));
      expect(find.text('Imported'), findsOneWidget);
      // The import leaves a short one-shot timer behind; unmount and let it fire.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 2));
    });

    testWidgets('Scenario: declining the import dialog imports nothing',
        (tester) async {
      final file = await givenExportFile(tester);
      final lauti = await givenOverview(tester);
      picker.path = file;

      await real(tester, lauti.setOverview.requestImport);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(lauti.setOverview.sets.map((s) => s.setId), ['Original']);
    });
  });

  group('Feature: set page', () {
    Future<Lauti> givenSetPage(WidgetTester tester) async {
      final lauti = await givenLauti(tester, sets: ['Bedtime']);
      await real(tester, () async {
        lauti.chooseSet('Bedtime');
        // Load first: load() would drop a scan not yet saved to the DB.
        await lauti.currentSet.load();
        h.nfc.attachCard('card-1');
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await pumpLauti(tester, LautiSetPageWidget(lauti: lauti));
      return lauti;
    }

    testWidgets('Scenario: shows the set name and its cards', (tester) async {
      await givenSetPage(tester);

      expect(find.text('Bedtime'), findsWidgets);
      expect(find.byType(LautiCardWidget), findsOneWidget);
      expect(find.text('Start Kids Mode'), findsOneWidget);
    });

    testWidgets('Scenario: the menu offers export and move to cards',
        (tester) async {
      await givenSetPage(tester);

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();

      expect(find.byType(ListTile), findsWidgets);
      expect(find.text('Move to Cards'), findsOneWidget);
    });

    testWidgets('Scenario: move to cards asks first and can be cancelled',
        (tester) async {
      final lauti = await givenSetPage(tester);

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move to Cards'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(lauti.getOrCreateSet('').cards, isEmpty);
    });

    testWidgets('Scenario: confirming copies the cards to the default set',
        (tester) async {
      final lauti = await givenSetPage(tester);
      var switched = false;
      lauti.setOverview.registerOnSwitchToCards(() => switched = true);

      // `onSelected` continues in the zone of the tap that opened the menu.
      await real(tester, () async {
        await tester.tap(find.byIcon(Icons.more_vert));
      });
      await tester.pumpAndSettle();
      // The follow-up continues in the zone of the tap on the menu entry.
      await real(tester, () async {
        await tester.tap(find.text('Move to Cards'));
      });
      await tester.pumpAndSettle();
      await real(tester, () {});
      await tester.pumpAndSettle();
      await real(tester, () async {
        await tester.tap(find.text('Confirm'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();

      expect(lauti.getOrCreateSet('').cards.map((c) => c.cardId), ['card-1']);
      expect(lauti.currentSet.setId, '');
      expect(switched, isTrue);
    });
  });
}
