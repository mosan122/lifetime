import 'package:equatable/equatable.dart';

class MilestoneVoiceNote extends Equatable {
  final String path;
  final int? durationMs;

  const MilestoneVoiceNote({
    required this.path,
    this.durationMs,
  });

  @override
  List<Object?> get props => [path, durationMs];
}

/// La lista nueva gana. Si está vacía, la ruta antigua cuenta como la primera nota.
List<MilestoneVoiceNote> resolveMilestoneVoiceNotes({
  required List<MilestoneVoiceNote> voiceNotes,
  String? voiceNotePath,
  int? voiceNoteDurationMs,
}) {
  final current = voiceNotes
      .where((note) => note.path.trim().isNotEmpty)
      .toList(growable: false);
  if (current.isNotEmpty) return current;
  final legacy = (voiceNotePath ?? '').trim();
  if (legacy.isEmpty) return const [];
  return [MilestoneVoiceNote(path: legacy, durationMs: voiceNoteDurationMs)];
}
