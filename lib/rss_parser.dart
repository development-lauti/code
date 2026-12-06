import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

/// Modify indicator enum
enum LautiModifyIndicator { none, insert, update, delete }

/// Represents a single RSS item
class RssItem {
  final String? title;
  final String? link;
  final String? enclosureUrl;
  final DateTime? pubDate;

  RssItem({
    this.title,
    this.link,
    this.enclosureUrl,
    this.pubDate,
  });
}

/// Custom RSS feed parser and manager
class CustomRssFeed {
  final String url;
  String _name = '';
  String _imageUrl = '';
  int _position = 0;
  LautiModifyIndicator _modifyIndicator = LautiModifyIndicator.none;
  final List<void Function()> _functionsOnModify = [];

  CustomRssFeed({required this.url});

  String get name => _name;

  /// Cover image of the feed (set by [loadNameFromRssFeed]); empty if none.
  String get imageUrl => _imageUrl;
  int get position => _position;
  LautiModifyIndicator get modifyIndicator => _modifyIndicator;

  /// The channel's cover image: `<itunes:image href>`, else `<image><url>`.
  /// Empty if the feed has none or it isn't an http(s) URL.
  @visibleForTesting
  static String channelImageUrl(XmlElement channel) {
    final itunes = channel.findElements('itunes:image').firstOrNull;
    final candidate = itunes?.getAttribute('href') ??
        channel.getElement('image')?.getElement('url')?.innerText;
    final value = candidate?.trim() ?? '';
    return value.startsWith('http://') || value.startsWith('https://')
        ? value
        : '';
  }

  /// Helper to parse pubDate in multiple formats
  DateTime? _parseDate(String? date) {
    if (date == null) return null;
    try {
      return DateTime.parse(date); // ISO8601
    } catch (_) {
      try {
        return HttpDate.parse(date); // RFC822
      } catch (_) {
        return null;
      }
    }
  }

  /// Fetch RSS feed items
  Future<List<RssItem>> _fetchItems() async {
    final response = await http.get(Uri.parse(url));
    if (response.statusCode != 200) {
      throw Exception('Failed to fetch RSS feed');
    }

    final document = XmlDocument.parse(response.body);
    final channel = document.findAllElements('channel').first;
    final items = channel.findElements('item');

    return items.map((item) {
      final enclosure = item.findElements('enclosure').firstOrNull;
      final pubDateStr = item.getElement('pubDate')?.innerText;
      return RssItem(
        title: item.getElement('title')?.innerText,
        link: item.getElement('link')?.innerText,
        enclosureUrl: enclosure?.getAttribute('url'),
        pubDate: _parseDate(pubDateStr),
      );
    }).toList();
  }

  /// Get latest episode URL (newest pubDate first)
  Future<String?> getLatestEpisodeUrl() async =>
      (await getLatestEpisode())?.enclosureUrl;

  /// The newest episode (by pubDate), or null for an empty feed.
  Future<RssItem?> getLatestEpisode() async {
    final items = await _fetchItems();
    if (items.isEmpty) return null;

    items.sort((a, b) {
      final aDate = a.pubDate ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bDate = b.pubDate ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bDate.compareTo(aDate);
    });

    return items.first;
  }

  /// Get a random episode URL
  Future<String?> getRandomEpisodeUrl() async =>
      (await getRandomEpisode())?.enclosureUrl;

  /// A random episode, or null for an empty feed.
  Future<RssItem?> getRandomEpisode() async {
    final items = await _fetchItems();
    if (items.isEmpty) return null;
    return items[Random().nextInt(items.length)];
  }

  /// Load feed title asynchronously
  Future<void> loadNameFromRssFeed() async {
    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final document = XmlDocument.parse(response.body);
        final channel = document.findAllElements('channel').first;
        _name = channel.getElement('title')?.innerText ?? '';
        _imageUrl = channelImageUrl(channel);
      } else {
        _name = '';
        _imageUrl = '';
      }
    } catch (_) {
      _name = '';
      _imageUrl = '';
    } finally {
      _runCallbackOnAsyncModifyCompleted();
    }
  }

  /// Set position
  set position(int newPosition) {
    _position = newPosition;
    _markAsModified();
  }

  /// Mark as deleted
  void markAsDeleted() {
    if (_modifyIndicator == LautiModifyIndicator.insert) {
      _modifyIndicator = LautiModifyIndicator.none;
      return;
    }
    _modifyIndicator = LautiModifyIndicator.delete;
  }

  void _markAsModified() {
    if (_modifyIndicator != LautiModifyIndicator.none) return;
    _modifyIndicator = LautiModifyIndicator.update;
  }

  /// Register callback after async modification
  void onAsyncModifyCompleted(void Function() function) {
    _functionsOnModify.add(function);
  }

  void unregisterOnModify(void Function() function) {
    _functionsOnModify.remove(function);
  }

  void _runCallbackOnAsyncModifyCompleted() {
    for (final function in _functionsOnModify) {
      try {
        function();
      } catch (_) {}
    }
  }
}

/// Extension helper to safely get first element or null
extension FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull => isEmpty ? null : first;
}
