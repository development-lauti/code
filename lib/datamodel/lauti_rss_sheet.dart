import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/l10n/app_localizations.dart';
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
/// matching feeds remembered from earlier (and the curated defaults) in a
/// dropdown list — same interaction as the music-server track search.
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
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _titleController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () => _search(query));
  }

  Future<void> _search(String query) async {
    final results = await LautiRepository.instance.searchFeeds(query);
    if (mounted) setState(() => _suggestions = results);
  }

  void _applySuggestion(FeedRecord feed) {
    _titleController.text = feed.name;
    _urlController.text = feed.url;
    setState(() => _suggestions = []);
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
            onChanged: _onQueryChanged,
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
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(top: 8),
            itemCount: _suggestions.length,
            itemBuilder: (context, index) {
              final feed = _suggestions[index];
              return ListTile(
                dense: true,
                leading: const Icon(Icons.rss_feed),
                title: Text(feed.name,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(feed.url,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () => _applySuggestion(feed),
              );
            },
          ),
        ),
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
                    title: Text(l10n.textLatestShort),
                    value: LautiRssOption.latest,
                  ),
                ),
                Expanded(
                  child: RadioListTile<LautiRssOption>(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.textRandomShort),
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
}
