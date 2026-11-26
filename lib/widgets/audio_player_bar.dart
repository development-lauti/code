import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lauti/datamodel/lauti.dart';

/// Persistent footer shown at the bottom of every page while a track is
/// loaded. Shows the title of the currently playing media item plus
/// current/total time, and a row of transport controls (previous item,
/// -15s, play/pause, +15s, next item).
class AudioPlayerBar extends StatefulWidget {
  final Lauti lauti;

  const AudioPlayerBar({super.key, required this.lauti});

  @override
  State<AudioPlayerBar> createState() => _AudioPlayerBarState();
}

class _AudioPlayerBarState extends State<AudioPlayerBar> {
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration? _duration;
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
    if (media == null) {
      // Nothing has ever been loaded — collapse to just the system nav-bar
      // inset (what the expanded bar's SafeArea reserves too). Collapsing to
      // zero would let the body run behind the system navigation while the
      // Scaffold still lifts the FAB by that inset, so bottom-aligned content
      // (e.g. the password buttons) would slide behind the FAB with 3-button
      // navigation.
      return SizedBox(height: MediaQuery.viewPaddingOf(context).bottom);
    }
    final title = media.name;
    final showHours = (_duration ?? Duration.zero).inHours >= 1;

    return Material(
      color: Theme.of(context).colorScheme.surfaceBright,
      elevation: 4,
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
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${_formatDuration(_position, showHours: showHours)} / '
                    '${_formatDuration(_duration ?? Duration.zero, showHours: showHours)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    icon: const Icon(Icons.skip_previous),
                    onPressed: widget.lauti.audio.seekToPrevious,
                  ),
                  IconButton(
                    icon: const Icon(Icons.fast_rewind),
                    onPressed: () => widget.lauti.audio
                        .seekRelative(const Duration(seconds: -15)),
                  ),
                  IconButton(
                    icon: Icon(_isPlaying ? Icons.pause : Icons.play_arrow),
                    onPressed: widget.lauti.audio.playOrPause,
                  ),
                  IconButton(
                    icon: const Icon(Icons.fast_forward),
                    onPressed: () => widget.lauti.audio
                        .seekRelative(const Duration(seconds: 15)),
                  ),
                  IconButton(
                    icon: const Icon(Icons.skip_next),
                    onPressed: widget.lauti.audio.seekToNext,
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
