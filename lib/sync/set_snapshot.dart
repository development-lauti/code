import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:lauti/navidrome/subsonic_cover_cache.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'package:path/path.dart' as p;

/// A file a coupled phone can fetch by its content hash.
class SnapshotFile {
  final String sha256;
  final int size;

  /// File extension including the dot (e.g. `.mp3`), may be empty.
  final String ext;

  const SnapshotFile(
      {required this.sha256, required this.size, this.ext = ''});

  Map<String, dynamic> toJson() => {'sha256': sha256, 'size': size, 'ext': ext};

  static SnapshotFile? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final sha = json['sha256'];
    if (sha is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(sha)) {
      return null;
    }
    return SnapshotFile(
      sha256: sha,
      size: (json['size'] as num?)?.toInt() ?? 0,
      ext: _safeExt(json['ext'] as String? ?? ''),
    );
  }

  // Only short alphanumeric extensions end up in file names on the receiver.
  static String _safeExt(String ext) =>
      RegExp(r'^\.[A-Za-z0-9]{1,8}$').hasMatch(ext) ? ext : '';
}

class SnapshotMedia {
  final int position;
  final LautiMediaType type;

  /// Song id, feed URL or web URL; empty for files (local/record).
  final String url;
  final String name;
  final double durationInSeconds;
  final LautiRssOption rssOption;
  final String albumId;
  final String coverArtId;

  /// Music server artist; empty for other types.
  final String artist;

  /// Audio of a local/record item. Music server songs are never sent: each
  /// phone downloads them from its own server.
  final SnapshotFile? file;

  /// Cover extracted from a local audio file (`local_` id), if it is on the
  /// sending device. Music server and web covers are downloaded by each
  /// phone itself.
  final SnapshotFile? cover;

  const SnapshotMedia({
    required this.position,
    required this.type,
    this.url = '',
    this.name = '',
    this.durationInSeconds = 0,
    this.rssOption = LautiRssOption.none,
    this.albumId = '',
    this.coverArtId = '',
    this.artist = '',
    this.file,
    this.cover,
  });

  bool get isFileType =>
      type == LautiMediaType.local || type == LautiMediaType.record;

  /// What identifies this item's content across devices: the audio hash for
  /// files (their paths differ per device), the url otherwise.
  String get contentKey {
    if (isFileType) {
      return file == null ? 'missing' : 'sha:${file!.sha256}';
    }
    return url;
  }

  Map<String, dynamic> toJson() => {
        'position': position,
        'type': type.name,
        'url': url,
        'name': name,
        'durationInSeconds': durationInSeconds,
        'rssOption': rssOption.name,
        'albumId': albumId,
        'coverArtId': coverArtId,
        if (artist.isNotEmpty) 'artist': artist,
        if (file != null) 'file': file!.toJson(),
        if (cover != null) 'cover': cover!.toJson(),
      };

  static SnapshotMedia fromJson(Map<String, dynamic> json, int index) =>
      SnapshotMedia(
        position: (json['position'] as num?)?.toInt() ?? index,
        type: LautiMediaType.values.firstWhere(
            (e) => e.name == json['type'],
            orElse: () => LautiMediaType.none),
        url: json['url'] as String? ?? '',
        name: json['name'] as String? ?? '',
        durationInSeconds:
            (json['durationInSeconds'] as num?)?.toDouble() ?? 0.0,
        rssOption: LautiRssOption.values.firstWhere(
            (e) => e.name == json['rssOption'],
            orElse: () => LautiRssOption.none),
        albumId: json['albumId'] as String? ?? '',
        coverArtId: json['coverArtId'] as String? ?? '',
        artist: json['artist'] as String? ?? '',
        file: SnapshotFile.fromJson(json['file']),
        cover: SnapshotFile.fromJson(json['cover']),
      );
}

class SnapshotCard {
  final String cardId;
  final bool isVirtual;
  final DateTime lastAttached;
  final int attachCounter;
  final String playlistName;
  final PlaylistSort sort;
  final PlaylistRepeat repeat;
  final bool resumeEnabled;
  final List<SnapshotMedia> media;

  const SnapshotCard({
    required this.cardId,
    this.isVirtual = false,
    required this.lastAttached,
    this.attachCounter = 0,
    this.playlistName = '',
    this.sort = PlaylistSort.inOrder,
    this.repeat = PlaylistRepeat.once,
    this.resumeEnabled = false,
    this.media = const [],
  });

  String get key => '$cardId|$isVirtual';

  /// Changes when the card's playlist name, playback settings or items
  /// change, but not when the card is merely tapped. Repeat and resume only
  /// add a line when not at their defaults, so sets coupled before they
  /// existed keep their signatures.
  String get signature {
    final ordered = [...media]
      ..sort((a, b) => a.position.compareTo(b.position));
    return [
      'name=$playlistName',
      'sort=${sort.name}',
      if (repeat != PlaylistRepeat.once) 'repeat=${repeat.name}',
      if (resumeEnabled) 'resume=1',
      for (final m in ordered) '${m.type.name}|${m.contentKey}|${m.rssOption.name}',
    ].join('\n');
  }

  Map<String, dynamic> toJson() => {
        'cardId': cardId,
        'isVirtual': isVirtual,
        'lastAttached': lastAttached.toIso8601String(),
        'attachCounter': attachCounter,
        'playlist': {
          'name': playlistName,
          'sort': sort.name,
          'repeat': repeat.name,
          'resumeEnabled': resumeEnabled,
          'media': [for (final m in media) m.toJson()],
        },
      };

  static SnapshotCard fromJson(Map<String, dynamic> json) {
    final playlist = json['playlist'] as Map<String, dynamic>? ?? const {};
    final media = playlist['media'] as List<dynamic>? ?? const [];
    return SnapshotCard(
      cardId: json['cardId'] as String,
      isVirtual: json['isVirtual'] as bool? ?? false,
      lastAttached:
          DateTime.tryParse(json['lastAttached'] as String? ?? '') ??
              DateTime.now(),
      attachCounter: (json['attachCounter'] as num?)?.toInt() ?? 0,
      playlistName: playlist['name'] as String? ?? '',
      sort: playlist['sort'] == 'shuffle'
          ? PlaylistSort.shuffle
          : PlaylistSort.inOrder,
      repeat: PlaylistRepeat.fromName(playlist['repeat']),
      resumeEnabled: playlist['resumeEnabled'] as bool? ?? false,
      media: [
        for (var i = 0; i < media.length; i++)
          SnapshotMedia.fromJson(media[i] as Map<String, dynamic>, i)
      ],
    );
  }
}

/// The shareable content of a set: its settings and cards, with audio and
/// covers referenced by content hash. Coupled phones exchange this as their
/// manifest.
class SetSnapshot {
  final KidsModeControls kidsModeControls;
  final double maxVolume;
  final List<SnapshotCard> cards;

  /// sha256 → local path of every file this device can hand out. Only set on
  /// snapshots built with [fromSet]; never serialized.
  final Map<String, String> filePaths;

  const SetSnapshot({
    this.kidsModeControls = KidsModeControls.none,
    this.maxVolume = 1.0,
    this.cards = const [],
    this.filePaths = const {},
  });

  /// Fingerprint of everything a coupled phone would receive. Equal
  /// signatures mean there is nothing to sync.
  String get signature {
    final sortedCards = [...cards]..sort((a, b) => a.key.compareTo(b.key));
    final text = [
      'v1',
      'audio=${kidsModeControls.hasAudioControls}',
      // Only added for the card list, so sets coupled before it existed
      // keep their signatures.
      if (kidsModeControls == KidsModeControls.list) 'controls=list',
      'volume=${maxVolume.toStringAsFixed(1)}',
      for (final c in sortedCards) '#${c.key}\n${c.signature}',
    ].join('\n');
    return crypto.sha256.convert(utf8.encode(text)).toString();
  }

  /// Every file referenced by this snapshot, keyed by hash.
  Map<String, SnapshotFile> get files => {
        for (final c in cards)
          for (final m in c.media) ...{
            if (m.file != null) m.file!.sha256: m.file!,
            if (m.cover != null) m.cover!.sha256: m.cover!,
          }
      };

  Map<String, dynamic> toJson() => {
        // Kept for older app versions, which only know on/off.
        'isAudioControlEnabled': kidsModeControls.hasAudioControls,
        'kidsModeControls': kidsModeControls.name,
        'maxVolume': maxVolume,
        'cards': [for (final c in cards) c.toJson()],
      };

  static SetSnapshot fromJson(Map<String, dynamic> json) => SetSnapshot(
        kidsModeControls: KidsModeControls.fromJson(
            json['kidsModeControls'], json['isAudioControlEnabled']),
        maxVolume: (json['maxVolume'] as num?)?.toDouble() ?? 1.0,
        cards: [
          for (final c in json['cards'] as List<dynamic>? ?? const [])
            SnapshotCard.fromJson(c as Map<String, dynamic>)
        ],
      );

  /// Builds the snapshot of [set] from its in-memory state, hashing its
  /// audio files and their extracted covers.
  static Future<SetSnapshot> fromSet(LautiSet set) async {
    await set.load();
    final filePaths = <String, String>{};

    Future<SnapshotFile?> describe(File? file) async {
      if (file == null) return null;
      final hashed = await FileHasher.hash(file);
      if (hashed == null) return null;
      filePaths[hashed.sha256] = file.path;
      return SnapshotFile(
          sha256: hashed.sha256,
          size: hashed.size,
          ext: p.extension(file.path).toLowerCase());
    }

    final cards = <SnapshotCard>[];
    for (final card in set.cards) {
      final media = <SnapshotMedia>[];
      for (final m in card.playlist.media) {
        final isFile = m.type == LautiMediaType.local ||
            m.type == LautiMediaType.record;
        final audio = isFile && m.url.isNotEmpty ? File(m.url) : null;
        final cover = SubsonicCoverCache.isLocalId(m.coverArtId)
            ? await SubsonicCoverCache.instance.existingFile(m.coverArtId)
            : null;
        media.add(SnapshotMedia(
          position: m.position,
          type: m.type,
          url: isFile ? '' : m.url,
          name: m.name,
          durationInSeconds: m.durationInSeconds,
          rssOption: m.rssOption,
          albumId: m.albumId,
          coverArtId: m.coverArtId,
          artist: m.artist,
          file: await describe(audio),
          cover: await describe(cover),
        ));
      }
      cards.add(SnapshotCard(
        cardId: card.cardId,
        isVirtual: card.isVirtual,
        lastAttached: card.lastAttached,
        attachCounter: card.cardAttachCounter,
        playlistName: card.playlist.name,
        sort: card.playlist.sort,
        repeat: card.playlist.repeat,
        resumeEnabled: card.playlist.resumeEnabled,
        media: media,
      ));
    }
    return SetSnapshot(
      kidsModeControls: set.kidsModeControls,
      maxVolume: set.maxVolume,
      cards: cards,
      filePaths: filePaths,
    );
  }
}

/// How many cards a pull adds, deletes and modifies.
class SetDiff {
  final int added;
  final int deleted;
  final int modified;
  final bool settingsChanged;

  /// Audio files and local covers received.
  final int files;

  const SetDiff({
    this.added = 0,
    this.deleted = 0,
    this.modified = 0,
    this.settingsChanged = false,
    this.files = 0,
  });

  bool get cardsChanged => added > 0 || deleted > 0 || modified > 0;

  bool get isEmpty => !cardsChanged && !settingsChanged && files == 0;

  SetDiff withFiles(int files) => SetDiff(
        added: added,
        deleted: deleted,
        modified: modified,
        settingsChanged: settingsChanged,
        files: files,
      );

  static SetDiff between(SetSnapshot local, SetSnapshot remote) {
    final localCards = {for (final c in local.cards) c.key: c};
    final remoteCards = {for (final c in remote.cards) c.key: c};
    var added = 0, modified = 0;
    for (final entry in remoteCards.entries) {
      final mine = localCards[entry.key];
      if (mine == null) {
        added++;
      } else if (mine.signature != entry.value.signature) {
        modified++;
      }
    }
    final deleted =
        localCards.keys.where((k) => !remoteCards.containsKey(k)).length;
    return SetDiff(
      added: added,
      deleted: deleted,
      modified: modified,
      settingsChanged:
          local.kidsModeControls != remote.kidsModeControls ||
              local.maxVolume.toStringAsFixed(1) !=
                  remote.maxVolume.toStringAsFixed(1),
    );
  }
}

/// sha256 of files, cached in the database by path, size and modification
/// time so unchanged audio isn't re-read on every sync.
class FileHasher {
  static Future<({String sha256, int size})?> hash(File file) async {
    try {
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file) return null;
      final modified = stat.modified.millisecondsSinceEpoch;
      final repo = LautiRepository.instance;
      final cached = await repo.loadFileHash(file.path, stat.size, modified);
      if (cached != null) return (sha256: cached, size: stat.size);
      final digest = await crypto.sha256.bind(file.openRead()).first;
      final sha = digest.toString();
      await repo.saveFileHash(file.path, stat.size, modified, sha);
      return (sha256: sha, size: stat.size);
    } on FileSystemException {
      return null;
    }
  }
}
