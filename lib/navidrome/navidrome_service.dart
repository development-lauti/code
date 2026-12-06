import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class NavidromeSong {
  final String id;
  final String title;
  final String artist;
  final String album;
  final String albumId;
  final String coverArt;
  final int durationSeconds;

  const NavidromeSong({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    this.albumId = '',
    this.coverArt = '',
    this.durationSeconds = 0,
  });
}

class NavidromeService {
  static const _keyUrl = 'navidrome_url';
  static const _keyUser = 'navidrome_user';
  static const _keyPass = 'navidrome_pass';
  static const _keyEverConnected = 'navidrome_ever_connected';
  static const _keyCacheEnabled = 'navidrome_cache_enabled';

  static NavidromeService? _instance;
  static NavidromeService get instance => _instance ??= NavidromeService._();
  NavidromeService._();

  String _serverUrl = '';
  String _username = '';
  String _password = '';
  bool _hasEverConnected = false;
  bool _isCacheEnabled = false;

  bool get isConfigured =>
      _serverUrl.isNotEmpty && _username.isNotEmpty && _password.isNotEmpty;

  bool get hasEverConnected => _hasEverConnected;

  /// Whether music server songs are downloaded and kept on the device (see
  /// `SubsonicCache`). Off by default.
  bool get isCacheEnabled => _isCacheEnabled;

  String get serverUrl => _serverUrl;
  String get username => _username;
  String get password => _password;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _serverUrl = prefs.getString(_keyUrl) ?? '';
    _username = prefs.getString(_keyUser) ?? '';
    _password = prefs.getString(_keyPass) ?? '';
    _hasEverConnected = prefs.getBool(_keyEverConnected) ?? false;
    _isCacheEnabled = prefs.getBool(_keyCacheEnabled) ?? false;
  }

  Future<void> setCacheEnabled(bool enabled) async {
    _isCacheEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyCacheEnabled, enabled);
  }

  Future<void> save(String url, String user, String pass) async {
    _serverUrl = url.trimRight().replaceAll(RegExp(r'/$'), '');
    _username = user.trim();
    _password = pass;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyUrl, _serverUrl);
    await prefs.setString(_keyUser, _username);
    await prefs.setString(_keyPass, _password);
  }

  Map<String, String> _authParams() {
    final salt = _randomSalt();
    final token = md5.convert(utf8.encode(_password + salt)).toString();
    return {
      'u': _username,
      't': token,
      's': salt,
      'v': '1.16.1',
      'c': 'lauti',
      'f': 'json',
    };
  }

  String _randomSalt([int length = 8]) {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final rng = Random.secure();
    return List.generate(length, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  String getStreamUrl(String songId) {
    final params = {
      ..._authParams(),
      'id': songId,
      'format': 'mp3',
      'maxBitRate': '320',
    };
    final query = params.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');
    return '$_serverUrl/rest/stream?$query';
  }

  Future<List<NavidromeSong>> search(String query) async {
    if (!isConfigured || query.trim().isEmpty) return [];
    final params = {
      ..._authParams(),
      'query': query.trim(),
      'songCount': '30',
      'albumCount': '0',
      'artistCount': '0',
    };
    final uri = Uri.parse('$_serverUrl/rest/search3').replace(queryParameters: params);
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return [];
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final root = json['subsonic-response'] as Map<String, dynamic>?;
      if (root == null || root['status'] != 'ok') return [];
      final searchResult = root['searchResult3'] as Map<String, dynamic>?;
      if (searchResult == null) return [];
      final songs = searchResult['song'] as List<dynamic>? ?? [];
      return songs.map((s) => NavidromeSong(
            id: s['id'] as String,
            title: s['title'] as String? ?? '',
            artist: s['artist'] as String? ?? '',
            album: s['album'] as String? ?? '',
            albumId: s['albumId'] as String? ?? '',
            coverArt: s['coverArt'] as String? ?? '',
            durationSeconds: (s['duration'] as num?)?.toInt() ?? 0,
          )).toList();
    } catch (_) {
      return [];
    }
  }

  /// Duration (seconds), album id, cover art id and artist of a single song,
  /// or null if the server can't be reached. Used to backfill items saved
  /// before these were stored.
  Future<({int duration, String albumId, String coverArt, String artist})?>
      fetchSongInfo(
      String songId) async {
    if (!isConfigured) return null;
    final params = {..._authParams(), 'id': songId};
    final uri = Uri.parse('$_serverUrl/rest/getSong').replace(queryParameters: params);
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final root = json['subsonic-response'] as Map<String, dynamic>?;
      if (root == null || root['status'] != 'ok') return null;
      final song = root['song'] as Map<String, dynamic>?;
      if (song == null) return null;
      return (
        duration: (song['duration'] as num?)?.toInt() ?? 0,
        albumId: song['albumId'] as String? ?? '',
        coverArt: song['coverArt'] as String? ?? '',
        artist: song['artist'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }

  /// Downloads the song's stream into [target]. Writes to a `.part` file
  /// first and renames on success, so a partial download is never used.
  Future<bool> downloadSong(String songId, File target) async {
    if (!isConfigured) return false;
    return _download(Uri.parse(getStreamUrl(songId)), target);
  }

  /// Downloads the cover image [coverArtId] (as returned by `search3` /
  /// `getSong`) into [target], scaled server-side to [size] pixels.
  Future<bool> downloadCoverArt(String coverArtId, File target,
      {int size = 256}) async {
    if (!isConfigured) return false;
    final params = {..._authParams(), 'id': coverArtId, 'size': '$size'};
    final uri = Uri.parse('$_serverUrl/rest/getCoverArt')
        .replace(queryParameters: params);
    return _download(uri, target);
  }

  Future<bool> _download(Uri uri, File target) async {
    final partFile = File('${target.path}.part');
    final client = http.Client();
    try {
      final response = await client.send(http.Request('GET', uri));
      if (response.statusCode != 200) return false;
      final contentType = response.headers['content-type'] ?? '';
      // Subsonic reports errors (e.g. unknown id) as a 200 with a JSON/XML body.
      if (contentType.contains('json') || contentType.contains('xml')) {
        return false;
      }
      await response.stream.pipe(partFile.openWrite());
      await partFile.rename(target.path);
      return true;
    } catch (_) {
      return false;
    } finally {
      client.close();
      if (await partFile.exists()) {
        await partFile.delete();
      }
    }
  }

  Future<bool> testConnection() async {
    if (!isConfigured) return false;
    final params = _authParams();
    final uri = Uri.parse('$_serverUrl/rest/ping').replace(queryParameters: params);
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return false;
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final root = json['subsonic-response'] as Map<String, dynamic>?;
      final ok = root?['status'] == 'ok';
      if (ok && !_hasEverConnected) {
        _hasEverConnected = true;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_keyEverConnected, true);
      }
      return ok;
    } catch (_) {
      return false;
    }
  }
}
