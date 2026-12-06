import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti_media.dart' show LautiRssOptionDisplay;
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/podcast_search/podcast_index_client.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'package:lauti/widgets/lauti_bottom_sheet.dart';

/// Result of [LautiRssSheet]: the feed URL to add, an optional title the user
/// picked from the suggestions, and the latest/random play option.
class RssSheetResult {
  final String url;
  final String title;
  final LautiRssOption option;

  const RssSheetResult({
    required this.url,
    required this.title,
    required this.option,
  });
}

/// Opens the sheet; resolves to null when cancelled.
Future<RssSheetResult?> showRssSheet(BuildContext context) =>
    showLautiSheet<RssSheetResult>(context,
        fullHeight: true, builder: (_) => const LautiRssSheet());

/// "Add RSS feed" bottom sheet. As the user types a URL or a title, it suggests
/// matching feeds the user added earlier ("Added before", with the cover of
/// a podcast item using that feed). A typed title is also searched online on
/// Podcast Index ([PodcastIndexClient]); those results follow under "Found
/// online". Same interaction as the music-server track search.
class LautiRssSheet extends StatefulWidget {
  const LautiRssSheet({super.key});

  @override
  State<LautiRssSheet> createState() => _LautiRssSheetState();
}

class _LautiRssSheetState extends State<LautiRssSheet> {
  final _titleController = TextEditingController();
  final _urlController = TextEditingController();
  LautiRssOption _option = LautiRssOption.latest;
  List<FeedRecord> _suggestions = [];
  List<PodcastSearchResult> _online = [];
  bool _onlineLoading = false;
  bool _onlineFailed = false;
  Timer? _debounce;
  Timer? _onlineDebounce;

  /// Bumped per online query, so a late response for an older query is
  /// dropped.
  int _onlineRequest = 0;

  static const _minOnlineQueryLength = 3;

  @override
  void dispose() {
    _debounce?.cancel();
    _onlineDebounce?.cancel();
    _titleController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () => _search(query));
  }

  void _onTitleChanged(String query) {
    _onQueryChanged(query);
    _onlineDebounce?.cancel();
    final q = query.trim();
    if (q.length < _minOnlineQueryLength ||
        !PodcastIndexClient.instance.isEnabled) {
      _onlineRequest++;
      setState(() {
        _online = [];
        _onlineLoading = false;
        _onlineFailed = false;
      });
      return;
    }
    _onlineDebounce =
        Timer(const Duration(milliseconds: 600), () => _searchOnline(q));
  }

  Future<void> _search(String query) async {
    final results = await LautiRepository.instance.searchFeeds(query);
    if (mounted) setState(() => _suggestions = results);
  }

  Future<void> _searchOnline(String query) async {
    final request = ++_onlineRequest;
    final language = Localizations.localeOf(context).languageCode;
    setState(() {
      _onlineLoading = true;
      _onlineFailed = false;
    });
    List<PodcastSearchResult> results = [];
    var failed = false;
    try {
      results = await PodcastIndexClient.instance
          .search(query, preferredLanguage: language);
    } on PodcastSearchException catch (e) {
      debugPrint('podcast search failed: $e');
      failed = true;
    }
    if (!mounted || request != _onlineRequest) return;
    setState(() {
      _online = results;
      _onlineLoading = false;
      _onlineFailed = failed;
    });
  }

  void _applySuggestion(FeedRecord feed) =>
      _apply(title: feed.name, url: feed.url);

  void _apply({required String title, required String url}) {
    _debounce?.cancel();
    _onlineDebounce?.cancel();
    _onlineRequest++;
    _titleController.text = title;
    _urlController.text = url;
    setState(() {
      _suggestions = [];
      _online = [];
      _onlineLoading = false;
      _onlineFailed = false;
    });
  }

  void _submit() {
    // The field wraps long URLs over several lines; drop any whitespace.
    final url = _urlController.text.replaceAll(RegExp(r'\s'), '');
    if (url.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pop(RssSheetResult(
      url: url,
      title: _titleController.text.trim(),
      option: _option,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LautiSheetTitle(l10n.textRssFeedShort),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            controller: _titleController,
            autofocus: true,
            decoration: InputDecoration(
              labelText: l10n.textTitle,
              hintText: l10n.textRssTitleHint,
            ),
            onChanged: _onTitleChanged,
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            controller: _urlController,
            keyboardType: TextInputType.multiline,
            minLines: 1,
            maxLines: 5,
            decoration: InputDecoration(
              labelText: l10n.textEnterUrl,
              hintText: 'https://example.com/rss-feed.xml',
            ),
            onChanged: (v) => _onQueryChanged(v.replaceAll(RegExp(r'\s'), '')),
          ),
        ),
        // Takes all remaining space so the options and buttons stay at the
        // bottom; suggestions scroll inside it.
        Expanded(child: _buildResults(context, l10n)),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: RadioGroup<LautiRssOption>(
            groupValue: _option,
            onChanged: (value) => setState(() => _option = value!),
            child: Row(
              children: [
                Expanded(
                  child: RadioListTile<LautiRssOption>(
                    contentPadding: EdgeInsets.zero,
                    title: _optionTitle(LautiRssOption.latest, l10n),
                    value: LautiRssOption.latest,
                  ),
                ),
                Expanded(
                  child: RadioListTile<LautiRssOption>(
                    contentPadding: EdgeInsets.zero,
                    title: _optionTitle(LautiRssOption.random, l10n),
                    value: LautiRssOption.random,
                  ),
                ),
              ],
            ),
          ),
        ),
        LautiSheetActions(confirmLabel: l10n.buttonAdd, onConfirm: _submit),
      ],
    );
  }

  Widget _optionTitle(LautiRssOption option, AppLocalizations l10n) => Row(
        children: [
          Icon(option.icon, size: 18),
          const SizedBox(width: 6),
          Flexible(child: Text(option.label(l10n)!)),
        ],
      );

  Widget _buildResults(BuildContext context, AppLocalizations l10n) {
    final known = _suggestions.map((f) => f.url).toSet();
    final online = _online.where((r) => !known.contains(r.url)).toList();
    final showOnline = _onlineLoading || _onlineFailed || online.isNotEmpty;
    final theme = Theme.of(context);
    Widget header(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
          child: Text(text,
              style: theme.textTheme.labelMedium
                  ?.copyWith(color: theme.colorScheme.primary)),
        );
    return ListView(
      padding: const EdgeInsets.only(top: 8),
      children: [
        if (_suggestions.isNotEmpty) header(l10n.textRssKnownHeader),
        for (final feed in _suggestions)
          ListTile(
            dense: true,
            leading: _FeedCover(feed.imageUrl),
            title:
                Text(feed.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () => _applySuggestion(feed),
          ),
        if (showOnline) ...[
          header(l10n.textRssOnlineResultsHeader),
          if (_onlineLoading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (_onlineFailed)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Text(l10n.textRssOnlineSearchUnavailable,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ),
          for (final result in online)
            ListTile(
              dense: true,
              leading: _FeedCover(result.imageUrl),
              title: Text(result.title,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                  result.author.isNotEmpty ? result.author : result.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              onTap: () => _apply(title: result.title, url: result.url),
            ),
        ],
      ],
    );
  }
}

/// Artwork of a feed suggestion, or the RSS icon if there is none or it
/// fails to load.
class _FeedCover extends StatelessWidget {
  final String url;
  const _FeedCover(this.url);

  static const _size = 40.0;

  @override
  Widget build(BuildContext context) {
    const fallback = SizedBox(
        width: _size, height: _size, child: Icon(Icons.rss_feed));
    if (url.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Image.network(
        url,
        width: _size,
        height: _size,
        fit: BoxFit.cover,
        cacheWidth: 120,
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }
}
