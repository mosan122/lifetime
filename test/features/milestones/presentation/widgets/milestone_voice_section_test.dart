import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/theme/app_theme.dart';
import 'package:lifetime/core/utils/bitacora_backup_json.dart';
import 'package:lifetime/domain/entities/milestone.dart';
import 'package:lifetime/features/milestones/presentation/widgets/cassette_icon.dart';
import 'package:lifetime/features/milestones/presentation/widgets/milestone_voice_section.dart';

void main() {
  test('formatea la duración de la nota de voz', () {
    expect(formatVoiceDuration(0), '0:00');
    expect(formatVoiceDuration(24000), '0:24');
    expect(formatVoiceDuration(75000), '1:15');
  });

  test('la copia incluye la nota de voz y un JSON antiguo sigue abriendo', () {
    final withVoice = Milestone(
      id: 'ms-voice',
      userId: 'u1',
      title: 'Con voz',
      eventDate: DateTime(2026, 7, 12),
      createdAt: DateTime(2026, 7, 12),
      voiceNotePath: '/tmp/voice.m4a',
      voiceNoteDurationMs: 24000,
    );
    final encoded = BitacoraBackupJson.encode([withVoice]);
    expect(encoded, contains('voice_note_path'));
    expect(encoded, contains('voice_note_duration_ms'));

    final decoded = BitacoraBackupJson.decodeMilestones(
      encoded,
      userId: 'u1',
    );
    expect(decoded.single.voiceNotePath, '/tmp/voice.m4a');
    expect(decoded.single.voiceNoteDurationMs, 24000);

    const legacy = '''
{
  "app": "LifeTime",
  "version": "2.0",
  "schema": "bitacora_milestones",
  "milestones": [
    {
      "id": "old-1",
      "user_id": "u1",
      "title": "Antiguo",
      "event_date": "2020-01-02",
      "created_at": "2020-01-02T00:00:00.000Z"
    }
  ]
}
''';
    final old = BitacoraBackupJson.decodeMilestones(legacy, userId: 'u1');
    expect(old.single.voiceNotePath, isNull);
    expect(old.single.title, 'Antiguo');
  });

  testWidgets('el bloque de voz muestra cassette y Grabar', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: MilestoneVoiceSection(
            enabled: true,
            path: null,
            durationMs: null,
            onChanged: (_, __) {},
          ),
        ),
      ),
    );

    expect(find.text('VOZ'), findsOneWidget);
    expect(find.text('Grabar'), findsOneWidget);
    expect(find.byType(CassetteIcon), findsOneWidget);
    expect(find.byIcon(Icons.mic), findsNothing);
  });
}
