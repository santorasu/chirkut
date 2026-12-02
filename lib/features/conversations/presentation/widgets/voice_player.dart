import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/formatters.dart';

/// Play/pause control for one voice clip inside a message bubble.
class VoicePlayer extends StatefulWidget {
  final String url;
  final int? durationMs;
  final Color foreground;

  const VoicePlayer({
    super.key,
    required this.url,
    required this.durationMs,
    required this.foreground,
  });

  @override
  State<VoicePlayer> createState() => _VoicePlayerState();
}

class _VoicePlayerState extends State<VoicePlayer> {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<void>? _completeSub;
  Duration _position = Duration.zero;
  Duration? _total;
  bool _playing = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _total = widget.durationMs == null
        ? null
        : Duration(milliseconds: widget.durationMs!);
    _positionSub = _player.onPositionChanged.listen((position) {
      if (mounted) setState(() => _position = position);
    });
    _completeSub = _player.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _playing = false;
          _position = Duration.zero;
        });
      }
    });
  }

  @override
  void didUpdateWidget(covariant VoicePlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url ||
        oldWidget.durationMs != widget.durationMs) {
      unawaited(_player.stop());
      _playing = false;
      _loading = false;
      _position = Duration.zero;
      _total = widget.durationMs == null
          ? null
          : Duration(milliseconds: widget.durationMs!);
    }
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _completeSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (widget.url.isEmpty) return;
    if (_playing) {
      await _player.pause();
      if (mounted) setState(() => _playing = false);
      return;
    }
    setState(() => _loading = true);
    try {
      if (_position == Duration.zero) {
        await _player.play(UrlSource(widget.url));
        final total = await _player.getDuration();
        if (total != null && mounted) setState(() => _total = total);
      } else {
        await _player.resume();
      }
      if (mounted) setState(() => _playing = true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not play the voice message.')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _total ?? Duration.zero;
    final progress = total.inMilliseconds > 0
        ? (_position.inMilliseconds / total.inMilliseconds)
            .clamp(0.0, 1.0)
        : 0.0;
    final shown = _position == Duration.zero && !_playing ? total : _position;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          onPressed: _loading ? null : _toggle,
          icon: _loading
              ? SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: widget.foreground,
                  ),
                )
              : Icon(_playing ? Icons.pause_circle : Icons.play_circle),
          color: widget.foreground,
          iconSize: 34,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 130,
              child: LinearProgressIndicator(
                value: progress,
                color: widget.foreground,
                backgroundColor: widget.foreground.withValues(alpha: 0.25),
                minHeight: 3,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              Formatters.duration(shown),
              style: TextStyle(fontSize: 11, color: widget.foreground),
            ),
          ],
        ),
        const SizedBox(width: 4),
        Icon(Icons.mic, size: 16, color: widget.foreground),
      ],
    );
  }
}
