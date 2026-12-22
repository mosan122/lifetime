import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/theme/app_theme.dart';
import 'cassette_icon.dart';

/// Bloque de voz del formulario: grabar, parar, escuchar y borrar.
class MilestoneVoiceSection extends StatefulWidget {
  const MilestoneVoiceSection({
    super.key,
    required this.enabled,
    required this.path,
    required this.durationMs,
    required this.onChanged,
  });

  final bool enabled;
  final String? path;
  final int? durationMs;
  final void Function(String? path, int? durationMs) onChanged;

  @override
  State<MilestoneVoiceSection> createState() => _MilestoneVoiceSectionState();
}

class _MilestoneVoiceSectionState extends State<MilestoneVoiceSection> {
  final _recorder = AudioRecorder();
  Timer? _ticker;
  DateTime? _startedAt;
  int _elapsedMs = 0;
  bool _recording = false;
  bool _playing = false;
  VideoPlayerController? _player;

  @override
  void dispose() {
    _ticker?.cancel();
    unawaited(_recorder.dispose());
    unawaited(_player?.dispose() ?? Future<void>.value());
    super.dispose();
  }

  Future<void> _toggleRecord() async {
    if (!widget.enabled) return;
    if (_recording) {
      await _stopRecord();
      return;
    }
    final allowed = await _recorder.hasPermission();
    if (!allowed) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Hace falta el micrófono para grabar la nota de voz.'),
        ),
      );
      return;
    }
    await _stopPlayback();
    final dir = await getTemporaryDirectory();
    final path = p.join(dir.path, 'voice_${const Uuid().v4()}.m4a');
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: path,
    );
    _startedAt = DateTime.now();
    _elapsedMs = 0;
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted || _startedAt == null) return;
      setState(() {
        _elapsedMs = DateTime.now().difference(_startedAt!).inMilliseconds;
      });
    });
    setState(() => _recording = true);
  }

  Future<void> _stopRecord() async {
    _ticker?.cancel();
    final path = await _recorder.stop();
    final duration = _startedAt == null
        ? _elapsedMs
        : DateTime.now().difference(_startedAt!).inMilliseconds;
    _startedAt = null;
    if (!mounted) return;
    setState(() {
      _recording = false;
      _elapsedMs = duration;
    });
    if (path != null && path.trim().isNotEmpty && File(path).existsSync()) {
      widget.onChanged(path, duration);
    }
  }

  Future<void> _togglePlay() async {
    final path = widget.path;
    if (path == null || path.trim().isEmpty || !File(path).existsSync()) {
      return;
    }
    if (_playing) {
      await _stopPlayback();
      return;
    }
    final player = VideoPlayerController.file(File(path));
    await player.initialize();
    player.addListener(() {
      if (!mounted) return;
      if (player.value.position >= player.value.duration &&
          player.value.duration > Duration.zero) {
        _stopPlayback();
      }
    });
    await player.play();
    _player = player;
    if (mounted) setState(() => _playing = true);
  }

  Future<void> _stopPlayback() async {
    final player = _player;
    _player = null;
    if (player != null) {
      await player.pause();
      await player.dispose();
    }
    if (mounted) setState(() => _playing = false);
  }

  Future<void> _delete() async {
    if (!widget.enabled) return;
    await _stopPlayback();
    widget.onChanged(null, null);
  }

  @override
  Widget build(BuildContext context) {
    final hasNote = (widget.path ?? '').trim().isNotEmpty;
    final duration = _recording ? _elapsedMs : widget.durationMs;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('VOZ', style: AppTheme.kicker),
        const SizedBox(height: AppTheme.spaceSm),
        Row(
          children: [
            const CassetteIcon(),
            const SizedBox(width: AppTheme.spaceSm),
            if (_recording) ...[
              TextButton(
                onPressed: widget.enabled ? _stopRecord : null,
                child: const Text('Parar'),
              ),
              const Spacer(),
              Text(formatVoiceDuration(duration), style: AppTheme.uiSecondary),
            ] else if (hasNote) ...[
              IconButton(
                onPressed: widget.enabled ? _togglePlay : null,
                tooltip: _playing ? 'Pausar' : 'Escuchar',
                icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                color: AppTheme.ink,
              ),
              Text(formatVoiceDuration(duration), style: AppTheme.ui),
              const Spacer(),
              IconButton(
                onPressed: widget.enabled ? _delete : null,
                tooltip: 'Borrar nota de voz',
                icon: const Icon(Icons.delete_outline),
                color: AppTheme.ink,
              ),
            ] else
              TextButton(
                onPressed: widget.enabled ? _toggleRecord : null,
                child: const Text('Grabar'),
              ),
          ],
        ),
      ],
    );
  }
}

/// Reproductor de solo lectura para el detalle del hito.
class MilestoneVoicePlayback extends StatefulWidget {
  const MilestoneVoicePlayback({
    super.key,
    required this.path,
    required this.durationMs,
  });

  final String path;
  final int? durationMs;

  @override
  State<MilestoneVoicePlayback> createState() => _MilestoneVoicePlaybackState();
}

class _MilestoneVoicePlaybackState extends State<MilestoneVoicePlayback> {
  VideoPlayerController? _player;
  bool _playing = false;

  @override
  void dispose() {
    unawaited(_player?.dispose() ?? Future<void>.value());
    super.dispose();
  }

  Future<void> _toggle() async {
    if (!File(widget.path).existsSync()) return;
    if (_playing) {
      await _player?.pause();
      if (mounted) setState(() => _playing = false);
      return;
    }
    var player = _player;
    if (player == null) {
      player = VideoPlayerController.file(File(widget.path));
      await player.initialize();
      _player = player;
    }
    await player.play();
    if (mounted) setState(() => _playing = true);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const CassetteIcon(size: 24),
        const SizedBox(width: AppTheme.spaceSm),
        IconButton(
          onPressed: _toggle,
          tooltip: _playing ? 'Pausar' : 'Escuchar',
          icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
          color: AppTheme.ink,
        ),
        Text(
          formatVoiceDuration(widget.durationMs),
          style: AppTheme.ui,
        ),
      ],
    );
  }
}
