import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/services/complete_story_prompt_store.dart';
import 'package:lifetime/core/utils/bitacora_backup_json.dart';
import 'package:lifetime/domain/entities/milestone.dart';
import 'package:lifetime/features/milestones/presentation/complete_story_topics.dart';
import 'package:lifetime/features/milestones/presentation/pages/complete_story_page.dart';
import 'package:lifetime/features/milestones/presentation/widgets/complete_story_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cada tema tiene dos o tres preguntas', () {
    expect(kCompleteStoryTopics, hasLength(6));
    for (final topic in kCompleteStoryTopics) {
      expect(topic.questions.length, inInclusiveRange(2, 3));
    }
  });

  test('el relato junta las respuestas escritas', () {
    final topic = kCompleteStoryTopics.first;
    final narrative = completeStoryNarrative(topic, ['Bellas artes', '']);
    expect(narrative, contains(topic.questions.first));
    expect(narrative, contains('Bellas artes'));
    expect(narrative, isNot(contains(topic.questions[1])));
  });

  test('la copia guarda la fecha de solo año y un JSON antiguo sigue en día', () {
    final milestone = Milestone(
      id: 'ms-year',
      userId: 'u1',
      title: 'Formación',
      eventDate: DateTime(2012, 1, 1),
      createdAt: DateTime(2012, 1, 1),
      datePrecision: 'year',
    );
    final encoded = BitacoraBackupJson.encode([milestone]);
    expect(encoded, contains('date_precision'));
    final decoded = BitacoraBackupJson.decodeMilestones(encoded, userId: 'u1');
    expect(decoded.single.datePrecision, 'year');
    expect(decoded.single.eventDate, DateTime(2012, 1, 1));

    const legacy = '''
{
  "app": "LifeTime",
  "version": "2.0",
  "milestones": [
    {
      "id": "old-1",
      "user_id": "u1",
      "title": "Antiguo",
      "event_date": "2018-04-02",
      "created_at": "2018-04-02T10:00:00.000Z"
    }
  ]
}
''';
    final old = BitacoraBackupJson.decodeMilestones(legacy, userId: 'u1');
    expect(old.single.datePrecision, 'day');
    expect(old.single.eventDate, DateTime(2018, 4, 2));
  });

  test('Ahora no oculta la tarjeta siete días', () async {
    SharedPreferences.setMockInitialValues({});
    final store = CompleteStoryPromptStore();
    final now = DateTime(2026, 12, 22);
    expect(await store.shouldShow(now: now), isTrue);
    await store.snoozeForSevenDays(now: now);
    expect(await store.shouldShow(now: now.add(const Duration(days: 6))), isFalse);
    expect(await store.shouldShow(now: now.add(const Duration(days: 7))), isTrue);
    await store.markDone();
    expect(await store.shouldShow(now: now.add(const Duration(days: 30))), isFalse);
  });

  testWidgets('la tarjeta saluda y ofrece empezar o aplazar', (tester) async {
    var started = false;
    var later = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CompleteStoryCard(
            name: 'Luis',
            onStart: () => started = true,
            onLater: () => later = true,
          ),
        ),
      ),
    );
    expect(
      find.text('Hola, Luis. ¿Quieres contarme más sobre ti?'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Tu formación, tu trabajo, dónde has vivido. Lo convertimos en hitos de tu vida.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Sí, empezamos'));
    await tester.tap(find.text('Ahora no'));
    expect(started, isTrue);
    expect(later, isTrue);
  });

  testWidgets('el selector muestra los temas y Terminar', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CompleteStoryPage()));
    expect(find.text('¿Por dónde empezamos?'), findsOneWidget);
    for (final topic in kCompleteStoryTopics) {
      expect(find.text(topic.label), findsOneWidget);
    }
    expect(find.text('Terminar'), findsOneWidget);
  });
}
