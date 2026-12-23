import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/theme/app_theme.dart';
import 'package:lifetime/domain/entities/milestone_voice_note.dart';
import 'package:lifetime/features/milestones/presentation/widgets/milestone_voice_section.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _FakeVoiceRecorder implements VoiceRecorder {
  int starts = 0;
  String? startedPath;

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<void> start(String path) async {
    starts++;
    startedPath = path;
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
    voiceTemp = await Directory.systemTemp.createTemp('voice_back_');
    PathProviderPlatform.instance = _FakePathProvider(voiceTemp.path);
  });

  tearDown(() async {
    PathProviderPlatform.instance = originalPathProvider;
    if (await voiceTemp.exists()) {
      await voiceTemp.delete(recursive: true);
    }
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

    final grabar = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Grabar'),
    );
    grabar.onPressed!();
    grabar.onPressed!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(recorder.starts, 1);
  });
}
