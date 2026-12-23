import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/theme/app_theme.dart';
import 'package:lifetime/core/utils/bitacora_backup_json.dart';
import 'package:lifetime/domain/entities/milestone.dart';
import 'package:lifetime/domain/entities/milestone_voice_note.dart';
import 'package:lifetime/features/milestones/presentation/widgets/cassette_icon.dart';
import 'package:lifetime/features/milestones/presentation/widgets/milestone_voice_section.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _FakeVoiceRecorder implements VoiceRecorder {
  String? startedPath;
  int starts = 0;

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<void> start(String path) async {
    starts++;
    startedPath = path;
    File(path).writeAsBytesSync(const [1, 2, 3]);
  }

  @override
  Future<String?> stop() async {
    final path = startedPath;
    if (path != null) {
      File(path).writeAsBytesSync(const [1, 2, 3]);
    }
    return path;
  }

  @override
  Future<void> dispose() async {}
}

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.root);
  final String root;

  @override
  Future<String?> getTemporaryPath() async => root;
}

void main() {
  late PathProviderPlatform originalPathProvider;
  late Directory voiceTemp;

  setUp(() async {
    originalPathProvider = PathProviderPlatform.instance;
    voiceTemp = await Directory.systemTemp.createTemp('voice_widget_');
    PathProviderPlatform.instance = _FakePathProvider(voiceTemp.path);
  });

  tearDown(() async {
    PathProviderPlatform.instance = originalPathProvider;
    if (await voiceTemp.exists()) {
      await voiceTemp.delete(recursive: true);
    }
  });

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

  test('la copia guarda varias notas y un JSON de una sola ruta las recupera', () {
    final withVoices = Milestone(
      id: 'ms-voices',
      userId: 'u1',
      title: 'Dos voces',
      eventDate: DateTime(2026, 7, 12),
      createdAt: DateTime(2026, 7, 12),
      voiceNotes: const [
        MilestoneVoiceNote(path: '/tmp/a.m4a', durationMs: 1000),
        MilestoneVoiceNote(path: '/tmp/b.m4a', durationMs: 2000),
      ],
    );
    final encoded = BitacoraBackupJson.encode([withVoices]);
    expect(encoded, contains('voice_notes'));
    expect(encoded, contains('/tmp/a.m4a'));
    expect(encoded, contains('/tmp/b.m4a'));

    final decoded = BitacoraBackupJson.decodeMilestones(encoded, userId: 'u1');
    expect(decoded.single.voiceNotes.map((n) => n.path), [
      '/tmp/a.m4a',
      '/tmp/b.m4a',
    ]);
    expect(decoded.single.voiceNotePath, '/tmp/a.m4a');

    const legacyVoice = '''
{
  "app": "LifeTime",
  "version": "2.0",
  "schema": "bitacora_milestones",
  "milestones": [
    {
      "id": "old-voice",
      "user_id": "u1",
      "title": "Una voz",
      "event_date": "2020-01-02",
      "created_at": "2020-01-02T00:00:00.000Z",
      "voice_note_path": "/tmp/old.m4a",
      "voice_note_duration_ms": 1500
    }
  ]
}
''';
    final legacy = BitacoraBackupJson.decodeMilestones(legacyVoice, userId: 'u1');
    expect(legacy.single.voiceNotes, hasLength(1));
    expect(legacy.single.voiceNotes.single.path, '/tmp/old.m4a');
    expect(legacy.single.voiceNotes.single.durationMs, 1500);
  });

  testWidgets('el bloque de voz muestra cassette y Grabar', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: MilestoneVoiceSection(
            enabled: true,
            notes: const [],
            onChanged: (_) {},
            onCancelRecording: () {},
          ),
        ),
      ),
    );

    expect(find.text('VOZ'), findsOneWidget);
    expect(find.text('Grabar'), findsOneWidget);
    expect(find.byType(CassetteIcon), findsOneWidget);
    expect(find.byIcon(Icons.mic), findsNothing);
  });

  testWidgets('Grabar abre la hoja con Detener', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: MilestoneVoiceSection(
            enabled: true,
            notes: const [],
            onChanged: (_) {},
            onCancelRecording: () {},
            recorder: _FakeVoiceRecorder(),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Grabar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Grabando'), findsOneWidget);
    expect(find.text('Detener'), findsOneWidget);
  });

  testWidgets('stopAndDiscard no añade una nota nueva', (tester) async {
    final key = GlobalKey<MilestoneVoiceSectionState>();
    final recorder = _FakeVoiceRecorder();
    var changes = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: MilestoneVoiceSection(
            key: key,
            enabled: true,
            notes: const [],
            onChanged: (_) => changes++,
            onCancelRecording: () {},
            recorder: recorder,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Grabar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Grabando'), findsOneWidget);
    final take = recorder.startedPath;
    expect(take, isNotNull);
    expect(File(take!).existsSync(), isTrue);
    await key.currentState!.stopAndDiscard();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(changes, 0);
    expect(find.text('Grabando'), findsNothing);
    expect(File(take).existsSync(), isFalse);
    final path = tester
        .widget<MilestoneVoiceSection>(find.byType(MilestoneVoiceSection));
    expect(path.notes, isEmpty);
  });

  testWidgets('cancelar el hito borra las tomas de la sesión ya detenidas',
      (tester) async {
    final key = GlobalKey<MilestoneVoiceSectionState>();
    var notes = <MilestoneVoiceNote>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: MilestoneVoiceSection(
            key: key,
            enabled: true,
            notes: notes,
            onChanged: (next) => notes = next,
            onCancelRecording: () {},
            recorder: _FakeVoiceRecorder(),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Grabar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Detener'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(notes, hasLength(1));
    final take = notes.single.path;
    expect(File(take).existsSync(), isTrue);

    await key.currentState!.discardUnsavedTakes();
    await tester.pump();
    expect(File(take).existsSync(), isFalse);
  });

  testWidgets('Atrás durante la toma la conserva y cierra la hoja',
      (tester) async {
    final recorder = _FakeVoiceRecorder();
    var notes = <MilestoneVoiceNote>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: MilestoneVoiceSection(
            enabled: true,
            notes: notes,
            onChanged: (next) => notes = next,
            onCancelRecording: () {},
            recorder: recorder,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Grabar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Grabando'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Grabando'), findsNothing);
    expect(notes, hasLength(1));
    expect(find.text('Grabar'), findsOneWidget);
  });

  testWidgets('la hoja de grabación ofrece Cancelar el hito', (tester) async {
    var cancelled = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: MilestoneVoiceSection(
            enabled: true,
            notes: const [],
            onChanged: (_) {},
            onCancelRecording: () {},
            onCancelMilestone: () => cancelled = true,
            recorder: _FakeVoiceRecorder(),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Grabar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Cancelar'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(cancelled, isTrue);
    expect(find.text('Grabando'), findsNothing);
  });

  testWidgets('dos toques seguidos en Grabar inician una sola toma',
      (tester) async {
    final recorder = _FakeVoiceRecorder();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: MilestoneVoiceSection(
            enabled: true,
            notes: const [],
            onChanged: (_) {},
            onCancelRecording: () {},
            recorder: recorder,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Grabar'));
    await tester.tap(find.text('Grabar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(recorder.starts, 1);
  });
}
