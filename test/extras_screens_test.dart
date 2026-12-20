import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/theme_settings.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/datamodel/lauti_rss_sheet.dart';
import 'package:lauti/extras_password.dart';
import 'package:lauti/kiosk_util.dart';
import 'package:lauti/lauti_tile.dart';
import 'package:lauti/navidrome/navidrome_service.dart';
import 'package:lauti/navidrome/navidrome_settings_card.dart';
import 'package:lauti/pages/lauti_extras_page.dart';
import 'package:lauti/support/support_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/harness.dart';
import 'support/pump_app.dart';

http.Response _pingOk() => http.Response(
    jsonEncode({
      'subsonic-response': {'status': 'ok'}
    }),
    200,
    headers: {'content-type': 'application/json'});

const _feed = '<rss><channel><title>Moon Tales</title></channel></rss>';

void main() {
  final h = useLautiHarness(password: true);
  final service = NavidromeService.instance;

  /// Runs [body] with every `http.get` answered by [handler].
  Future<T> withServer<T>(Future<http.Response> Function(http.Request) handler,
          Future<T> Function() body) =>
      http.runWithClient(body, () => MockClient(handler));

  Future<void> real(WidgetTester tester, [int ms = 30]) =>
      tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));

  Future<Lauti> givenLauti(WidgetTester tester) async {
    late Lauti lauti;
    await tester.runAsync(() async {
      lauti = Lauti();
      await lauti.currentSet.load();
    });
    return lauti;
  }

  Future<void> givenServerConfigured() async {
    await service.load();
    await service.save('https://music.example.com/', 'alice', 'secret');
  }

  Future<void> givenNoServer() async {
    await service.load(); // prefs were reset by the harness
    await KioskModeSettings.initialize();
  }

  group('Feature: Extras page', () {
    testWidgets('Scenario: parent sees the Support and Settings sections',
        (tester) async {
      await givenNoServer();
      final lauti = await givenLauti(tester);
      await pumpLauti(tester, LautiExtrasPage(lauti: lauti));

      expect(find.byType(LautiSectionHeader), findsNWidgets(2));
      expect(find.text('SUPPORT'), findsOneWidget);
      expect(find.text('SETTINGS'), findsOneWidget);
      expect(find.byType(PasswordListTile), findsOneWidget);
      expect(find.byType(KioskModeListTile), findsOneWidget);
      expect(find.byType(MusicServerListTile), findsOneWidget);
      expect(find.text('Support Lauti'), findsOneWidget);
    });

    testWidgets('Scenario: Support button opens a sheet with the amounts',
        (tester) async {
      SupportService.instance.resetForTest();
      addTearDown(SupportService.instance.resetForTest);
      await givenNoServer();
      final lauti = await givenLauti(tester);
      await pumpLauti(tester, LautiExtrasPage(lauti: lauti));
      await real(tester);
      await tester.pump();

      await tester.tap(find.text('Support Lauti'));
      await tester.pumpAndSettle();

      expect(find.text('Support'), findsOneWidget); // sheet title
      for (final label in ['€1', '€2', '€5', '€10 ★']) {
        expect(find.widgetWithText(FloatingActionButton, label),
            findsOneWidget);
      }
    });

    testWidgets('Scenario: tapping an amount closes the sheet and thanks',
        (tester) async {
      SupportService.instance.resetForTest();
      addTearDown(SupportService.instance.resetForTest);
      await givenNoServer();
      final lauti = await givenLauti(tester);
      await pumpLauti(tester, LautiExtrasPage(lauti: lauti));
      await real(tester);
      await tester.pump();
      await tester.tap(find.text('Support Lauti'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FloatingActionButton, '€5'));
      await tester.pumpAndSettle();
      await real(tester);
      await tester.pump();

      expect(find.widgetWithText(FloatingActionButton, '€5'), findsNothing);
      expect(find.text('Thank you for your support!'), findsOneWidget);
      expect(SupportService.instance.showThankYou, isTrue);
    });

    testWidgets('Scenario: kiosk mode switch is off by default and persists',
        (tester) async {
      final kioskSwitch = find.descendant(
          of: find.byType(KioskModeListTile), matching: find.byType(Switch));
      await givenNoServer();
      final lauti = await givenLauti(tester);
      await pumpLauti(tester, LautiExtrasPage(lauti: lauti));
      expect(tester.widget<Switch>(kioskSwitch).value, isFalse);

      await tester.tap(kioskSwitch);
      await tester.pumpAndSettle();

      expect(tester.widget<Switch>(kioskSwitch).value, isTrue);
      expect(KioskModeSettings.isEnabled, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('kiosk_mode_enabled'), isTrue);
      await KioskModeSettings.setEnabled(false);
    });

    testWidgets('Scenario: dark mode switch toggles the theme and persists',
        (tester) async {
      await givenNoServer();
      final lauti = await givenLauti(tester);
      await pumpLauti(tester, LautiExtrasPage(lauti: lauti));
      final darkSwitch = find.descendant(
          of: find.byType(DarkModeListTile), matching: find.byType(Switch));
      expect(tester.widget<Switch>(darkSwitch).value, isFalse);

      await tester.tap(darkSwitch);
      await tester.pumpAndSettle();

      expect(tester.widget<Switch>(darkSwitch).value, isTrue);
      expect(ThemeSettings.mode.value, ThemeMode.dark);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('dark_mode_enabled'), isTrue);
      await ThemeSettings.setDark(false);
    });

    testWidgets('Scenario: unconfigured music server says so', (tester) async {
      await givenNoServer();
      final lauti = await givenLauti(tester);
      await pumpLauti(tester, LautiExtrasPage(lauti: lauti));

      expect(find.text('Music server'), findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(MusicServerListTile),
              matching: find.text(' Not configured')),
          findsOneWidget);
    });

    testWidgets('Scenario: reachable server shows hostname and a green check',
        (tester) async {
      await givenServerConfigured();
      final lauti = await givenLauti(tester);
      await withServer((_) async => _pingOk(), () async {
        await pumpLauti(tester, LautiExtrasPage(lauti: lauti));
      });

      expect(find.text(' music.example.com'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off), findsNothing);
    });

    testWidgets('Scenario: long hostname is cut before the chevron',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const host = 'a-very-long-music-server-name.my-home-network.example.com';
      await service.load();
      await service.save('https://$host/', 'alice', 'secret');
      final lauti = await givenLauti(tester);
      await withServer((_) async => _pingOk(), () async {
        await pumpLauti(tester, LautiExtrasPage(lauti: lauti));
      });

      expect(tester.takeException(), isNull);
      final name = tester.getRect(find.text(' $host'));
      final check = tester.getRect(find.byIcon(Icons.check_circle));
      final chevron = tester.getRect(find.descendant(
          of: find.byType(MusicServerListTile),
          matching: find.byType(RowChevron)));
      expect(name.right, lessThan(check.left));
      expect(check.right, lessThanOrEqualTo(chevron.left - kRowChevronGap));
    });

    testWidgets('Scenario: unreachable server shows a cloud-off icon',
        (tester) async {
      await givenServerConfigured();
      final lauti = await givenLauti(tester);
      await withServer((_) async => http.Response('nope', 500), () async {
        await pumpLauti(tester, LautiExtrasPage(lauti: lauti));
      });

      expect(find.text(' music.example.com'), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNothing);
    });

    testWidgets('Scenario: tapping the music server opens its settings',
        (tester) async {
      await givenNoServer();
      final lauti = await givenLauti(tester);
      await pumpLauti(tester, LautiExtrasPage(lauti: lauti));

      await tester.tap(find.byType(MusicServerListTile));
      await tester.pumpAndSettle();

      expect(find.byType(MusicServerSettingsPage), findsOneWidget);
    });
  });

  group('Feature: music server settings', () {
    Future<void> givenSettingsPage(WidgetTester tester) async {
      final lauti = await givenLauti(tester);
      await pumpLauti(tester, MusicServerSettingsPage(lauti: lauti));
    }

    Future<void> fill(WidgetTester tester,
        {String url = 'https://music.example.com',
        String user = 'alice',
        String pass = 'secret'}) async {
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), url);
      await tester.enterText(fields.at(1), user);
      await tester.enterText(fields.at(2), pass);
      await tester.pump();
    }

    testWidgets('Scenario: a fresh page is empty and "Not configured"',
        (tester) async {
      await givenNoServer();
      await givenSettingsPage(tester);

      expect(find.text('Not configured'), findsOneWidget);
      for (final f in tester.widgetList<TextField>(find.byType(TextField))) {
        expect(f.controller!.text, isEmpty);
      }
    });

    testWidgets('Scenario: saved credentials are prefilled and probed on open',
        (tester) async {
      await givenServerConfigured();
      final seen = <Uri>[];
      await withServer((r) async {
        seen.add(r.url);
        return _pingOk();
      }, () => givenSettingsPage(tester));

      final fields =
          tester.widgetList<TextField>(find.byType(TextField)).toList();
      expect(fields[0].controller!.text, 'https://music.example.com');
      expect(fields[1].controller!.text, 'alice');
      expect(fields[2].controller!.text, 'secret');
      expect(seen.single.path, '/rest/ping');
      expect(find.text('Connected'), findsOneWidget);
    });

    testWidgets('Scenario: test connection succeeds → Connected',
        (tester) async {
      await givenNoServer();
      await givenSettingsPage(tester);
      await fill(tester);

      await withServer((_) async => _pingOk(), () async {
        await tester.tap(find.text('Test connection'));
        await tester.pumpAndSettle();
      });

      expect(find.text('Connected'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      // Testing stores the credentials it tested.
      expect(service.serverUrl, 'https://music.example.com');
      expect(service.isConfigured, isTrue);
    });

    testWidgets("Scenario: test connection fails → Can't reach server",
        (tester) async {
      await givenNoServer();
      await givenSettingsPage(tester);
      await fill(tester);

      await withServer((_) async => throw http.ClientException('down'),
          () async {
        await tester.tap(find.text('Test connection'));
        await tester.pumpAndSettle();
      });

      expect(find.text("Can't reach server"), findsOneWidget);
      expect(find.byIcon(Icons.error), findsOneWidget);
    });

    testWidgets('Scenario: editing a field discards the previous result',
        (tester) async {
      await givenNoServer();
      await givenSettingsPage(tester);
      await fill(tester);
      await withServer((_) async => _pingOk(), () async {
        await tester.tap(find.text('Test connection'));
        await tester.pumpAndSettle();
      });
      expect(find.byIcon(Icons.check_circle), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(2), 'other');
      await tester.pump();

      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(find.byIcon(Icons.error), findsNothing);
    });

    testWidgets('Scenario: Save stores trimmed settings and confirms',
        (tester) async {
      await givenNoServer();
      await givenSettingsPage(tester);
      await fill(tester, url: 'https://music.example.com/', user: ' bob ');

      await withServer((_) async => _pingOk(), () async {
        await tester.tap(find.byKey(const ValueKey('music_server_save')));
        await tester.pumpAndSettle();
      });

      expect(find.text('Music server settings saved'), findsOneWidget);
      expect(find.text('Connected'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('navidrome_url'), 'https://music.example.com');
      expect(prefs.getString('navidrome_user'), 'bob');
      expect(prefs.getString('navidrome_pass'), 'secret');
    });

    testWidgets('Scenario: the password can be revealed', (tester) async {
      await givenNoServer();
      await givenSettingsPage(tester);
      TextField passField() =>
          tester.widget<TextField>(find.byType(TextField).at(2));
      expect(passField().obscureText, isTrue);

      await tester.tap(find.byIcon(Icons.visibility));
      await tester.pump();

      expect(passField().obscureText, isFalse);
    });

    testWidgets(
        'Scenario: "Keep songs on device" is off, and toggling persists',
        (tester) async {
      await givenNoServer();
      await givenSettingsPage(tester);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

      // Tap the label: the Save button floats over the switch itself.
      await tester.tap(find.text('Keep songs on device'));
      await real(tester, 100);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      expect(service.isCacheEnabled, isTrue);
      expect(
          (await SharedPreferences.getInstance())
              .getBool('navidrome_cache_enabled'),
          isTrue);

      // Tap the label: the Save button floats over the switch itself.
      await tester.tap(find.text('Keep songs on device'));
      await real(tester, 100);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      expect(service.isCacheEnabled, isFalse);
    });
  });

  group('Feature: adding a podcast (RSS dialog errors)', () {
    Future<LautiPlaylist> givenEditor(WidgetTester tester) async {
      late Lauti lauti;
      await tester.runAsync(() async {
        lauti = Lauti();
        // Load first: load() would drop a scan not yet saved to the DB.
        await lauti.currentSet.load();
        h.nfc.attachCard('card-1');
        await Future<void>.delayed(const Duration(milliseconds: 30));
      });
      final playlist = lauti.currentSet.cards.first.playlist;
      await pumpLauti(tester, PlaylistWidget(playlist: playlist));
      return playlist;
    }

    /// The whole flow runs inside [withServer]: the feed fetch continues in the
    /// zone of the tap that opened the dialog.
    Future<void> addFeed(WidgetTester tester, String url,
            Future<http.Response> Function(http.Request) handler) =>
        withServer(handler, () async {
          await tester.tap(find.byIcon(Icons.add));
          await tester.pumpAndSettle();
          await tester.tap(find.byIcon(Icons.rss_feed));
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextField).last, url);
          await tester.tap(find.descendant(
              of: find.byType(LautiRssSheet), matching: find.text('Add')));
          await tester.pumpAndSettle();
          await real(
              tester, 250); // fetch + SQLite on real isolates; 50 ms flaked
          await tester.pumpAndSettle();
        });

    testWidgets('Scenario: a valid feed is added under its own title',
        (tester) async {
      final playlist = await givenEditor(tester);

      await addFeed(tester, 'https://example.com/feed.xml',
          (_) async => http.Response(_feed, 200));

      expect(playlist.media, hasLength(1));
      expect(playlist.media.first.name, 'Moon Tales');
      expect(find.text('Moon Tales'), findsWidgets);
      expect(find.textContaining("couldn't be read"), findsNothing);
    });

    testWidgets('Scenario: an unreadable feed shows a snackbar and is dropped',
        (tester) async {
      final playlist = await givenEditor(tester);

      await addFeed(tester, 'https://example.com/dead.xml',
          (_) async => http.Response('gone', 404));

      expect(playlist.media, isEmpty);
      expect(find.text("That podcast couldn't be read. Please check the link."),
          findsOneWidget);
    });

    testWidgets('Scenario: a page that is not a feed is rejected too',
        (tester) async {
      final playlist = await givenEditor(tester);

      await addFeed(tester, 'https://example.com/page.html',
          (_) async => http.Response('<html>hello</html>', 200));

      expect(playlist.media, isEmpty);
      expect(find.text("That podcast couldn't be read. Please check the link."),
          findsOneWidget);
    });

    testWidgets('Scenario: cancelling the dialog adds nothing', (tester) async {
      final playlist = await givenEditor(tester);
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.rss_feed));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(playlist.media, isEmpty);
    });
  });
}
