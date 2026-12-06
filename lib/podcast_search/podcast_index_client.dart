import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'podcast_index_credentials.dart';

/// One podcast found by [PodcastIndexClient.search].
class PodcastSearchResult {
  final String title;

  /// The RSS feed URL.
  final String url;
  final String author;
  final String imageUrl;

  /// As the feed declares it, e.g. `de`, `en-us`. May be empty.
  final String language;

  const PodcastSearchResult({
    required this.title,
    required this.url,
    this.author = '',
    this.imageUrl = '',
    this.language = '',
  });
}

class PodcastSearchException implements Exception {
  final String message;
  const PodcastSearchException(this.message);

  @override
  String toString() => 'PodcastSearchException: $message';
}

/// Searches podcasts by title on Podcast Index (https://podcastindex.org), an
/// open podcast directory. Requests are signed with the app's API key
/// ([kPodcastIndexKey], [kPodcastIndexSecret]).
class PodcastIndexClient {
  static const _endpoint = 'https://api.podcastindex.org/api/1.0/search/byterm';
  static const _timeout = Duration(seconds: 8);
  static const _maxResults = 25;

  final http.Client _client;
  final String _key;
  final String _secret;
  final DateTime Function() _now;

  PodcastIndexClient({
    http.Client? client,
    String key = kPodcastIndexKey,
    String secret = kPodcastIndexSecret,
    DateTime Function()? now,
  })  : _client = client ?? http.Client(),
        _key = key,
        _secret = secret,
        _now = now ?? DateTime.now;

  static PodcastIndexClient? _instance;

  static PodcastIndexClient get instance => _instance ??= PodcastIndexClient();

  @visibleForTesting
  static set instance(PodcastIndexClient? client) => _instance = client;

  /// False while no API key is configured: the search is then skipped.
  bool get isEnabled => _key.isNotEmpty && _secret.isNotEmpty;

  /// Podcasts whose title matches [query]. Feeds in [preferredLanguage] (an
  /// ISO-639-1 code like `de`) come first; otherwise the directory's order is
  /// kept. Returns an empty list when the search is disabled. Throws
  /// [PodcastSearchException] when the request fails.
  Future<List<PodcastSearchResult>> search(String query,
      {String? preferredLanguage}) async {
    final q = query.trim();
    if (q.isEmpty || !isEnabled) return const [];

    final date = (_now().millisecondsSinceEpoch ~/ 1000).toString();
    final uri = Uri.parse(_endpoint)
        .replace(queryParameters: {'q': q, 'max': '$_maxResults'});
    final http.Response response;
    try {
      response = await _client.get(uri, headers: {
        'User-Agent': 'Lauti (+https://github.com/development-lauti/code)',
        'X-Auth-Key': _key,
        'X-Auth-Date': date,
        'Authorization': authorizationFor(_key, _secret, date),
      }).timeout(_timeout);
    } catch (e) {
      throw PodcastSearchException('$e');
    }
    if (response.statusCode != 200) {
      throw PodcastSearchException('HTTP ${response.statusCode}');
    }

    final List<dynamic> feeds;
    try {
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      feeds = (body as Map<String, dynamic>)['feeds'] as List<dynamic>? ?? [];
    } catch (e) {
      throw PodcastSearchException('bad response: $e');
    }

    final results = <PodcastSearchResult>[];
    for (final f in feeds.whereType<Map<String, dynamic>>()) {
      final url = (f['url'] as String? ?? '').trim();
      final dead = f['dead'];
      if (url.isEmpty || (dead is num && dead != 0)) continue;
      final artwork = (f['artwork'] as String? ?? '').trim();
      results.add(PodcastSearchResult(
        title: (f['title'] as String? ?? '').trim(),
        url: url,
        author: (f['author'] as String? ?? '').trim(),
        imageUrl:
            artwork.isNotEmpty ? artwork : (f['image'] as String? ?? '').trim(),
        language: (f['language'] as String? ?? '').trim(),
      ));
    }

    final lang = preferredLanguage?.toLowerCase();
    if (lang == null || lang.isEmpty) return results;
    bool matches(PodcastSearchResult r) =>
        r.language.toLowerCase().startsWith(lang);
    // Stable: matching languages first, each group in the directory's order.
    return [...results.where(matches), ...results.where((r) => !matches(r))];
  }

  /// The `Authorization` header Podcast Index expects:
  /// hex SHA-1 of key + secret + the `X-Auth-Date` value.
  @visibleForTesting
  static String authorizationFor(String key, String secret, String date) =>
      sha1.convert(utf8.encode('$key$secret$date')).toString();
}
