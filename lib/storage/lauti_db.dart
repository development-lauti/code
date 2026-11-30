import 'dart:io';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'default_feeds.dart';

class LautiDb {
  static final LautiDb instance = LautiDb._();
  LautiDb._();

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _open();
    return _database!;
  }

  Future<Database> _open() async {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final path = p.join(await getDatabasesPath(), 'lauti_domain.db');
    return openDatabase(path,
        version: _dbVersion, onCreate: _onCreate, onUpgrade: _onUpgrade);
  }

  static const int _dbVersion = 9;

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE lauti_sets (
        set_id TEXT PRIMARY KEY,
        is_audio_control_enabled INTEGER NOT NULL DEFAULT 0,
        max_volume REAL NOT NULL DEFAULT 1.0,
        last_played_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE lauti_cards (
        card_id TEXT NOT NULL,
        set_id TEXT NOT NULL,
        is_virtual INTEGER NOT NULL DEFAULT 0,
        last_attached TEXT NOT NULL,
        card_attach_counter INTEGER NOT NULL DEFAULT 0,
        playlist_id INTEGER,
        PRIMARY KEY (card_id, set_id, is_virtual)
      )
    ''');
    await db.execute('''
      CREATE TABLE lauti_playlists (
        playlist_id INTEGER PRIMARY KEY,
        card_id TEXT NOT NULL,
        set_id TEXT NOT NULL,
        is_virtual INTEGER NOT NULL DEFAULT 0,
        name TEXT NOT NULL DEFAULT '',
        sort TEXT NOT NULL DEFAULT 'inOrder',
        play_mode TEXT NOT NULL DEFAULT 'all',
        resume_enabled INTEGER NOT NULL DEFAULT 0,
        resume_media_id INTEGER,
        resume_position_ms INTEGER NOT NULL DEFAULT 0
      )
    ''');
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
        album_id TEXT NOT NULL DEFAULT '',
        cover_art_id TEXT NOT NULL DEFAULT '',
        PRIMARY KEY (media_id, playlist_id)
      )
    ''');
    await db.execute('''
      CREATE TABLE lauti_history (
        entry_id INTEGER PRIMARY KEY AUTOINCREMENT,
        playlist_id INTEGER NOT NULL,
        playlist_name TEXT NOT NULL,
        card_id TEXT NOT NULL,
        set_id TEXT NOT NULL,
        played_at TEXT NOT NULL,
        content_signature TEXT NOT NULL DEFAULT ''
      )
    ''');
    // Seed the default (unnamed) set
    await db.insert('lauti_sets', {
      'set_id': '',
      'is_audio_control_enabled': 0,
      'max_volume': 1.0,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);

    await createFeedsTable(db);
    await seedDefaultFeeds(db);
    await createCouplingTables(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE lauti_sets ADD COLUMN last_played_at TEXT');
    }
    if (oldVersion < 3) {
      await db.execute(
          "ALTER TABLE lauti_history ADD COLUMN content_signature TEXT NOT NULL DEFAULT ''");
    }
    if (oldVersion < 4) {
      await createFeedsTable(db);
      await seedDefaultFeeds(db);
    }
    if (oldVersion < 5) {
      await addMediaAlbumColumns(db);
    }
    if (oldVersion < 6) {
      await createCouplingTables(db);
    } else if (oldVersion < 7) {
      await db.execute(
          "ALTER TABLE lauti_couplings ADD COLUMN base_files_signature TEXT NOT NULL DEFAULT ''");
      await db.execute(
          'ALTER TABLE lauti_couplings ADD COLUMN own_content_pending INTEGER NOT NULL DEFAULT 0');
    }
    if (oldVersion >= 6 && oldVersion < 8) {
      await db.execute(
          "ALTER TABLE lauti_couplings ADD COLUMN members TEXT NOT NULL DEFAULT ''");
    }
    if (oldVersion < 9) {
      await addPlaylistResumeColumns(db);
    }
  }

  /// v9: "continue where it stopped" per playlist, and where it stopped.
  /// (Repeat reuses the old, unused `play_mode` column.)
  static Future<void> addPlaylistResumeColumns(Database db) async {
    await db.execute(
        'ALTER TABLE lauti_playlists ADD COLUMN resume_enabled INTEGER NOT NULL DEFAULT 0');
    await db.execute(
        'ALTER TABLE lauti_playlists ADD COLUMN resume_media_id INTEGER');
    await db.execute(
        'ALTER TABLE lauti_playlists ADD COLUMN resume_position_ms INTEGER NOT NULL DEFAULT 0');
  }

  /// v6: sets coupled with other devices (see `lib/sync/`), and a cache of
  /// audio file hashes so a sync doesn't re-hash unchanged files. v7 added
  /// `base_files_signature` (unused since songs aren't sent between phones
  /// anymore) and `own_content_pending`, v8 `members`.
  static Future<void> createCouplingTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS lauti_couplings (
        set_id TEXT PRIMARY KEY,
        couple_id TEXT NOT NULL,
        group_key TEXT NOT NULL,
        base_version INTEGER NOT NULL,
        base_signature TEXT NOT NULL DEFAULT '',
        lineage TEXT NOT NULL DEFAULT '',
        head_version INTEGER NOT NULL DEFAULT 0,
        head_author TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        base_files_signature TEXT NOT NULL DEFAULT '',
        own_content_pending INTEGER NOT NULL DEFAULT 0,
        members TEXT NOT NULL DEFAULT ''
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS lauti_file_hashes (
        path TEXT PRIMARY KEY,
        size INTEGER NOT NULL,
        modified INTEGER NOT NULL,
        sha256 TEXT NOT NULL
      )
    ''');
  }

  /// v5: music server album + cover art ids per media row, used for the
  /// album-cover avatars.
  static Future<void> addMediaAlbumColumns(Database db) async {
    await db.execute(
        "ALTER TABLE lauti_media ADD COLUMN album_id TEXT NOT NULL DEFAULT ''");
    await db.execute(
        "ALTER TABLE lauti_media ADD COLUMN cover_art_id TEXT NOT NULL DEFAULT ''");
  }

  /// Remembered podcast feeds shown as suggestions in the "add RSS feed"
  /// dialog. `is_seed = 1` marks the curated defaults from [kDefaultPodcastFeeds];
  /// user-added feeds are `0` and sort first.
  static Future<void> createFeedsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS lauti_feeds (
        url TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        language TEXT,
        is_seed INTEGER NOT NULL DEFAULT 0,
        added_at TEXT NOT NULL
      )
    ''');
  }

  /// Inserts the curated feeds, leaving any existing row (e.g. one the user
  /// already added or edited) untouched.
  static Future<void> seedDefaultFeeds(Database db) async {
    // Fixed timestamp so seeds order deterministically among themselves and
    // always below user-added feeds (which use the real "now").
    final seededAt = DateTime.utc(2000).toIso8601String();
    final batch = db.batch();
    for (final feed in kDefaultPodcastFeeds) {
      batch.insert(
        'lauti_feeds',
        {
          'url': feed.url,
          'name': feed.name,
          'language': feed.language,
          'is_seed': 1,
          'added_at': seededAt,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  static Future<void> initialize() async {
    await instance.database;
  }

  /// Closes the open database so the next [initForTest] starts empty.
  static Future<void> closeForTest() async {
    final db = instance._database;
    instance._database = null;
    await db?.close();
  }

  /// Opens the database file at [path] with the real create/upgrade logic and
  /// the current schema version, so migration tests exercise shipped code.
  @visibleForTesting
  static Future<Database> openFileForTest(String path) {
    sqfliteFfiInit();
    return databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
          version: _dbVersion,
          onCreate: instance._onCreate,
          onUpgrade: instance._onUpgrade),
    );
  }

  @visibleForTesting
  static int get currentVersion => _dbVersion;

  static Future<void> initForTest() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    instance._database = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
          version: _dbVersion,
          onCreate: instance._onCreate,
          onUpgrade: instance._onUpgrade),
    );
  }
}
