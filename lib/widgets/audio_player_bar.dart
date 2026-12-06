import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lauti/datamodel/lauti.dart';

/// Persistent footer shown at the bottom of every page while a track is
/// loaded. Shows the title of the currently playing media item plus
/// current/total time, a seek slider, and a row of transport controls
/// (previous item, -15s, play/pause, +15s, next item).
class AudioPlayerBar extends StatefulWidget {
  final Lauti lauti;

  /// Defaults to the theme's `surfaceBright`.
  final Color? backgroundColor;
  final double elevation;

  /// Show the bar (empty title, disabled buttons) even before anything has
  /// been loaded, instead of collapsing it.
  final bool alwaysVisible;

  /// False disables every button, e.g. while Kids Mode is recording.
  final bool enabled;

  const AudioPlayerBar({
    super.key,
    required this.lauti,
    this.backgroundColor,
    this.elevation = 4,
    this.alwaysVisible = false,
    this.enabled = true,
  });

  @override
  State<AudioPlayerBar> createState() => _AudioPlayerBarState();
}

class _AudioPlayerBarState extends State<AudioPlayerBar> {
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration? _duration;

  /// Slider position (ms) while the user drags it; position updates from the
  /// player are ignored meanwhile so the thumb doesn't jump back.
  double? _dragValue;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<int?>? _indexSub;

  @override
  void initState() {
    super.initState();
    _isPlaying = widget.lauti.audio.isPlaying();
    widget.lauti.audio.registerOnPlayPause(_onPlayPause);
    _positionSub = widget.lauti.audio.positionStream.listen((p) {
      if (mounted) setState(() => _position = p);
    });
    _durationSub = widget.lauti.audio.durationStream.listen((d) {
      if (mounted) setState(() => _duration = d);
    });
    _indexSub = widget.lauti.audio.currentIndexStream.listen((_) {
      if (mounted) setState(() {}); // currently playing title changed
    });
  }

  @override
  void dispose() {
    widget.lauti.audio.deregisterOnPlayPause(_onPlayPause);
    _positionSub?.cancel();
    _durationSub?.cancel();
    _indexSub?.cancel();
    super.dispose();
  }

  void _onPlayPause(bool isPlaying) {
    if (!mounted) return;
    setState(() => _isPlaying = isPlaying);
  }

  String _formatDuration(Duration d, {required bool showHours}) {
    String two(int n) => n.toString().padLeft(2, '0');
    if (showHours) {
      return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
    }
    return '${two(d.inMinutes)}:${two(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final media = widget.lauti.audio.currentMedia;
    if (media == null && !widget.alwaysVisible) {
      // Nothing has ever been loaded — collapse to just the system nav-bar
      // inset (what the expanded bar's SafeArea reserves too). Collapsing to
      // zero would let the body run behind the system navigation while the
      // Scaffold still lifts the FAB by that inset, so bottom-aligned content
      // (e.g. the password buttons) would slide behind the FAB with 3-button
      // navigation.
      return SizedBox(height: MediaQuery.viewPaddingOf(context).bottom);
    }
    final title = widget.lauti.audio.currentTitle ?? '';
    final artist = widget.lauti.audio.currentArtist;
    final showHours = (_duration ?? Duration.zero).inHours >= 1;
    final audio = widget.lauti.audio;
    final active = widget.enabled && media != null;
    VoidCallback? when(VoidCallback action) => active ? action : null;
    final maxMs = (_duration ?? Duration.zero).inMilliseconds.toDouble();
    final canSeek = active && maxMs > 0;
    final sliderMs =
        (_dragValue ?? _position.inMilliseconds.toDouble()).clamp(0.0, maxMs);
    final shownPosition =
        _dragValue != null ? Duration(milliseconds: sliderMs.round()) : _position;

    return Material(
      color: widget.backgroundColor ??
          Theme.of(context).colorScheme.surfaceBright,
      elevation: widget.elevation,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(
                          text: title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        if (artist != null) TextSpan(text: ' · $artist'),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${_formatDuration(shownPosition, showHours: showHours)} / '
                    '${_formatDuration(_duration ?? Duration.zero, showHours: showHours)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 7),
                  overlayShape:
                      const RoundSliderOverlayShape(overlayRadius: 16),
                ),
                child: SizedBox(
                  height: 28,
                  child: Slider(
                    key: const ValueKey('audio-seek-slider'),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    min: 0,
                    max: canSeek ? maxMs : 1,
                    value: canSeek ? sliderMs : 0,
                    onChangeStart: canSeek
                        ? (v) => setState(() => _dragValue = v)
                        : null,
                    onChanged: canSeek
                        ? (v) => setState(() => _dragValue = v)
                        : null,
                    onChangeEnd: canSeek
                        ? (v) async {
                            final target = Duration(milliseconds: v.round());
                            setState(() => _position = target);
                            await audio.seek(target);
                            if (mounted) setState(() => _dragValue = null);
                          }
                        : null,
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    icon: const Icon(Icons.skip_previous),
                    onPressed: when(audio.seekToPrevious),
                  ),
                  IconButton(
                    icon: const Icon(Icons.fast_rewind),
                    onPressed: when(() =>
                        audio.seekRelative(const Duration(seconds: -15))),
                  ),
                  IconButton(
                    icon: Icon(_isPlaying ? Icons.pause : Icons.play_arrow),
                    onPressed: when(audio.playOrPause),
                  ),
                  IconButton(
                    icon: const Icon(Icons.fast_forward),
                    onPressed: when(() =>
                        audio.seekRelative(const Duration(seconds: 15))),
                  ),
                  IconButton(
                    icon: const Icon(Icons.skip_next),
                    onPressed: when(audio.seekToNext),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
