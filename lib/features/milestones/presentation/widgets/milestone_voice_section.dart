import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../domain/entities/milestone_voice_note.dart';
import 'cassette_icon.dart';

/// Grabadora inyectable para que el test no use el micrófono real.
abstract class VoiceRecorder {
  Future<bool> hasPermission();
  Future<void> start(String path);
  Future<String?> stop();
  Future<void> dispose();
}

class RecordVoiceRecorder implements VoiceRecorder {
  RecordVoiceRecorder([AudioRecorder? recorder])
      : _recorder = recorder ?? AudioRecorder();

  final AudioRecorder _recorder;

  @override
  Future<bool> hasPermission() => _recorder.hasPermission();

  @override
  Future<void> start(String path) {
    return _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: path,
    );
  }

  @override
  Future<String?> stop() => _recorder.stop();

  @override
  Future<void> dispose() => _recorder.dispose();
}

/// Bloque de voz del formulario: varias notas, hoja de grabación y borrado.
class MilestoneVoiceSection extends StatefulWidget {
  const MilestoneVoiceSection({
    super.key,
    required this.enabled,
    required this.notes,
    required this.onChanged,
    required this.onCancelRecording,
    this.onCancelMilestone,
    this.recorder,
  });

  final bool enabled;
  final List<MilestoneVoiceNote> notes;
  final ValueChanged<List<MilestoneVoiceNote>> onChanged;
  final VoidCallback onCancelRecording;
  final VoidCallback? onCancelMilestone;
  final VoiceRecorder? recorder;

  @override
  State<MilestoneVoiceSection> createState() => MilestoneVoiceSectionState();
}

class MilestoneVoiceSectionState extends State<MilestoneVoiceSection> {
  late final VoiceRecorder _recorder;
  late final bool _ownsRecorder;
  Timer? _ticker;
  DateTime? _startedAt;
  int _elapsedMs = 0;
  bool _recording = false;
  bool _starting = false;
  bool _sheetOpen = false;
  String? _activePath;
  final _sessionTakes = <String>{};
  int? _playingIndex;
  VideoPlayerController? _player;
  final _elapsed = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    _ownsRecorder = widget.recorder == null;
    _recorder = widget.recorder ?? RecordVoiceRecorder();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _elapsed.dispose();
    if (_ownsRecorder) unawaited(_recorder.dispose());
    unawaited(_player?.dispose() ?? Future<void>.value());
    super.dispose();
  }

  Future<void> _startRecord() async {
    if (!widget.enabled || _recording || _starting) return;
    _starting = true;
    final allowed = await _recorder.hasPermission();
    if (!allowed) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Hace falta el micrófono para grabar la nota de voz.'),
        ),
      );
      _starting = false;
      return;
    }
    await _stopPlayback();
    String dirPath;
    try {
      dirPath = (await getTemporaryDirectory()).path;
    } catch (_) {
      dirPath = Directory.systemTemp.path;
    }
    final path = p.join(
      dirPath,
      'voice_${const Uuid().v4()}.m4a',
    );
    await _recorder.start(path);
    _starting = false;
    _activePath = path;
    _sessionTakes.add(path);
    _startedAt = DateTime.now();
    _elapsedMs = 0;
    _elapsed.value = 0;
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted || _startedAt == null) return;
      _elapsedMs = DateTime.now().difference(_startedAt!).inMilliseconds;
      _elapsed.value = _elapsedMs;
    });
    if (!mounted) return;
    setState(() => _recording = true);
    await _showRecordingSheet();
  }

  Future<void> _showRecordingSheet() async {
    if (!mounted || _sheetOpen) return;
    _sheetOpen = true;
    await showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: AppTheme.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTheme.radiusSheet),
        ),
      ),
      builder: (sheetContext) {
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) unawaited(stopAndKeep());
          },
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.spaceMd,
                AppTheme.spaceLg,
                AppTheme.spaceMd,
                AppTheme.spaceLg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Grabando', style: AppTheme.milestoneTitle),
                  const SizedBox(height: AppTheme.spaceSm),
                  ValueListenableBuilder<int>(
                    valueListenable: _elapsed,
                    builder: (_, ms, __) => Text(
                      formatVoiceDuration(ms),
                      style: AppTheme.ui,
                    ),
                  ),
                  const SizedBox(height: AppTheme.spaceMd),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => unawaited(stopAndKeep()),
                      child: const Text('Detener'),
                    ),
                  ),
                  TextButton(
                    onPressed: () => unawaited(_cancelMilestoneFromSheet()),
                    child: const Text('Cancelar'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    _sheetOpen = false;
  }

  void _closeSheet() {
    if (!_sheetOpen || !mounted) return;
    Navigator.of(context).pop();
  }

  /// Interrupción sin cancelar el hito: la toma queda en la lista.
  Future<void> stopAndKeep() async {
    if (!_recording) return;
    final kept = await _finishTake();
    _closeSheet();
    if (kept == null) return;
    widget.onChanged([...widget.notes, kept]);
  }

  Future<void> _cancelMilestoneFromSheet() async {
    await stopAndDiscard();
    widget.onCancelMilestone?.call();
  }

  /// Tira la toma en curso y las tomas de esta sesión que aún no se han guardado.
  Future<void> discardUnsavedTakes() async {
    await stopAndDiscard();
    final paths = [..._sessionTakes];
    _sessionTakes.clear();
    for (final path in paths) {
      await _deleteSessionTake(path);
    }
  }

  /// Cancelar el hito: para y tira la toma en curso.
  Future<void> stopAndDiscard() async {
    widget.onCancelRecording();
    if (!_recording) {
      _closeSheet();
      return;
    }
    final path = await _finishTake(keepFile: false);
    _closeSheet();
    if (path != null) {
      try {
        final file = File(path.path);
        if (file.existsSync()) file.deleteSync();
      } catch (_) {}
    }
  }

  Future<MilestoneVoiceNote?> _finishTake({bool keepFile = true}) async {
    _ticker?.cancel();
    final stopped = await _recorder.stop();
    final duration = _startedAt == null
        ? _elapsedMs
        : DateTime.now().difference(_startedAt!).inMilliseconds;
    _startedAt = null;
    final path = (stopped ?? _activePath ?? '').trim();
    _activePath = null;
    if (mounted) {
      setState(() {
        _recording = false;
        _elapsedMs = duration;
      });
    } else {
      _recording = false;
    }
    if (!keepFile || path.isEmpty || !File(path).existsSync()) {
      if (!keepFile && path.isNotEmpty) {
        return MilestoneVoiceNote(path: path, durationMs: duration);
      }
      return null;
    }
    return MilestoneVoiceNote(path: path, durationMs: duration);
  }

  Future<void> _togglePlay(int index) async {
    if (index < 0 || index >= widget.notes.length) return;
    final path = widget.notes[index].path;
    if (path.trim().isEmpty || !File(path).existsSync()) return;
    if (_playingIndex == index) {
      await _stopPlayback();
      return;
    }
    await _stopPlayback();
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
    if (mounted) setState(() => _playingIndex = index);
  }

  Future<void> _stopPlayback() async {
    final player = _player;
    _player = null;
    if (player != null) {
      await player.pause();
      await player.dispose();
    }
    if (mounted) setState(() => _playingIndex = null);
  }

  Future<void> _deleteAt(int index) async {
    if (!widget.enabled) return;
    if (_playingIndex == index) await _stopPlayback();
    final removed = widget.notes[index];
    final next = [...widget.notes]..removeAt(index);
    widget.onChanged(next);
    unawaited(_deleteSessionTake(removed.path));
  }

  Future<void> _deleteSessionTake(String path) async {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return;
    final name = p.basename(trimmed);
    if (!name.startsWith('voice_') || name.startsWith('voice_note')) return;
    try {
      final file = File(trimmed);
      if (file.existsSync()) file.deleteSync();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('VOZ', style: AppTheme.kicker),
        const SizedBox(height: AppTheme.spaceSm),
        for (var i = 0; i < widget.notes.length; i++)
          Row(
            children: [
              const CassetteIcon(),
              const SizedBox(width: AppTheme.spaceSm),
              IconButton(
                onPressed: widget.enabled ? () => _togglePlay(i) : null,
                tooltip: _playingIndex == i ? 'Pausar' : 'Escuchar',
                icon: Icon(
                  _playingIndex == i ? Icons.pause : Icons.play_arrow,
                ),
                color: AppTheme.ink,
              ),
              Text(
                formatVoiceDuration(widget.notes[i].durationMs),
                style: AppTheme.ui,
              ),
              const Spacer(),
              IconButton(
                onPressed: widget.enabled ? () => _deleteAt(i) : null,
                tooltip: 'Borrar nota de voz',
                icon: const Icon(Icons.delete_outline),
                color: AppTheme.ink,
              ),
            ],
          ),
        Row(
          children: [
            if (widget.notes.isEmpty) const CassetteIcon(),
            if (widget.notes.isEmpty) const SizedBox(width: AppTheme.spaceSm),
            TextButton(
              onPressed: widget.enabled && !_recording ? _startRecord : null,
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