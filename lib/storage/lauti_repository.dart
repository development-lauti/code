import 'dart:async';

import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/storage/lauti_db.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// ---------------------------------------------------------------------------
// Record types
// ---------------------------------------------------------------------------

class SetRecord {
  final String setId;
  final KidsModeControls kidsModeControls;
  final double maxVolume;
  final DateTime? lastPlayedAt;

  const SetRecord({
    required this.setId,
    required this.kidsModeControls,
    required this.maxVolume,
    this.lastPlayedAt,
  });
}

class CardRecord {
  final String cardId;
  final String setId;
  final bool isVirtual;
  final DateTime lastAttached;
  final int cardAttachCounter;
  final int? playlistId;

  const CardRecord({
    required this.cardId,
    required this.setId,
    this.isVirtual = false,
    required this.lastAttached,
    this.cardAttachCounter = 0,
    this.playlistId,
  });
}

class PlaylistRecord {
  final int playlistId;
  final String cardId;
  final String setId;
  final bool isVirtual;
  final String name;
  final PlaylistSort sort;
  final PlaylistRepeat repeat;
  final bool resumeEnabled;

  /// Where playback stopped last time (see [LautiRepository.saveResumePoint]).
  final int? resumeMediaId;
  final int resumePositionMs;

  const PlaylistRecord({
    required this.playlistId,
    required this.cardId,
    required this.setId,
    this.isVirtual = false,
    this.name = '',
    this.sort = PlaylistSort.inOrder,
    this.repeat = PlaylistRepeat.once,
    this.resumeEnabled = false,
    this.resumeMediaId,
    this.resumePositionMs = 0,
  });
}

class MediaRecord {
  final int mediaId;
  final int playlistId;
  final int position;
  final LautiMediaType type;
  final String url;
  final String name;
  final double durationInSeconds;
  final LautiRssOption rssOption;

  /// Music server album the song belongs to; empty for other media types.
  final String albumId;

  /// Music server `getCoverArt` id, podcast image URL or `local_<md5>` of a
  /// cover embedded in a local file; empty if unknown.
  final String coverArtId;

  /// Music server artist of the song; empty for other media types.
  final String artist;

  const MediaRecord({
    required this.mediaId,
    required this.playlistId,
    required this.position,
    this.type = LautiMediaType.none,
    this.url = '',
    this.name = '',
    this.durationInSeconds = 0.0,
    this.rssOption = LautiRssOption.none,
    this.albumId = '',
    this.coverArtId = '',
    this.artist = '',
  });
}

class FeedRecord {
  final String url;
  final String name;
  final String? language;
  final DateTime addedAt;

  /// Cover of a podcast item with this feed URL, from `lauti_media`; only
  /// filled by [LautiRepository.searchFeeds], empty if there is none.
  final String imageUrl;

  const FeedRecord({
    required this.url,
    required this.name,
    this.language,
    required this.addedAt,
    this.imageUrl = '',
  });
}

class HistoryRecord {
  final int? entryId;
  final int playlistId;
  final String playlistName;
  final String cardId;
  final String setId;
  final DateTime playedAt;

  /// Snapshot of the played playlist's content (see
  /// [LautiPlaylist.contentSignature]); `''` for rows written before this
  /// column existed. Used by the History page to flag "changed" entries.
  final String contentSignature;

  const HistoryRecord({
    this.entryId,
    required this.playlistId,
    required this.playlistName,
    required this.cardId,
    required this.setId,
    required this.playedAt,
    this.contentSignature = '',
  });
}

/// A set shared with other devices (see `lib/sync/`). Versions are UTC
/// milliseconds since epoch.
class CouplingRecord {
  final String setId;
  final String coupleId;
  final String groupKey;

  /// The version this device last published or pulled.
  final int baseVersion;

  /// Content signature of the set at [baseVersion]; the set has local
  /// changes while its current signature differs.
  final String baseSignature;

  /// [baseVersion] and the versions it was built on, newest first.
  final List<int> lineage;

  /// Newest version another device announced, and that device's id.
  final int headVersion;
  final String headAuthor;
  final DateTime createdAt;

  /// Whether this phone published content (not just files) that the other
  /// phones may not have pulled yet. Losing it on a pull is a conflict.
  final bool ownContentPending;

  /// Device ids of the other phones known to be in the group. When this
  /// phone uncouples, they get the group's new key.
  final List<String> members;

  const CouplingRecord({
    required this.setId,
    required this.coupleId,
    required this.groupKey,
    required this.baseVersion,
    this.baseSignature = '',
    this.lineage = const [],
    this.headVersion = 0,
    this.headAuthor = '',
    required this.createdAt,
    this.ownContentPending = false,
    this.members = const [],
  });
}

// ---------------------------------------------------------------------------
// Repository
// ---------------------------------------------------------------------------

class LautiRepository {
  static final LautiRepository instance = LautiRepository._();
  LautiRepository._();

  Future<Database> get _db => LautiDb.instance.database;

  final _changes = StreamController<void>.broadcast(sync: false);

  /// Fires after any write to sets, cards, playlists or media. Coupled sets
  /// listen to it to notice local edits.
  Stream<void> get changes => _changes.stream;

  void _changed() => _changes.add(null);

  // -- Sets ------------------------------------------------------------------

  Future<List<SetRecord>> loadAllSets() async {
    final rows = await (await _db).query('lauti_sets');
    return rows.map(_setFromMap).toList();
  }

  Future<SetRecord?> loadSet(String setId) async {
    final rows = await (await _db).query(
      'lauti_sets',
      where: 'set_id = ?',
      whereArgs: [setId],
    );
    return rows.isEmpty ? null : _setFromMap(rows.first);
  }

  Future<void> saveSet(SetRecord record) async {
    await (await _db).insert(
      'lauti_sets',
      _setToMap(record),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _changed();
  }

  Future<void> deleteSet(String setId) async {
    final db = await _db;
    final cards = await db.query(
      'lauti_cards',
      columns: ['playlist_id'],
      where: 'set_id = ?',
      whereArgs: [setId],
    );
    for (final c in cards) {
      final pid = c['playlist_id'] as int?;
      if (pid != null) {
        await db.delete('lauti_media', where: 'playlist_id = ?', whereArgs: [pid]);
      }
    }
    await db.delete('lauti_playlists', where: 'set_id = ?', whereArgs: [setId]);
    await db.delete('lauti_cards', where: 'set_id = ?', whereArgs: [setId]);
    await db.delete('lauti_sets', where: 'set_id = ?', whereArgs: [setId]);
    await db.delete('lauti_couplings', where: 'set_id = ?', whereArgs: [setId]);
    _changed();
  }

  SetRecord _setFromMap(Map<String, dynamic> m) => SetRecord(
        setId: m['set_id'] as String,
        kidsModeControls: KidsModeControls.fromDbValue(
            m['is_audio_control_enabled'] as int?),
        maxVolume: (m['max_volume'] as num).toDouble(),
        lastPlayedAt: m['last_played_at'] == null
            ? null
            : DateTime.parse(m['last_played_at'] as String),
      );

  Map<String, dynamic> _setToMap(SetRecord r) => {
        'set_id': r.setId,
        'is_audio_control_enabled': r.kidsModeControls.dbValue,
        'max_volume': r.maxVolume,
        'last_played_at': r.lastPlayedAt?.toIso8601String(),
      };

  // -- Cards -----------------------------------------------------------------

  Future<List<CardRecord>> loadCards(String setId) async {
    final rows = await (await _db).query(
      'lauti_cards',
      where: 'set_id = ?',
      whereArgs: [setId],
    );
    return rows.map(_cardFromMap).toList();
  }

  Future<void> saveCard(CardRecord record) async {
    await (await _db).insert(
      'lauti_cards',
      _cardToMap(record),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _changed();
  }

  Future<void> deleteCard(String cardId, String setId) async {
    final db = await _db;
    final rows = await db.query(
      'lauti_cards',
      columns: ['playlist_id'],
      where: 'card_id = ? AND set_id = ?',
      whereArgs: [cardId, setId],
    );
    for (final r in rows) {
      final pid = r['playlist_id'] as int?;
      if (pid != null) {
        await db.delete('lauti_media', where: 'playlist_id = ?', whereArgs: [pid]);
        await db.delete('lauti_playlists', where: 'playlist_id = ?', whereArgs: [pid]);
      }
    }
    await db.delete(
      'lauti_cards',
      where: 'card_id = ? AND set_id = ?',
      whereArgs: [cardId, setId],
    );
    _changed();
  }

  /// Replaces the row of the card [oldCardId] with [card], the same card under
  /// its new id (an NFC tag was linked or removed). Its playlist and its
  /// plays in the history follow.
  Future<void> relinkCard(String oldCardId, CardRecord card) async {
    await (await _db).transaction((txn) async {
      final ofOldCard = (
        where: 'card_id = ? AND set_id = ?',
        whereArgs: [oldCardId, card.setId],
      );
      await txn.delete('lauti_cards',
          where: ofOldCard.where, whereArgs: ofOldCard.whereArgs);
      await txn.insert('lauti_cards', _cardToMap(card),
          conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.update(
          'lauti_playlists',
          {'card_id': card.cardId, 'is_virtual': card.isVirtual ? 1 : 0},
          where: ofOldCard.where,
          whereArgs: ofOldCard.whereArgs);
      await txn.update('lauti_history', {'card_id': card.cardId},
          where: ofOldCard.where, whereArgs: ofOldCard.whereArgs);
    });
    _changed();
  }

  CardRecord _cardFromMap(Map<String, dynamic> m) => CardRecord(
        cardId: m['card_id'] as String,
        setId: m['set_id'] as String,
        isVirtual: (m['is_virtual'] as int) == 1,
        lastAttached: DateTime.parse(m['last_attached'] as String),
        cardAttachCounter: m['card_attach_counter'] as int,
        playlistId: m['playlist_id'] as int?,
      );

  Map<String, dynamic> _cardToMap(CardRecord r) => {
        'card_id': r.cardId,
        'set_id': r.setId,
        'is_virtual': r.isVirtual ? 1 : 0,
        'last_attached': r.lastAttached.toIso8601String(),
        'card_attach_counter': r.cardAttachCounter,
        'playlist_id': r.playlistId,
      };

  // -- Playlists -------------------------------------------------------------

  Future<PlaylistRecord?> loadPlaylist(int playlistId) async {
    final rows = await (await _db).query(
      'lauti_playlists',
      where: 'playlist_id = ?',
      whereArgs: [playlistId],
    );
    return rows.isEmpty ? null : _playlistFromMap(rows.first);
  }

  Future<void> savePlaylist(PlaylistRecord record) async {
    await (await _db).insert(
      'lauti_playlists',
      _playlistToMap(record),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _changed();
  }

  /// Stores where playback of a playlist stopped. Unlike [savePlaylist] this
  /// doesn't count as a change (no [changes] event), so it doesn't publish
  /// coupled sets every few seconds while something plays.
  Future<void> saveResumePoint(
      int playlistId, int? mediaId, int positionMs) async {
    await (await _db).update(
      'lauti_playlists',
      {'resume_media_id': mediaId, 'resume_position_ms': positionMs},
      where: 'playlist_id = ?',
      whereArgs: [playlistId],
    );
  }

  Future<void> deletePlaylist(int playlistId) async {
    final db = await _db;
    await db.delete('lauti_media', where: 'playlist_id = ?', whereArgs: [playlistId]);
    await db.delete('lauti_playlists', where: 'playlist_id = ?', whereArgs: [playlistId]);
    _changed();
  }

  PlaylistRecord _playlistFromMap(Map<String, dynamic> m) => PlaylistRecord(
        playlistId: m['playlist_id'] as int,
        cardId: m['card_id'] as String,
        setId: m['set_id'] as String,
        isVirtual: (m['is_virtual'] as int) == 1,
        name: m['name'] as String,
        sort: m['sort'] == 'shuffle' ? PlaylistSort.shuffle : PlaylistSort.inOrder,
        repeat: PlaylistRepeat.fromName(m['play_mode']),
        resumeEnabled: (m['resume_enabled'] as int? ?? 0) == 1,
        resumeMediaId: m['resume_media_id'] as int?,
        resumePositionMs: m['resume_position_ms'] as int? ?? 0,
      );

  Map<String, dynamic> _playlistToMap(PlaylistRecord r) => {
        'playlist_id': r.playlistId,
        'card_id': r.cardId,
        'set_id': r.setId,
        'is_virtual': r.isVirtual ? 1 : 0,
        'name': r.name,
        'sort': r.sort == PlaylistSort.shuffle ? 'shuffle' : 'inOrder',
        'play_mode': r.repeat.name,
        'resume_enabled': r.resumeEnabled ? 1 : 0,
        'resume_media_id': r.resumeMediaId,
        'resume_position_ms': r.resumePositionMs,
      };

  // -- Media -----------------------------------------------------------------

  Future<List<MediaRecord>> loadMedia(int playlistId) async {
    final rows = await (await _db).query(
      'lauti_media',
      where: 'playlist_id = ?',
      whereArgs: [playlistId],
      orderBy: 'position ASC',
    );
    return rows.map(_mediaFromMap).toList();
  }

  Future<void> saveMedia(MediaRecord record) async {
    await (await _db).insert(
      'lauti_media',
      _mediaToMap(record),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _changed();
  }

  Future<void> deleteMedia(int mediaId, int playlistId) async {
    await (await _db).delete(
      'lauti_media',
      where: 'media_id = ? AND playlist_id = ?',
      whereArgs: [mediaId, playlistId],
    );
    _changed();
  }

  /// Distinct song ids of all music server items across every playlist.
  Future<Set<String>> loadSubsonicSongIds() async {
    final rows = await (await _db).rawQuery(
        "SELECT DISTINCT url FROM lauti_media WHERE type = 'subsonic' AND url != ''");
    return rows.map((r) => r['url'] as String).toSet();
  }

  /// Distinct file paths of all local and recorded items.
  Future<Set<String>> loadMediaFilePaths() async {
    final rows = await (await _db).rawQuery(
        "SELECT DISTINCT url FROM lauti_media WHERE type IN ('local', 'record') AND url != ''");
    return rows.map((r) => r['url'] as String).toSet();
  }

  /// Distinct cover art ids (music server ids and podcast image URLs) of all
  /// media items across every playlist.
  Future<Set<String>> loadCoverArtIds() async {
    final rows = await (await _db).rawQuery(
        "SELECT DISTINCT cover_art_id FROM lauti_media WHERE cover_art_id != ''");
    return rows.map((r) => r['cover_art_id'] as String).toSet();
  }

  MediaRecord _mediaFromMap(Map<String, dynamic> m) => MediaRecord(
        mediaId: m['media_id'] as int,
        playlistId: m['playlist_id'] as int,
        position: m['position'] as int,
        type: _parseMediaType(m['type'] as String),
        url: m['url'] as String,
        name: m['name'] as String,
        durationInSeconds: (m['duration_seconds'] as num).toDouble(),
        rssOption: _parseRssOption(m['rss_option'] as String),
        albumId: m['album_id'] as String? ?? '',
        coverArtId: m['cover_art_id'] as String? ?? '',
        artist: m['artist'] as String? ?? '',
      );

  Map<String, dynamic> _mediaToMap(MediaRecord r) => {
        'media_id': r.mediaId,
        'playlist_id': r.playlistId,
        'position': r.position,
        'type': _mediaTypeToString(r.type),
        'url': r.url,
        'name': r.name,
        'duration_seconds': r.durationInSeconds,
        'rss_option': _rssOptionToString(r.rssOption),
        'album_id': r.albumId,
        'cover_art_id': r.coverArtId,
        'artist': r.artist,
      };

  LautiMediaType _parseMediaType(String s) {
    switch (s) {
      case 'local':
        return LautiMediaType.local;
      case 'rss':
        return LautiMediaType.rss;
      case 'webview':
        return LautiMediaType.webview;
      case 'subsonic':
        return LautiMediaType.subsonic;
      case 'record':
        return LautiMediaType.record;
      default:
        return LautiMediaType.none;
    }
  }

  String _mediaTypeToString(LautiMediaType t) {
    switch (t) {
      case LautiMediaType.local:
        return 'local';
      case LautiMediaType.rss:
        return 'rss';
      case LautiMediaType.webview:
        return 'webview';
      case LautiMediaType.subsonic:
        return 'subsonic';
      case LautiMediaType.record:
        return 'record';
      default:
        return 'none';
    }
  }

  LautiRssOption _parseRssOption(String s) {
    switch (s) {
      case 'random':
        return LautiRssOption.random;
      case 'latest':
        return LautiRssOption.latest;
      default:
        return LautiRssOption.none;
    }
  }

  String _rssOptionToString(LautiRssOption o) {
    switch (o) {
      case LautiRssOption.random:
        return 'random';
      case LautiRssOption.latest:
        return 'latest';
      default:
        return 'none';
    }
  }

  // -- Feeds ---------------------------------------------------------------

  /// Feeds whose stored name or URL contains [query] (case-insensitive),
  /// most recently added first. Empty query -> no results.
  Future<List<FeedRecord>> searchFeeds(String query, {int limit = 25}) async {
    final q = query.trim();
    if (q.isEmpty) return [];
    final like = '%${q.replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
    final rows = await (await _db).rawQuery('''
      SELECT f.*,
        (SELECT m.cover_art_id FROM lauti_media m
          WHERE m.url = f.url AND m.cover_art_id != '' LIMIT 1) AS image_url
      FROM lauti_feeds f
      WHERE f.name LIKE ? ESCAPE '\\' OR f.url LIKE ? ESCAPE '\\'
      ORDER BY f.added_at DESC
      LIMIT ?
    ''', [like, like, limit]);
    return rows.map(_feedFromMap).toList();
  }

  Future<List<FeedRecord>> loadAllFeeds() async {
    final rows = await (await _db)
        .query('lauti_feeds', orderBy: 'added_at DESC');
    return rows.map(_feedFromMap).toList();
  }

  /// Upserts a feed keyed by URL. Re-saving a known feed refreshes its name
  /// (and language) but keeps its original `added_at`.
  Future<void> saveFeed(FeedRecord record) async {
    final db = await _db;
    final existing = await db.query(
      'lauti_feeds',
      where: 'url = ?',
      whereArgs: [record.url],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      await db.update(
        'lauti_feeds',
        {'name': record.name, if (record.language != null) 'language': record.language},
        where: 'url = ?',
        whereArgs: [record.url],
      );
      return;
    }
    await db.insert('lauti_feeds', _feedToMap(record));
  }

  Future<void> deleteFeed(String url) async {
    await (await _db).delete('lauti_feeds', where: 'url = ?', whereArgs: [url]);
  }

  FeedRecord _feedFromMap(Map<String, dynamic> m) => FeedRecord(
        url: m['url'] as String,
        name: m['name'] as String,
        language: m['language'] as String?,
        addedAt: DateTime.parse(m['added_at'] as String),
        imageUrl: m['image_url'] as String? ?? '',
      );

  Map<String, dynamic> _feedToMap(FeedRecord r) => {
        'url': r.url,
        'name': r.name,
        'language': r.language,
        'added_at': r.addedAt.toIso8601String(),
      };

  // -- Couplings -------------------------------------------------------------

  Future<List<CouplingRecord>> loadCouplings() async {
    final rows = await (await _db).query('lauti_couplings');
    return rows.map(_couplingFromMap).toList();
  }

  Future<void> saveCoupling(CouplingRecord r) async {
    await (await _db).insert(
      'lauti_couplings',
      {
        'set_id': r.setId,
        'couple_id': r.coupleId,
        'group_key': r.groupKey,
        'base_version': r.baseVersion,
        'base_signature': r.baseSignature,
        'lineage': r.lineage.join(','),
        'head_version': r.headVersion,
        'head_author': r.headAuthor,
        'created_at': r.createdAt.toIso8601String(),
        'own_content_pending': r.ownContentPending ? 1 : 0,
        'members': r.members.join(','),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteCoupling(String setId) async {
    await (await _db)
        .delete('lauti_couplings', where: 'set_id = ?', whereArgs: [setId]);
  }

  CouplingRecord _couplingFromMap(Map<String, dynamic> m) => CouplingRecord(
        setId: m['set_id'] as String,
        coupleId: m['couple_id'] as String,
        groupKey: m['group_key'] as String,
        baseVersion: m['base_version'] as int,
        baseSignature: m['base_signature'] as String,
        lineage: [
          for (final v in (m['lineage'] as String).split(','))
            if (int.tryParse(v) != null) int.parse(v)
        ],
        headVersion: m['head_version'] as int,
        headAuthor: m['head_author'] as String,
        createdAt: DateTime.parse(m['created_at'] as String),
        ownContentPending: (m['own_content_pending'] as int? ?? 0) == 1,
        members: [
          for (final d in (m['members'] as String? ?? '').split(','))
            if (d.isNotEmpty) d
        ],
      );

  // -- File hashes -----------------------------------------------------------

  /// Cached sha256 of the file at [path], if it was hashed while it had this
  /// [size] and [modified] time (ms since epoch).
  Future<String?> loadFileHash(String path, int size, int modified) async {
    final rows = await (await _db).query(
      'lauti_file_hashes',
      where: 'path = ? AND size = ? AND modified = ?',
      whereArgs: [path, size, modified],
    );
    return rows.isEmpty ? null : rows.first['sha256'] as String;
  }

  Future<void> saveFileHash(
      String path, int size, int modified, String sha256) async {
    await (await _db).insert(
      'lauti_file_hashes',
      {'path': path, 'size': size, 'modified': modified, 'sha256': sha256},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // -- History ---------------------------------------------------------------

  Future<List<HistoryRecord>> loadHistory(int limit) async {
    final rows = await (await _db).query(
      'lauti_history',
      orderBy: 'played_at DESC',
      limit: limit,
    );
    return rows.map(_historyFromMap).toList();
  }

  Future<void> addHistory(HistoryRecord record) async {
    await (await _db).insert('lauti_history', _historyToMap(record));
  }

  Future<void> pruneHistory(int keepCount) async {
    await (await _db).rawDelete('''
      DELETE FROM lauti_history
      WHERE entry_id NOT IN (
        SELECT entry_id FROM lauti_history ORDER BY played_at DESC LIMIT ?
      )
    ''', [keepCount]);
  }

  HistoryRecord _historyFromMap(Map<String, dynamic> m) => HistoryRecord(
        entryId: m['entry_id'] as int?,
        playlistId: m['playlist_id'] as int,
        playlistName: m['playlist_name'] as String,
        cardId: m['card_id'] as String,
        setId: m['set_id'] as String,
        playedAt: DateTime.parse(m['played_at'] as String),
        contentSignature: (m['content_signature'] as String?) ?? '',
      );

  Map<String, dynamic> _historyToMap(HistoryRecord r) => {
        'playlist_id': r.playlistId,
        'playlist_name': r.playlistName,
        'card_id': r.cardId,
        'set_id': r.setId,
        'played_at': r.playedAt.toIso8601String(),
        'content_signature': r.contentSignature,
      };
}
