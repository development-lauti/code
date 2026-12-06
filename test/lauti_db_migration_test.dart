import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/storage/lauti_db.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Verifies the v1 -> v2 migration (adds lauti_sets.last_played_at) applies
/// cleanly to a database created with the original v1 schema.
void main() {
  test('v1 database upgrades to v2 with last_played_at column', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    final dir = await Directory.systemTemp.createTemp('lauti_mig_test');
    final path = p.join(dir.path, 'lauti_domain.db');

    try {
      // Create a database exactly as the shipped v1 _onCreate did.
      final db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE lauti_sets (
                set_id TEXT PRIMARY KEY,
                is_audio_control_enabled INTEGER NOT NULL DEFAULT 0,
                max_volume REAL NOT NULL DEFAULT 1.0
              )
            ''');
            await db.insert('lauti_sets', {'set_id': 'existing'});
          },
        ),
      );
      await db.close();

      // Reopen at v2 with the real onUpgrade logic.
      final upgraded = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 2,
          onUpgrade: (db, oldVersion, newVersion) async {
            if (oldVersion < 2) {
              await db.execute(
                  'ALTER TABLE lauti_sets ADD COLUMN last_played_at TEXT');
            }
          },
        ),
      );

      final cols = await upgraded.rawQuery('PRAGMA table_info(lauti_sets)');
      expect(cols.any((c) => c['name'] == 'last_played_at'), isTrue);

      final rows = await upgraded
          .query('lauti_sets', where: 'set_id = ?', whereArgs: ['existing']);
      expect(rows.single['last_played_at'], isNull);

      await upgraded.close();
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('v2 database upgrades to v3 with content_signature column', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    final dir = await Directory.systemTemp.createTemp('lauti_mig_test');
    final path = p.join(dir.path, 'lauti_domain.db');

    try {
      // Create lauti_history exactly as the shipped v2 _onCreate did.
      final db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE lauti_history (
                entry_id INTEGER PRIMARY KEY AUTOINCREMENT,
                playlist_id INTEGER NOT NULL,
                playlist_name TEXT NOT NULL,
                card_id TEXT NOT NULL,
                set_id TEXT NOT NULL,
                played_at TEXT NOT NULL
              )
            ''');
            await db.insert('lauti_history', {
              'playlist_id': 1,
              'playlist_name': 'Bedtime',
              'card_id': 'card-1',
              'set_id': '',
              'played_at': DateTime.now().toIso8601String(),
            });
          },
        ),
      );
      await db.close();

      // Reopen at v3 with the real onUpgrade logic.
      final upgraded = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 3,
          onUpgrade: (db, oldVersion, newVersion) async {
            if (oldVersion < 2) {
              await db.execute(
                  'ALTER TABLE lauti_sets ADD COLUMN last_played_at TEXT');
            }
            if (oldVersion < 3) {
              await db.execute(
                  "ALTER TABLE lauti_history ADD COLUMN content_signature TEXT NOT NULL DEFAULT ''");
            }
          },
        ),
      );

      final cols = await upgraded.rawQuery('PRAGMA table_info(lauti_history)');
      expect(cols.any((c) => c['name'] == 'content_signature'), isTrue);

      final rows = await upgraded
          .query('lauti_history', where: 'playlist_id = ?', whereArgs: [1]);
      expect(rows.single['content_signature'], equals(''));

      await upgraded.close();
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('v3 database upgrades to v4 with a lauti_feeds table', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    final dir = await Directory.systemTemp.createTemp('lauti_mig_test');
    final path = p.join(dir.path, 'lauti_domain.db');

    try {
      final db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 3,
          onCreate: (db, version) async {
            await db
                .execute('CREATE TABLE lauti_sets (set_id TEXT PRIMARY KEY)');
          },
        ),
      );
      await db.close();

      final upgraded = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 4,
          onUpgrade: (db, oldVersion, newVersion) async {
            if (oldVersion < 4) {
              await LautiDb.createFeedsTable(db);
            }
          },
        ),
      );

      final tables = await upgraded.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' AND name='lauti_feeds'");
      expect(tables, isNotEmpty);

      expect(await upgraded.query('lauti_feeds'), isEmpty);

      await upgraded.close();
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('v4 database upgrades to v5 with album columns on lauti_media',
      () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    final dir = await Directory.systemTemp.createTemp('lauti_mig_test');
    final path = p.join(dir.path, 'lauti_domain.db');

    try {
      final db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 4,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE lauti_media (
                media_id INTEGER NOT NULL,
                playlist_id INTEGER NOT NULL,
                position INTEGER NOT NULL,
                type TEXT NOT NULL DEFAULT 'none',
                url TEXT NOT NULL DEFAULT '',
                name TEXT NOT NULL DEFAULT '',
                duration_seconds REAL NOT NULL DEFAULT 0.0,
                rss_option TEXT NOT NULL DEFAULT 'none',
                PRIMARY KEY (media_id, playlist_id)
              )
            ''');
            await db.insert('lauti_media', {
              'media_id': 1,
              'playlist_id': 1,
              'position': 0,
              'type': 'subsonic',
              'url': 'song-1',
            });
          },
        ),
      );
      await db.close();

      final upgraded = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 5,
          onUpgrade: (db, oldVersion, newVersion) async {
            if (oldVersion < 5) await LautiDb.addMediaAlbumColumns(db);
          },
        ),
      );

      final row = (await upgraded.query('lauti_media')).single;
      expect(row['album_id'], equals(''));
      expect(row['cover_art_id'], equals(''));

      await upgraded.close();
    } finally {
      await dir.delete(recursive: true);
    }
  });

  group('Feature: upgrading from every shipped schema with the real migration',
      () {
    for (final oldVersion in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
      test(
          'Scenario: a v$oldVersion database keeps its data and reaches '
          'v${LautiDb.currentVersion}',
          () async {
        final dir = await Directory.systemTemp.createTemp('lauti_mig_test');
        final path = p.join(dir.path, 'lauti_domain.db');
        try {
          await _createOldDb(path, oldVersion);

          final db = await LautiDb.openFileForTest(path);

          expect(await db.getVersion(), LautiDb.currentVersion);
          expect(await _schema(db), await _freshSchema(dir));
          // Rows written before the upgrade are still there.
          final sets = await db.query('lauti_sets');
          expect(sets.map((r) => r['set_id']), contains('Bedtime'));
          final media = await db.query('lauti_media');
          expect(media.single['url'], '/old.mp3');
          expect(media.single['album_id'], '');
          expect(media.single['cover_art_id'], '');
          expect(media.single['artist'], ''); // v10
          // v9: playlists play once from the top until changed.
          final playlist = (await db.query('lauti_playlists')).single;
          expect(playlist['play_mode'], 'all');
          expect(playlist['resume_enabled'], 0);
          expect(playlist['resume_media_id'], isNull);
          expect(playlist['resume_position_ms'], 0);
          final history = await db.query('lauti_history');
          expect(history.single['playlist_name'], 'Old story');
          expect(history.single['content_signature'], '');
          // v11: the old curated podcast rows are gone, the user's own stay.
          final feeds = await db.query('lauti_feeds');
          expect(feeds.map((r) => r['url']),
              oldVersion >= 4 ? ['https://example.com/mine.xml'] : isEmpty);
          // Couplings made with v6/v7 keep working; earlier ones have none.
          final couplings = await db.query('lauti_couplings');
          if (oldVersion < 6) {
            expect(couplings, isEmpty);
          } else {
            expect(couplings.single['base_files_signature'], '');
            expect(couplings.single['own_content_pending'], 0);
            expect(couplings.single['members'], '');
          }
          await db.close();
        } finally {
          await dir.delete(recursive: true);
        }
      });
    }

    test('Scenario: reopening an already-current database changes nothing',
        () async {
      final dir = await Directory.systemTemp.createTemp('lauti_mig_test');
      final path = p.join(dir.path, 'lauti_domain.db');
      try {
        final first = await LautiDb.openFileForTest(path);
        await first.insert('lauti_feeds', {
          'url': 'https://example.com/mine.xml',
          'name': 'Mine',
          'is_seed': 0,
          'added_at': DateTime.now().toIso8601String(),
        });
        await first.close();

        final second = await LautiDb.openFileForTest(path);

        final feeds = await second.query('lauti_feeds');
        expect(feeds.length, 1);
        await second.close();
      } finally {
        await dir.delete(recursive: true);
      }
    });

    test('Scenario: a fresh install seeds the default (unnamed) set',
        () async {
      final dir = await Directory.systemTemp.createTemp('lauti_mig_test');
      try {
        final db = await LautiDb.openFileForTest(p.join(dir.path, 'x.db'));
        final sets = await db.query('lauti_sets');
        expect(sets.single['set_id'], '');
        await db.close();
      } finally {
        await dir.delete(recursive: true);
      }
    });
  });
}

/// Table name -> "column type notnull default pk" for every table, so a
/// migrated database can be compared with a freshly created one.
Future<Map<String, List<String>>> _schema(Database db) async {
  final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' "
      "AND name NOT LIKE 'sqlite_%' AND name != 'android_metadata' "
      'ORDER BY name');
  final result = <String, List<String>>{};
  for (final t in tables) {
    final name = t['name'] as String;
    final cols = await db.rawQuery('PRAGMA table_info($name)');
    result[name] = ([
      for (final c in cols)
        '${c['name']} ${c['type']} ${c['notnull']} ${c['dflt_value']} ${c['pk']}'
    ]..sort());
  }
  return result;
}

Future<Map<String, List<String>>> _freshSchema(Directory dir) async {
  final db = await LautiDb.openFileForTest(p.join(dir.path, 'fresh.db'));
  final schema = await _schema(db);
  await db.close();
  return schema;
}

/// Builds the database exactly as shipped at [version] (1-8) and fills it with
/// one set, card, playlist, media row and history entry.
Future<void> _createOldDb(String path, int version) async {
  sqfliteFfiInit();
  final db = await databaseFactoryFfi.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: version,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE lauti_sets (
            set_id TEXT PRIMARY KEY,
            is_audio_control_enabled INTEGER NOT NULL DEFAULT 0,
            max_volume REAL NOT NULL DEFAULT 1.0
            ${version >= 2 ? ', last_played_at TEXT' : ''}
          )''');
        await db.execute('''
          CREATE TABLE lauti_cards (
            card_id TEXT NOT NULL,
            set_id TEXT NOT NULL,
            is_virtual INTEGER NOT NULL DEFAULT 0,
            last_attached TEXT NOT NULL,
            card_attach_counter INTEGER NOT NULL DEFAULT 0,
            playlist_id INTEGER,
            PRIMARY KEY (card_id, set_id, is_virtual)
          )''');
        await db.execute('''
          CREATE TABLE lauti_playlists (
            playlist_id INTEGER PRIMARY KEY,
            card_id TEXT NOT NULL,
            set_id TEXT NOT NULL,
            is_virtual INTEGER NOT NULL DEFAULT 0,
            name TEXT NOT NULL DEFAULT '',
            sort TEXT NOT NULL DEFAULT 'inOrder',
            play_mode TEXT NOT NULL DEFAULT 'all'
          )''');
        if (version >= 9) await LautiDb.addPlaylistResumeColumns(db);
        await db.execute('''
          CREATE TABLE lauti_media (
            media_id INTEGER NOT NULL,
            playlist_id INTEGER NOT NULL,
            position INTEGER NOT NULL,
            type TEXT NOT NULL DEFAULT 'none',
            url TEXT NOT NULL DEFAULT '',
            name TEXT NOT NULL DEFAULT '',
            duration_seconds REAL NOT NULL DEFAULT 0.0,
            rss_option TEXT NOT NULL DEFAULT 'none',
            PRIMARY KEY (media_id, playlist_id)
          )''');
        await db.execute('''
          CREATE TABLE lauti_history (
            entry_id INTEGER PRIMARY KEY AUTOINCREMENT,
            playlist_id INTEGER NOT NULL,
            playlist_name TEXT NOT NULL,
            card_id TEXT NOT NULL,
            set_id TEXT NOT NULL,
            played_at TEXT NOT NULL
            ${version >= 3 ? ", content_signature TEXT NOT NULL DEFAULT ''" : ''}
          )''');
        if (version >= 4) {
          await LautiDb.createFeedsTable(db);
          // A row of the curated list that v4–v10 seeded, and one of the
          // user's own.
          await db.insert('lauti_feeds', {
            'url': 'https://www.kakadu.de/kakadu-104.xml',
            'name': 'Kakadu',
            'is_seed': 1,
            'added_at': DateTime.utc(2000).toIso8601String(),
          });
          await db.insert('lauti_feeds', {
            'url': 'https://example.com/mine.xml',
            'name': 'Mine',
            'is_seed': 0,
            'added_at': DateTime(2026).toIso8601String(),
          });
        }
        if (version >= 5) await LautiDb.addMediaAlbumColumns(db);
        if (version >= 10) await LautiDb.addMediaArtistColumn(db);
        if (version >= 6) {
          // The v6 tables, before v7 added two coupling columns.
          await db.execute('''
            CREATE TABLE lauti_couplings (
              set_id TEXT PRIMARY KEY,
              couple_id TEXT NOT NULL,
              group_key TEXT NOT NULL,
              base_version INTEGER NOT NULL,
              base_signature TEXT NOT NULL DEFAULT '',
              lineage TEXT NOT NULL DEFAULT '',
              head_version INTEGER NOT NULL DEFAULT 0,
              head_author TEXT NOT NULL DEFAULT '',
              created_at TEXT NOT NULL
            )''');
          if (version >= 7) {
            await db.execute("ALTER TABLE lauti_couplings ADD COLUMN "
                "base_files_signature TEXT NOT NULL DEFAULT ''");
            await db.execute('ALTER TABLE lauti_couplings ADD COLUMN '
                'own_content_pending INTEGER NOT NULL DEFAULT 0');
          }
          if (version >= 8) {
            await db.execute("ALTER TABLE lauti_couplings ADD COLUMN "
                "members TEXT NOT NULL DEFAULT ''");
          }
          await db.execute('''
            CREATE TABLE lauti_file_hashes (
              path TEXT PRIMARY KEY,
              size INTEGER NOT NULL,
              modified INTEGER NOT NULL,
              sha256 TEXT NOT NULL
            )''');
          await db.insert('lauti_couplings', {
            'set_id': 'Bedtime',
            'couple_id': 'c',
            'group_key': 'k',
            'base_version': 1,
            'created_at': DateTime(2026).toIso8601String(),
          });
        }
        await db.insert('lauti_sets', {'set_id': 'Bedtime'});
        await db.insert('lauti_cards', {
          'card_id': 'c1',
          'set_id': 'Bedtime',
          'last_attached': DateTime(2026).toIso8601String(),
          'playlist_id': 1,
        });
        await db.insert('lauti_playlists',
            {'playlist_id': 1, 'card_id': 'c1', 'set_id': 'Bedtime'});
        await db.insert('lauti_media', {
          'media_id': 1,
          'playlist_id': 1,
          'position': 0,
          'type': 'local',
          'url': '/old.mp3',
        });
        await db.insert('lauti_history', {
          'playlist_id': 1,
          'playlist_name': 'Old story',
          'card_id': 'c1',
          'set_id': 'Bedtime',
          'played_at': DateTime(2026).toIso8601String(),
        });
      },
    ),
  );
  await db.close();
}
