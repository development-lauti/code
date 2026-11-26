import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/navidrome/navidrome_service.dart';
import 'package:lauti/widgets/lauti_bottom_sheet.dart';

/// Opens the search sheet; resolves to the chosen song, or null.
Future<NavidromeSong?> showNavidromeSearchSheet(BuildContext context) =>
    showLautiSheet<NavidromeSong>(context,
        fullHeight: true, builder: (_) => const NavidromeSearchSheet());

class NavidromeSearchSheet extends StatefulWidget {
  const NavidromeSearchSheet({super.key});

  @override
  State<NavidromeSearchSheet> createState() => _NavidromeSearchSheetState();
}

class _NavidromeSearchSheetState extends State<NavidromeSearchSheet> {
  final _controller = TextEditingController();
  List<NavidromeSong> _results = [];
  bool _loading = false;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    _debounce?.cancel();
    if (query.trim().isEmpty) {
      setState(() => _results = []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), () => _search(query));
  }

  Future<void> _search(String query) async {
    setState(() => _loading = true);
    final results = await NavidromeService.instance.search(query);
    if (mounted) {
      setState(() {
        _results = results;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LautiSheetTitle(l10n.textMusicServer),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            controller: _controller,
            autofocus: true,
            decoration: InputDecoration(
              hintText: l10n.textNavidromeSearch,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : null,
              border: const OutlineInputBorder(),
            ),
            onChanged: _onSearchChanged,
          ),
        ),
        const SizedBox(height: 8),
        if (_results.isEmpty && !_loading)
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _controller.text.isEmpty
                      ? l10n.textNavidromeSearch
                      : l10n.textNavidromeNoResults,
                  style: TextStyle(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.5)),
                ),
              ),
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.only(top: 8),
              itemCount: _results.length,
              itemBuilder: (context, index) {
                final song = _results[index];
                return ListTile(
                  leading: const Icon(Icons.music_note),
                  title: Text(song.title,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${song.artist} · ${song.album}',
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.of(context).pop(song),
                );
              },
            ),
          ),
        const LautiSheetActions(),
      ],
    );
  }
}
