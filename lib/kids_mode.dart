import 'dart:async';

import 'package:collection/collection.dart' show compareNatural;
import 'package:flutter/material.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_media.dart';
import 'package:lauti/datamodel/lauti_recorder.dart';
import 'package:lauti/extras_password.dart';
import 'package:lauti/features.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/lauti_tile.dart' show LautiListRow;
import 'package:lauti/message/msg.dart';
import 'package:lauti/theme_settings.dart' show lautiTheme;
import 'package:lauti/widgets/audio_player_bar.dart';

enum _RecordState { idle, recording, paused }

class KidsModeCard extends StatefulWidget {
  final Color iconColor = const Color.fromARGB(255, 197, 197, 197);
  final double iconSize = 56;
  final Lauti lauti;
  KidsModeCard({super.key, required this.lauti}) {
    PasswordService(lauti: lauti).kids();
  }
  @override
  State<KidsModeCard> createState() => _KidsModeCardState();
}

class _KidsModeCardState extends State<KidsModeCard> {
  bool _isPlaying = false;
  final LautiRecorder _recorder = LautiRecorderFactory.create();
  _RecordState _recordState = _RecordState.idle;
  String? _recordingCardId;

  @override
  void initState() {
    super.initState();
    _isPlaying = widget.lauti.audio.isPlaying();
    widget.lauti.audio.registerOnPlayPause(_update);
    widget.lauti.currentSet.onModified(_updateOnCardChange);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.lauti.audio.registerOnPlayPause(_update);
  }

  @override
  void dispose() {
    widget.lauti.audio.deregisterOnPlayPause(_update);
    widget.lauti.currentSet.deregisterOnModified(_updateOnCardChange);
    if (_recordState != _RecordState.idle) {
      unawaited(_recorder.stop());
    }
    super.dispose();
  }

  void _update(bool isPlaying) {
    if (!mounted) return;
    _isPlaying = isPlaying;
    setState(() {});
  }

  void _updateOnCardChange() {
    if (!mounted) return;
    // A different card was attached while a recording was in progress —
    // stop it rather than leaving it orphaned.
    final currentCardId = widget.lauti.currentSet.currentlyPlayingCard?.cardId;
    if (_recordState != _RecordState.idle &&
        currentCardId != _recordingCardId) {
      unawaited(_recorder.stop());
      _recordState = _RecordState.idle;
      _recordingCardId = null;
    }
    setState(() {});
  }

  /// The Record slot of the currently attached card, if it has one. A
  /// playlist either is a single Record slot or has none at all, so the
  /// first match is the only match. Null while [Features.recorder] is off,
  /// which hides the record button.
  LautiMedia? get _recordMedia {
    if (!Features.recorder) return null;
    final playlist = widget.lauti.currentSet.currentlyPlayingCard?.playlist;
    if (playlist == null) return null;
    for (final media in playlist.media) {
      if (media.type == LautiMediaType.record) return media;
    }
    return null;
  }

  Future<void> _startRecording(LautiMedia media) async {
    final granted = await _recorder.hasPermission();
    if (!granted) {
      if (mounted) {
        Message(AppLocalizations.of(context)!.snackbarMicPermissionDenied)
            .showSnackBar(context);
      }
      return;
    }
    // Silence any ongoing playback (including the dummy tone) so the mic
    // doesn't pick it up.
    await widget.lauti.audio.stop();
    final path = await resolveRecordingPath(media.mediaId);
    await _recorder.start(path);
    _recordingCardId = widget.lauti.currentSet.currentlyPlayingCard?.cardId;
    if (mounted) setState(() => _recordState = _RecordState.recording);
  }

  Future<void> _pauseRecording() async {
    await _recorder.pause();
    if (mounted) setState(() => _recordState = _RecordState.paused);
  }

  Future<void> _resumeRecording() async {
    await _recorder.resume();
    if (mounted) setState(() => _recordState = _RecordState.recording);
  }

  Future<void> _stopRecording(LautiMedia media) async {
    final path = await _recorder.stop();
    if (path != null) {
      media.recordedFileUrl = path;
      // The player still has the (empty/dummy-tone) source it loaded when
      // the card was attached — load the freshly recorded file so the
      // main play button plays it next, without starting playback yet.
      await widget.lauti.audio.loadMedia(media);
    }
    _recordingCardId = null;
    if (mounted) setState(() => _recordState = _RecordState.idle);
  }

  /// The main transport button doubles as the record pause/resume button
  /// while a recording is active, instead of a separate button appearing.
  void _togglePlayPause() {
    switch (_recordState) {
      case _RecordState.recording:
        _pauseRecording();
        return;
      case _RecordState.paused:
        _resumeRecording();
        return;
      case _RecordState.idle:
        widget.lauti.audio.playOrPause();
    }
  }

  IconData get _playPauseIcon {
    switch (_recordState) {
      case _RecordState.recording:
        return Icons.pause;
      case _RecordState.paused:
        return Icons.play_arrow;
      case _RecordState.idle:
        return _isPlaying ? Icons.pause : Icons.play_arrow;
    }
  }

  bool _isAudioEnabled() {
    return widget.lauti.currentSet.isAudioControlEnabled;
  }

  /// The buttons-only layout turns its icons sideways; the card list layout
  /// shows them upright in a row.
  bool get _isListLayout =>
      widget.lauti.currentSet.kidsModeControls == KidsModeControls.list;

  Widget _transportButton(IconData icon, VoidCallback onPressed,
      {Color? color}) {
    return RotatedBox(
      quarterTurns: _isListLayout ? 0 : 1,
      child: SizedBox(
        width: widget.iconSize + 16,
        height: widget.iconSize + 16,
        child: IconButton(
          onPressed: onPressed,
          icon: Icon(icon,
              color: color ?? widget.iconColor, size: widget.iconSize),
        ),
      ),
    );
  }

  /// The record button always occupies its slot (even when the attached
  /// card has no Record item) so the other transport buttons never shift
  /// position when a Record card is scanned or removed.
  Widget _recordButton(LautiMedia? recordMedia) {
    final icon = _recordState == _RecordState.idle
        ? Icons.fiber_manual_record
        : Icons.stop;
    final onPressed = recordMedia == null
        ? () {}
        : (_recordState == _RecordState.idle
            ? () => _startRecording(recordMedia)
            : () => _stopRecording(recordMedia));
    return Visibility(
      visible: recordMedia != null,
      maintainSize: true,
      maintainAnimation: true,
      maintainState: true,
      child: _transportButton(icon, onPressed, color: Colors.red),
    );
  }

  /// Cards offered in the card list: those with something to play, sorted by
  /// the name shown. The set itself is sorted by last attach, which would make
  /// the row a child just tapped jump to the top.
  List<LautiCard> get _listedCards {
    final entries = [
      for (final c in widget.lauti.currentSet.cards)
        if (c.playlist.media.isNotEmpty) (key: _sortKey(c.displayName), card: c)
    ];
    entries.sort((a, b) {
      final byTitle = compareNatural(a.key, b.key);
      return byTitle != 0 ? byTitle : a.card.cardId.compareTo(b.card.cardId);
    });
    return [for (final e in entries) e.card];
  }

  Widget _passwordHint(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
        child: Text(
          AppLocalizations.of(context)!.kidsModeDefaultPasswordHint,
          textAlign: TextAlign.center,
        ),
      );

  Widget _passwordButtons() => PasswordButtonWidget(
        lauti: widget.lauti,
        backgroundColor: const Color.fromARGB(255, 53, 53, 53),
      );

  /// The set's cards on top, then the parent mode's audio player bar and the
  /// password buttons at the bottom, always dark.
  Widget _buildListLayout(BuildContext context, LautiMedia? recordMedia) {
    final cards = _listedCards;
    final playingId = widget.lauti.currentSet.currentlyPlayingCard?.cardId;
    final theme = lautiTheme(Brightness.dark);
    return Theme(
      data: theme,
      child: Material(
        color: Colors.black,
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView.builder(
                  key: const ValueKey('kidsModeCardList'),
                  itemCount: cards.length,
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: _KidsCardRow(
                      card: cards[index],
                      isPlaying: cards[index].cardId == playingId,
                      onTap: () =>
                          widget.lauti.currentSet.playCard(cards[index].cardId),
                    ),
                  ),
                ),
              ),
              const Divider(height: 1),
              ColoredBox(
                color: Colors.black,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // A Record card gets its record button above the
                    // player bar. While recording, pause/resume and stop
                    // sit there and the bar is disabled, so playback
                    // can't start over the recording.
                    if (recordMedia != null)
                      Row(
                        key: const ValueKey('kidsModeRecordControls'),
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (_recordState != _RecordState.idle)
                            _transportButton(_playPauseIcon, _togglePlayPause),
                          _recordButton(recordMedia),
                        ],
                      ),
                    AudioPlayerBar(
                      key: const ValueKey('kidsModePlayerBar'),
                      lauti: widget.lauti,
                      backgroundColor: Colors.black,
                      elevation: 0,
                      alwaysVisible: true,
                      enabled: _recordState == _RecordState.idle,
                    ),
                    const SizedBox(height: 16),
                    if (!widget.lauti.passwordService.isPasswordUserDefined)
                      _passwordHint(context),
                    _passwordButtons(),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final recordMedia = _recordMedia;
    final controls = <Widget>[
      if (_isAudioEnabled()) ...[
        _transportButton(
            Icons.fast_rewind, () => widget.lauti.audio.seekToPrevious()),
        _transportButton(_playPauseIcon, _togglePlayPause),
        _transportButton(
            Icons.fast_forward, () => widget.lauti.audio.seekToNext()),
        if (Features.recorder) _recordButton(recordMedia),
      ],
    ];

    // KidsModeCard sits in a bare Stack (no Scaffold/Material ancestor), so
    // give it the app's normal text style explicitly instead of the framework
    // fallback font.
    final baseTextStyle =
        (Theme.of(context).textTheme.bodyMedium ?? const TextStyle())
            .copyWith(color: Colors.white, decoration: TextDecoration.none);

    if (_isListLayout) {
      return Positioned.fill(
        child: DefaultTextStyle(
          style: baseTextStyle,
          child: _buildListLayout(context, recordMedia),
        ),
      );
    }

    return Positioned.fill(
      child: Container(
        color: Colors.black,
        child: DefaultTextStyle(
          style: baseTextStyle,
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: Column(
                      mainAxisSize: MainAxisSize.min, children: controls),
                ),
              ),
              if (!widget.lauti.passwordService.isPasswordUserDefined)
                _passwordHint(context),
              _passwordButtons(),
              const SizedBox(height: 48),
            ],
          ),
        ),
      ),
    );
  }
}

const _baseLetters = {
  'a': 'àáâãäå',
  'ae': 'æ',
  'c': 'ç',
  'e': 'èéêë',
  'i': 'ìíîï',
  'n': 'ñ',
  'o': 'òóôõöø',
  'oe': 'œ',
  'ss': 'ß',
  'u': 'ùúûü',
  'y': 'ýÿ',
};

final _foldedLetters = {
  for (final e in _baseLetters.entries)
    for (final letter in e.value.split('')) letter: e.key
};

/// [title] without case and accents, so "Äpfel" sorts next to "apfel" and not
/// after "Zebra".
String _sortKey(String title) => title
    .trim()
    .toLowerCase()
    .split('')
    .map((c) => _foldedLetters[c] ?? c)
    .join();

/// A card in the Kids Mode card list: cover and name only, nothing to edit
/// or open. Tapping plays it like attaching its tag.
class _KidsCardRow extends StatelessWidget {
  final LautiCard card;
  final bool isPlaying;
  final VoidCallback onTap;

  const _KidsCardRow(
      {required this.card, required this.isPlaying, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      key: ValueKey('kidsModeCard-${card.cardId}'),
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radius.circular(4)),
        border: Border.all(
            color: isPlaying ? scheme.primary : Colors.transparent, width: 2),
      ),
      child: LautiListRow(
        avatarId: card.cardId,
        coverArtId: card.playlist.singleAlbumCoverArtId,
        // Straight on the black Kids Mode background.
        color: Colors.transparent,
        onTap: onTap,
        content: Expanded(
          child: Text(
            card.displayName,
            style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                overflow: TextOverflow.ellipsis),
            maxLines: 2,
          ),
        ),
      ),
    );
  }
}
