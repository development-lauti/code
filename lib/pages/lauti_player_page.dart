import 'dart:async';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/lauti_tile.dart'
    show CoverArtAvatar, LautiEmptyState, LautiSectionHeader, RowChevron;
import 'package:lauti/relative_time_util.dart';
import 'package:lauti/stats/stats_service.dart';

/// Whether the playlist behind a History row still matches what was played.
/// Absence from [_HistoryWidgetState._playlistStatus] means unchanged, or
/// unknown (a legacy row with no stored signature).
enum HistoryPlaylistStatus { changed, deleted }

class LautiPlayerPage extends StatefulWidget {
  final Lauti lauti;

  const LautiPlayerPage({super.key, required this.lauti});

  @override
  State<LautiPlayerPage> createState() => _LautiPlayerPageState();
}

class _LautiPlayerPageState extends State<LautiPlayerPage> {
  @override
  void initState() {
    super.initState();
    widget.lauti.chooseSet('');
  }

  @override
  Widget build(BuildContext context) {
    return HistoryWidget(lauti: widget.lauti);
  }
}

class HistoryWidget extends StatefulWidget {
  final Lauti lauti;

  const HistoryWidget({super.key, required this.lauti});

  @override
  State<HistoryWidget> createState() => _HistoryWidgetState();
}

class _HistoryWidgetState extends State<HistoryWidget> {
  static const int _pageSize = 10;
  int _visibleCount = _pageSize;
  final _scrollController = ScrollController();
  Timer? _refreshTimer;

  /// Per-playlist "changed" / "deleted" flags, keyed by `playlistId`, filled
  /// asynchronously by [_recomputeStatuses] (build() is synchronous, resolving
  /// a playlist needs an awaited `set.load()`).
  Map<int, HistoryPlaylistStatus> _playlistStatus = {};
  int _statusToken = 0;

  /// Album cover ids of the live playlists behind the visible rows, keyed by
  /// `playlistId`, filled alongside [_playlistStatus].
  Map<int, String> _coverArtIds = {};

  String? _coverArtIdFor(HistoryEntry entry) =>
      _coverArtIds[entry.playlistId] ?? entry.playlist?.singleAlbumCoverArtId;

  @override
  void initState() {
    super.initState();
    widget.lauti.history.onModify(_onHistoryChanged);
    StatsService.instance.onModify(_onHistoryChanged);
    _scrollController.addListener(_onScroll);
    _refreshTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
    unawaited(_recomputeStatuses());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    widget.lauti.history.offModify(_onHistoryChanged);
    StatsService.instance.offModify(_onHistoryChanged);
    super.dispose();
  }

  void _onScroll() {
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 200) {
      setState(() => _visibleCount += _pageSize);
      unawaited(_recomputeStatuses());
    }
  }

  void _onHistoryChanged() {
    if (mounted) setState(() {});
    unawaited(_recomputeStatuses());
  }

  /// Resolves the live playlist a history entry points at, by id — mirrors the
  /// lookup in [_resolveAndNavigate] but never falls back to `entry.playlist`,
  /// so a since-deleted card is detected for live entries too. Returns null
  /// when no card with that id exists in the set any more.
  Future<LautiPlaylist?> _resolvePlaylist(HistoryEntry entry) async {
    final set = widget.lauti.getOrCreateSet(entry.setId);
    await set.load();
    return set.cards
        .where((c) => c.cardId == entry.cardId)
        .firstOrNull
        ?.playlist;
  }

  /// Recomputes [_playlistStatus] for the currently visible rows (Top 5 +
  /// the deduped Last Played slice). Cheap: `set.load()` is a no-op after the
  /// first call and the working set is small. The `mapEquals` guard keeps this
  /// from looping through `_onHistoryChanged`.
  Future<void> _recomputeStatuses() async {
    final token = ++_statusToken;
    final entries = _thisWeek();

    final wanted = <int, HistoryEntry>{};
    for (final item in _topFiveThisWeek()) {
      wanted.putIfAbsent(item.entry.playlistId, () => item.entry);
    }
    final seen = <int>{};
    for (final entry in entries) {
      if (!seen.add(entry.playlistId)) continue;
      wanted.putIfAbsent(entry.playlistId, () => entry);
      if (seen.length >= _visibleCount) break;
    }

    final next = <int, HistoryPlaylistStatus>{};
    final nextCovers = <int, String>{};
    for (final entry in wanted.values) {
      final playlist = await _resolvePlaylist(entry);
      if (playlist == null) {
        next[entry.playlistId] = HistoryPlaylistStatus.deleted;
        continue;
      }
      final coverArtId = playlist.singleAlbumCoverArtId;
      if (coverArtId != null) nextCovers[entry.playlistId] = coverArtId;
      final signature = entry.contentSignature;
      if (!signature.startsWith('v1')) continue; // legacy / unknown
      if (playlist.contentSignature() != signature) {
        next[entry.playlistId] = HistoryPlaylistStatus.changed;
      }
    }

    if (!mounted || token != _statusToken) return;
    if (!mapEquals(next, _playlistStatus) ||
        !mapEquals(nextCovers, _coverArtIds)) {
      setState(() {
        _playlistStatus = next;
        _coverArtIds = nextCovers;
      });
    }
  }

  /// Plays of the last 7 days, newest first. Both Top 5 and Last Played
  /// only cover this week.
  List<HistoryEntry> _thisWeek() {
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    return widget.lauti.history.entries
        .where((e) => e.playedAt.isAfter(cutoff))
        .toList();
  }

  List<({HistoryEntry entry, int count})> _topFiveThisWeek() {
    final counts = <int, int>{};
    final representative = <int, HistoryEntry>{};
    for (final entry in _thisWeek()) {
      counts[entry.playlistId] = (counts[entry.playlistId] ?? 0) + 1;
      representative.putIfAbsent(entry.playlistId, () => entry);
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted
        .take(5)
        .map((e) => (entry: representative[e.key]!, count: e.value))
        .toList();
  }

  Future<void> _resolveAndNavigate(
      BuildContext context, HistoryEntry entry) async {
    final playlist = entry.playlist ?? await _resolvePlaylist(entry);
    if (playlist != null && context.mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (context) => PlaylistWidget(playlist: playlist)),
      );
      if (mounted) setState(() {});
      // The user may have edited the playlist while it was open.
      unawaited(_recomputeStatuses());
    }
  }

  String _formatPlaybackDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    if (duration.inHours > 0) {
      return '${duration.inHours}:$minutes:$seconds h';
    }
    return '$minutes:$seconds min';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final entries = _thisWeek();
    final statsSection = StatsService.instance.totalCardsPlayed > 0
        ? _StatsSection(formatDuration: _formatPlaybackDuration)
        : null;

    if (entries.isEmpty) {
      // Something was played before, just not this week.
      final playedBefore =
          statsSection != null || widget.lauti.history.entries.isNotEmpty;
      // The stats are pinned on top; the image stays where it is on a page
      // without them, unless it would run into them.
      return LautiEmptyState(
        imageAsset: 'assets/images/NoHistoryYet.png',
        message: playedBefore ? l10n.historyNothingThisWeek : l10n.historyEmpty,
        header: statsSection,
      );
    }

    final topFive = _topFiveThisWeek();
    // Deduplicate by playlistId — keep only the most recent play per playlist.
    // entries is already sorted newest-first, so first occurrence wins.
    final seen = <int>{};
    final dedupedEntries =
        entries.where((e) => seen.add(e.playlistId)).toList();
    final visibleEntries = dedupedEntries.take(_visibleCount).toList();

    return ListView(
      controller: _scrollController,
      children: [
        if (statsSection != null) statsSection,
        if (topFive.isNotEmpty) ...[
          LautiSectionHeader(l10n.textTopPlayedThisWeek),
          ...topFive.map((item) => _HistoryItem(
                cardId: item.entry.cardId,
                coverArtId: _coverArtIdFor(item.entry),
                title: item.entry.displayName.isNotEmpty
                    ? item.entry.displayName
                    : l10n.unnamedPlaylist,
                detail: '${item.count}',
                detailIcon: Icons.play_circle_outline,
                status: _playlistStatus[item.entry.playlistId],
                onTap: () => _resolveAndNavigate(context, item.entry),
              )),
        ],
        LautiSectionHeader(l10n.textLastPlayed),
        ...visibleEntries.map((entry) => _HistoryItem(
              cardId: entry.cardId,
              coverArtId: _coverArtIdFor(entry),
              title: entry.displayName.isNotEmpty
                  ? entry.displayName
                  : l10n.unnamedPlaylist,
              detail: formatRelativeTime(context, entry.playedAt),
              detailIcon: Icons.access_time,
              status: _playlistStatus[entry.playlistId],
              onTap: () => _resolveAndNavigate(context, entry),
            )),
      ],
    );
  }
}

class _HistoryItem extends StatelessWidget {
  final String cardId;
  final String? coverArtId;
  final String title;
  final String detail;
  final IconData detailIcon;
  final HistoryPlaylistStatus? status;
  final VoidCallback onTap;

  const _HistoryItem({
    required this.cardId,
    this.coverArtId,
    required this.title,
    required this.detail,
    required this.detailIcon,
    this.status,
    required this.onTap,
  });

  /// A deleted card's playlist can't be opened: no chevron, no tap.
  @override
  Widget build(BuildContext context) {
    final canOpen = status != HistoryPlaylistStatus.deleted;
    return Material(
      child: InkWell(
        onTap: canOpen ? onTap : null,
        child: Padding(
          padding: EdgeInsets.only(
              left: 16, right: canOpen ? 8 : 16, top: 10, bottom: 10),
          child: Row(
            children: [
              CoverArtAvatar(cardId, coverArtId: coverArtId),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        overflow: TextOverflow.ellipsis,
                      ),
                      maxLines: 1,
                    ),
                    const SizedBox(height: 6),
                    _buildDetailRow(context),
                  ],
                ),
              ),
              if (canOpen) const RowChevron(height: 60),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(BuildContext context) {
    if (status == null) return CardProperty(detail, detailIcon);
    final l10n = AppLocalizations.of(context)!;
    final label = status == HistoryPlaylistStatus.deleted
        ? l10n.historyPlaylistDeleted
        : l10n.historyPlaylistChanged;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CardProperty(detail, detailIcon),
        Text('  •  $label'),
      ],
    );
  }
}

/// Lifetime stats — total cards played and total playback time — shown at the top of the History tab, above "Top 5" / "Last
/// Played". Sourced from StatsService, which (unlike History) never prunes.
class _StatsSection extends StatelessWidget {
  final String Function(Duration) formatDuration;

  const _StatsSection({required this.formatDuration});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final stats = StatsService.instance;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LautiSectionHeader(l10n.textYourStats),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: _StatTile(
                  value: '${stats.totalCardsPlayed}',
                  caption: l10n.statsCardsPlayed,
                ),
              ),
              Expanded(
                child: _StatTile(
                  value: formatDuration(stats.totalPlaybackDuration),
                  caption: l10n.statsPlaybackTime,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  final String value;
  final String caption;

  const _StatTile({required this.value, required this.caption});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            caption,
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.6),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
