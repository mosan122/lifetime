import 'package:isar/isar.dart';

import '../../../../../domain/entities/milestone_voice_note.dart';

part 'voice_note_embed.g.dart';

@embedded
class VoiceNoteEmbed {
  String path = '';
  int? durationMs;

  static VoiceNoteEmbed fromDomain(MilestoneVoiceNote note) {
    return VoiceNoteEmbed()
      ..path = note.path
      ..durationMs = note.durationMs;
  }

  MilestoneVoiceNote toDomain() {
    return MilestoneVoiceNote(path: path, durationMs: durationMs);
  }
}
