import 'dart:async';
import 'dart:core';

import 'package:flutter/material.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/lauti_tile.dart';
import 'package:lauti/relative_time_util.dart';
import 'package:lauti/storage/lauti_repository.dart';

class LautiCard {
  final LautiSet set;
  final String cardId;
  final bool isVirtual;
  LautiPlaylist? _playlist;
  DateTime _lastAttached;
  int _cardAttachCounter = 0;
  bool _isPersistedToDb = false;

  LautiCard({required this.set, required this.cardId, this.isVirtual = false})
      : _lastAttached = DateTime.now();

  factory LautiCard.create({required LautiSet set, required String cardId}) {
    final card = LautiCard(set: set, cardId: cardId);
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
    final card = LautiCard(set: set, cardId: record.cardId, isVirtual: record.isVirtual);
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

  String _shortId(String cardId) {
    // FNV-1a 32-bit hash — deterministic across all inputs
    int hash = 0x811c9dc5;
    for (int i = 0; i < cardId.length; i++) {
      hash ^= cardId.codeUnitAt(i);
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    const alphabet = '0123456789abcdefghijklmnopqrstuvwxyz';
    final chars = List<String>.filled(7, '0');
    for (int i = 0; i < 7; i++) {
      chars[i] = alphabet[hash % 36];
      hash ~/= 36;
    }
    return chars.join();
  }

  @override
  Widget build(BuildContext context) {
    String infoVirtual = widget._card.isVirtual == true
        ? AppLocalizations.of(context)!.infoVirtual
        : '';
    return LautiListRow(
      avatarId: widget._card.cardId,
      coverArtId: widget._card.playlist.singleAlbumCoverArtId,
      onTap: () => _navigateToPlaylist(context),
      content: widget._card.playlist.name.isEmpty
          ? Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    AppLocalizations.of(context)!.textAssignMedia,
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.grey,
                      overflow: TextOverflow.ellipsis,
                    ),
                    maxLines: 1,
                  ),
                  SizedBox(height: 8),
                  Row(
                    children: [
                      CardProperty(
                        _shortId(widget._card.cardId),
                        Icons.cookie,
                      ),
                      Expanded(child: Text('')),
                      Text(
                          style: TextStyle(
                              overflow: TextOverflow.ellipsis,
                              color: Colors.grey[400]),
                          infoVirtual)
                    ],
                  )
                ],
              ),
            )
          : Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget._card.playlist.name,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      overflow: TextOverflow.ellipsis,
                    ),
                    maxLines: 1,
                  ),
                  SizedBox(height: 8),
                  Row(
                    children: [
                      CardProperty(
                        _shortId(widget._card.cardId),
                        Icons.cookie,
                      ),
                      CardPropertySeparator(),
                      CardProperty(
                        widget._card.playlist.media.length.toString(),
                        Icons.numbers,
                      ),
                      CardPropertySeparator(),
                      CardProperty(
                        widget._card.cardAttachCounter.toString(),
                        Icons.play_circle_outline,
                      ),
                      CardPropertySeparator(),
                      CardProperty(
                        formatRelativeTime(context, widget._card.lastAttached),
                        Icons.access_time,
                      ),
                    ],
                  ),
                ],
              ),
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
    return Row(children: [
      Icon(icon, size: 12),
      Text(' $text'),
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
