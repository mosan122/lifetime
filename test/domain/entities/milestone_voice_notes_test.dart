import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/domain/entities/milestone_voice_note.dart';

void main() {
  test('un hito antiguo con una sola ruta se lee como la primera nota', () {
    final notes = resolveMilestoneVoiceNotes(
      voiceNotes: const [],
      voiceNotePath: '/tmp/voice.m4a',
      voiceNoteDurationMs: 24000,
    );
    expect(notes, hasLength(1));
    expect(notes.single.path, '/tmp/voice.m4a');
    expect(notes.single.durationMs, 24000);
  });

  test('la lista nueva gana sobre la ruta antigua', () {
    final notes = resolveMilestoneVoiceNotes(
      voiceNotes: const [
        MilestoneVoiceNote(path: '/tmp/a.m4a', durationMs: 1000),
        MilestoneVoiceNote(path: '/tmp/b.m4a', durationMs: 2000),
      ],
      voiceNotePath: '/tmp/old.m4a',
      voiceNoteDurationMs: 9,
    );
    expect(notes.map((n) => n.path), ['/tmp/a.m4a', '/tmp/b.m4a']);
  });
}
