import 'dart:async';
import 'dart:core';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:lauti/card_id_settings.dart';
import 'package:lauti/datamodel/lauti_audio.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti_media.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/lauti_tile.dart';
import 'package:lauti/storage/lauti_repository.dart';

class LautiCard {
  final LautiSet set;
  String _cardId;
  bool _isVirtual;
  LautiPlaylist? _playlist;
  DateTime _lastAttached;
  int _cardAttachCounter = 0;
  bool _isPersistedToDb = false;

  /// The UID of the card's NFC tag, or a random id while it [isVirtual].
  String get cardId => _cardId;

  /// Whether the card has no NFC tag. [linkToTag] makes it a physical card,
  /// [unlinkFromTag] a virtual one again.
  bool get isVirtual => _isVirtual;

  LautiCard({required this.set, required String cardId, bool isVirtual = false})
      : _cardId = cardId,
        _isVirtual = isVirtual,
        _lastAttached = DateTime.now();

  /// A new card without a tag.
  factory LautiCard.createVirtual({required LautiSet set}) =>
      LautiCard.create(set: set, cardId: _newVirtualId(), isVirtual: true);

  /// Random, so virtual cards of different phones don't clash when their sets
  /// are coupled.
  static String _newVirtualId() {
    final random = Random.secure();
    final id = [
      for (var i = 0; i < 8; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0')
    ].join();
    return 'virtual-$id';
  }

  factory LautiCard.create(
      {required LautiSet set, required String cardId, bool isVirtual = false}) {
    final card = LautiCard(set: set, cardId: cardId, isVirtual: isVirtual);
    card._lastAttached = DateTime.now();
    card._playlist = LautiPlaylist(
      card: card,
      playlistId: DateTime.now().millisecondsSinceEpoch,
    );
    return card;
  }

  factory LautiCard.fromRecord({
    required LautiSet set,
    required CardRecord record,
  }) {
    final card =
        LautiCard(set: set, cardId: record.cardId, isVirtual: record.isVirtual);
    card._lastAttached = record.lastAttached;
    card._cardAttachCounter = record.cardAttachCounter;
    card._isPersistedToDb = true;
    return card;
  }

  void setPlaylist(LautiPlaylist playlist) {
    _playlist = playlist;
  }

  LautiPlaylist get playlist {
    _playlist ??= LautiPlaylist(
      card: this,
      playlistId: DateTime.now().millisecondsSinceEpoch,
    );
    return _playlist!;
  }

  /// The playlist's name or else its first item's; empty for an unnamed card
  /// without media.
  String get displayName => playlist.name.isNotEmpty
      ? playlist.name
      : playlist.media.firstOrNull?.name ?? '';

  /// Turns this virtual card into the physical card with the tag [tagId],
  /// attached just now. The playlist stays as it is.
  Future<void> linkToTag(String tagId) {
    _lastAttached = DateTime.now();
    return _changeId(tagId, isVirtual: false);
  }

  /// Turns this physical card into a virtual one. The playlist stays as it is.
  Future<void> unlinkFromTag() => _changeId(_newVirtualId(), isVirtual: true);

  Future<void> _changeId(String cardId, {required bool isVirtual}) {
    final oldCardId = _cardId;
    _cardId = cardId;
    _isVirtual = isVirtual;
    return LautiRepository.instance.relinkCard(oldCardId, _toRecord());
  }

  int get cardAttachCounter => _cardAttachCounter;

  void incrementCardAttachCounter() {
    _cardAttachCounter += 1;
    if (_isPersistedToDb) unawaited(_save());
  }

  set lastAttached(DateTime time) {
    _lastAttached = time;
    if (_isPersistedToDb) unawaited(_save());
  }

  DateTime get lastAttached => _lastAttached;

  CardRecord _toRecord() => CardRecord(
        cardId: cardId,
        setId: set.setId,
        isVirtual: isVirtual,
        lastAttached: _lastAttached,
        cardAttachCounter: _cardAttachCounter,
        playlistId: _playlist?.playlistId,
      );

  Future<void> _save() => LautiRepository.instance.saveCard(_toRecord());

  Future<void> saveToDb() => _save();

  void markPersistedToDb() {
    _isPersistedToDb = true;
    _playlist?.markPersistedToDb();
  }
}

class LautiCardWidget extends StatefulWidget {
  final LautiCard _card;

  const LautiCardWidget({super.key, required LautiCard card}) : _card = card;

  @override
  State<LautiCardWidget> createState() => _LautiCardWidgetState();
}

class _LautiCardWidgetState extends State<LautiCardWidget> {
  Future<void> _navigateToPlaylist(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PlaylistWidget(playlist: widget._card.playlist),
      ),
    );
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    widget._card.playlist.onModify(_onPlaylistModified);
    // Backfill album info of items added before covers were stored, so the
    // card can show its album cover without opening the playlist first.
    for (final media in widget._card.playlist.media) {
      unawaited(media.refreshSubsonicInfoIfMissing());
      unawaited(media.refreshRssInfoIfMissing());
      unawaited(media.refreshLocalCoverIfMissing());
      unawaited(media.refreshLocalTitleIfMissing());
    }
  }

  @override
  void dispose() {
    widget._card.playlist.offModify(_onPlaylistModified);
    super.dispose();
  }

  void _onPlaylistModified() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    setState(() {});
  }

  void _play() {
    final card = widget._card;
    card.set.previewCard(card.cardId);
  }

  /// Tapping the row plays the card; the chevron area on the right opens its
  /// playlist. An empty card has nothing to play, so the whole row opens it
  /// and the separating line is left out.
  @override
  Widget build(BuildContext context) {
    final card = widget._card;
    final media = card.playlist.media;
    final trackCount = media.length;
    final hasMedia = trackCount > 0;
    final l10n = AppLocalizations.of(context)!;
    // Podcast length isn't known (the episode is picked at play time), so a
    // playlist with any podcast shows no total.
    final hasPodcast = media.any((m) => m.type == LautiMediaType.rss);
    final String details;
    // A card holding just one podcast also shows its latest/random icon.
    IconData? rssOptionIcon;
    if (!hasMedia) {
      // A fresh card has nothing assigned yet; "00:00" would be noise.
      details = '';
    } else if (trackCount == 1 && hasPodcast) {
      details = l10n.textRssFeedShort;
      rssOptionIcon = media.first.rssOption.icon;
    } else {
      final total =
          media.fold<double>(0, (sum, m) => sum + m.durationInSeconds);
      details = [
        if (!hasPodcast) formatDuration(total),
        if (trackCount > 1) l10n.cardTrackCount(trackCount),
      ].join(' · ');
    }
    final name = card.playlist.name;
    return ValueListenableBuilder<NowPlaying?>(
      valueListenable: card.set.lauti.audio.nowPlaying,
      builder: (context, nowPlaying, _) => _buildRow(
          context, nowPlaying?.playlistId == card.playlist.playlistId,
          hasMedia: hasMedia,
          name: name,
          details: details,
          rssOptionIcon: rssOptionIcon),
    );
  }

  Widget _buildRow(BuildContext context, bool playing,
      {required bool hasMedia,
      required String name,
      required String details,
      IconData? rssOptionIcon}) {
    final card = widget._card;
    final l10n = AppLocalizations.of(context)!;
    final optionIcon = [
      if (rssOptionIcon != null) ...[
        const Text(' · '),
        Icon(rssOptionIcon, size: 12),
      ],
    ];
    List<Widget> virtualMarker(bool moreFollows) => [
          if (card.isVirtual) ...[
            const Icon(Icons.smartphone, size: 12),
            Text(' ${l10n.textVirtualCard}',
                key: const ValueKey('card-virtual')),
            if (moreFollows) const Text(' · '),
          ],
        ];
    return LautiListRow(
      avatarId: card.cardId,
      playing: playing,
      coverArtId: card.playlist.singleAlbumCoverArtId,
      onTap: hasMedia ? _play : () => _navigateToPlaylist(context),
      content: Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              name.isEmpty ? l10n.textAssignMedia : name,
              style: name.isEmpty
                  ? const TextStyle(fontSize: 16, color: Colors.grey)
                  : const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
            const SizedBox(height: 8),
            ValueListenableBuilder<bool>(
              valueListenable: CardIdSettings.visible,
              builder: (context, showId, _) => showId
                  ? Row(
                      children: [
                        ...virtualMarker(true),
                        const Icon(Icons.cookie_outlined, size: 12),
                        Flexible(
                          child: Text(
                            details.isEmpty
                                ? ' ${shortCardId(card.cardId)}'
                                : ' ${shortCardId(card.cardId)} · $details',
                            key: ValueKey('card-id-${card.cardId}'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        ...optionIcon,
                      ],
                    )
                  : Row(
                      children: [
                        ...virtualMarker(details.isNotEmpty),
                        Flexible(
                          child: Text(details,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                        ...optionIcon,
                      ],
                    ),
            ),
          ],
        ),
      ),
      // The line sits 72 px from the row's right edge (8 padding + 56
      // chevron + 7 gap + 1 line), where a swiped row's trash box starts, and
      // the chevron is centred between the line and the edge. Both fade out
      // while this row's trash box is revealed.
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: 12),
          SwipeRevealFade(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (hasMedia)
                  const VerticalDivider(
                      width: 1, thickness: 1, indent: 2, endIndent: 2)
                else
                  const SizedBox(width: 1),
                const SizedBox(width: 7),
                InkWell(
                  key: ValueKey('card-open-${card.cardId}'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _navigateToPlaylist(context),
                  child: const RowChevron(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CardProperty extends StatelessWidget {
  final IconData icon;
  final String text;
  const CardProperty(this.text, this.icon, {super.key});

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 12),
      Flexible(
        child: Text(' $text', maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    ]);
  }
}

class CardPropertySeparator extends StatelessWidget {
  const CardPropertySeparator({super.key});

  @override
  Widget build(BuildContext context) {
    return Text('  •  ');
  }
}
