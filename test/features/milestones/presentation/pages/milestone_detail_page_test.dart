import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/notifiers/people_faces_revision_notifier.dart';
import 'package:lifetime/core/theme/app_theme.dart';
import 'package:lifetime/data/models/milestone_model.dart';
import 'package:lifetime/domain/entities/milestone.dart';
import 'package:lifetime/domain/entities/milestone_contour.dart';
import 'package:lifetime/domain/entities/milestone_voice_note.dart';
import 'package:lifetime/features/milestones/data/datasources/isar_person_datasource.dart';
import 'package:lifetime/features/milestones/data/datasources/person_group_local_datasource.dart';
import 'package:lifetime/features/milestones/data/models/local/person_collection.dart';
import 'package:lifetime/features/milestones/presentation/bloc/relationship_tree_cubit.dart';
import 'package:lifetime/features/milestones/presentation/bloc/relationship_tree_state.dart';
import 'package:lifetime/features/milestones/presentation/pages/milestone_detail_page.dart';
import 'package:lifetime/features/milestones/presentation/widgets/milestone_place_map.dart';
import 'package:lifetime/features/milestones/presentation/widgets/person_avatar_badge.dart';
import 'package:lifetime/injection_container.dart';
import 'package:mocktail/mocktail.dart';

class _MockPersonDs extends Mock implements IsarPersonDataSource {}

class _MockGroups extends Mock implements PersonGroupLocalDataSource {}

class _MockTree extends Mock implements RelationshipTreeCubit {}

void main() {
  final tDate = DateTime(2026, 4, 26);

  MilestoneModel makeMilestone({
    String id = 'ms-1',
    String title = 'Mi 30 cumpleaños',
    String? description = 'Fue un día especial.',
    String? locationName = 'Madrid',
    String? driveFileId,
    List<String> participants = const ['Ana', 'Luis'],
  }) =>
      MilestoneModel(
        id: id,
        userId: 'user-1',
        title: title,
        description: description,
        participants: participants,
        media: const [],
        eventDate: tDate,
        locationName: locationName,
        latitude: locationName != null ? 40.4168 : null,
        longitude: locationName != null ? -3.7038 : null,
        categoryId: 'familia',
        isPublic: false,
        createdAt: tDate,
        driveFileId: driveFileId,
      );

  // ── heroTag ───────────────────────────────────────────────────────────────

  group('MilestoneDetailPage.heroTag', () {
    test('returns the same value for the same ID (idempotent)', () {
      expect(
        MilestoneDetailPage.heroTag('ms-1'),
        equals(MilestoneDetailPage.heroTag('ms-1')),
      );
    });

    test('differs for different milestone IDs', () {
      expect(
        MilestoneDetailPage.heroTag('ms-1'),
        isNot(equals(MilestoneDetailPage.heroTag('ms-2'))),
      );
    });

    test('contains the milestone ID — source and destination tags must match', () {
      const id = 'unique-abc-123';
      expect(MilestoneDetailPage.heroTag(id), contains(id));
    });

    test('is non-empty', () {
      expect(MilestoneDetailPage.heroTag('ms-1'), isNotEmpty);
    });

    test('source card and detail page produce equal tags for the same milestone', () {
      final milestone = makeMilestone(id: 'ms-hero');
      // Simulate what _MediaCard does and what MilestoneDetailPage does.
      final cardTag = MilestoneDetailPage.heroTag(milestone.id);
      final pageTag = MilestoneDetailPage.heroTag(milestone.id);
      expect(cardTag, equals(pageTag));
    });
  });

  // ── formatForSharing ─────────────────────────────────────────────────────

  group('MilestoneDetailPage.formatForSharing', () {
    test('includes the title', () {
      final text = MilestoneDetailPage.formatForSharing(makeMilestone());
      expect(text, contains('Mi 30 cumpleaños'));
    });

    test('includes date in dd/mm/yyyy format', () {
      final text = MilestoneDetailPage.formatForSharing(makeMilestone());
      expect(text, contains('26/04/2026'));
    });

    test('includes description when available', () {
      final text = MilestoneDetailPage.formatForSharing(
        makeMilestone(description: 'Un día increíble.'),
      );
      expect(text, contains('Un día increíble.'));
    });

    test('includes location emoji and name when locationName is set', () {
      final text = MilestoneDetailPage.formatForSharing(
        makeMilestone(locationName: 'Sevilla'),
      );
      expect(text, contains('📍'));
      expect(text, contains('Sevilla'));
    });

    test('omits location line when locationName is null', () {
      final text = MilestoneDetailPage.formatForSharing(
        makeMilestone(locationName: null),
      );
      expect(text, isNot(contains('📍')));
    });

    test('is non-empty when description is null', () {
      final text = MilestoneDetailPage.formatForSharing(
        makeMilestone(description: null),
      );
      expect(text, isNotEmpty);
    });

    test('is non-empty when description is empty string', () {
      final text = MilestoneDetailPage.formatForSharing(
        makeMilestone(description: ''),
      );
      expect(text, isNotEmpty);
    });

    test('always contains LifeTime signature', () {
      final text = MilestoneDetailPage.formatForSharing(makeMilestone());
      expect(text, contains('LifeTime'));
    });

    test('handles fully null optional fields without throwing', () {
      final text = MilestoneDetailPage.formatForSharing(
        makeMilestone(description: null, locationName: null),
      );
      expect(text, isNotEmpty);
      expect(text, contains('Mi 30 cumpleaños'));
      expect(text, contains('LifeTime'));
    });

    test('includes book emoji at the start', () {
      final text = MilestoneDetailPage.formatForSharing(makeMilestone());
      expect(text, contains('📖'));
    });

    test('includes calendar emoji for date', () {
      final text = MilestoneDetailPage.formatForSharing(makeMilestone());
      expect(text, contains('📅'));
    });
  });

  // ── Argument contract ────────────────────────────────────────────────────

  group('MilestoneDetailPage — navigation argument contract', () {
    test('constructs with null accessToken (text-only milestone)', () {
      final page = MilestoneDetailPage(
        milestone: makeMilestone(),
        accessToken: null,
      );
      expect(page.milestone.id, equals('ms-1'));
      expect(page.accessToken, isNull);
    });

    test('constructs with null driveFileId (no Drive photo)', () {
      final page = MilestoneDetailPage(
        milestone: makeMilestone(driveFileId: null),
        accessToken: 'ya29.token',
      );
      expect(page.milestone.driveFileId, isNull);
    });

    test('constructs with both driveFileId and accessToken (full media)', () {
      final page = MilestoneDetailPage(
        milestone: makeMilestone(driveFileId: 'drive-file-id'),
        accessToken: 'ya29.token',
      );
      expect(page.milestone.driveFileId, equals('drive-file-id'));
      expect(page.accessToken, equals('ya29.token'));
    });

    test('constructs with fully minimal milestone (all optionals null)', () {
      final minimal = MilestoneModel(
        id: 'ms-min',
        userId: 'u-1',
        title: 'Minimal',
        description: null,
        participants: const [],
        media: const [],
        eventDate: tDate,
        locationName: null,
        latitude: null,
        longitude: null,
        categoryId: 'general',
        isPublic: false,
        createdAt: tDate,
      );
      final page = MilestoneDetailPage(milestone: minimal);
      expect(page.milestone.id, equals('ms-min'));
      expect(page.accessToken, isNull);
    });

    test('milestone passed to page preserves all fields exactly', () {
      final original = makeMilestone(
        id: 'ms-original',
        title: 'Original Title',
        description: 'Original description.',
        participants: ['Ana', 'Luis'],
      );
      final page = MilestoneDetailPage(milestone: original);

      expect(page.milestone.id, equals('ms-original'));
      expect(page.milestone.title, equals('Original Title'));
      expect(page.milestone.description, equals('Original description.'));
      expect(page.milestone.participants, equals(['Ana', 'Luis']));
      expect(page.milestone.categoryId, equals('familia'));
      expect(page.milestone.eventDate, equals(tDate));
    });

    test('heroTag derived from milestone.id stays consistent after construction', () {
      final milestone = makeMilestone(id: 'ms-nav');
      final page = MilestoneDetailPage(milestone: milestone);

      // Same ID → same tag, every time
      expect(
        MilestoneDetailPage.heroTag(page.milestone.id),
        equals(MilestoneDetailPage.heroTag(milestone.id)),
      );
    });
  });

  testWidgets(
      'la hoja pone la fecha a la derecha del título y el relato antes de la voz',
      (tester) async {
    final milestone = Milestone(
      id: 'diary-1',
      userId: 'u1',
      title: 'Cena en casa',
      description: 'Fue una noche larga.',
      eventDate: DateTime(2026, 4, 26),
      createdAt: DateTime(2026, 4, 26),
      locationName: 'Cabrales',
      voiceNotes: const [
        MilestoneVoiceNote(path: '/tmp/diary.m4a', durationMs: 2000),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MilestoneDiaryBody(milestone: milestone)),
      ),
    );

    final title = tester.getTopLeft(find.text('Cena en casa'));
    final date = tester.getTopLeft(find.text('26 abril'));
    final story = tester.getTopLeft(find.text('Fue una noche larga.'));
    final place = tester.getTopLeft(find.text('Cabrales'));
    final voice = tester.getTopLeft(find.byTooltip('Escuchar'));
    expect(date.dy, title.dy);
    expect(date.dx, greaterThan(title.dx));
    expect(title.dy, lessThan(story.dy));
    expect(story.dy, lessThan(place.dy));
    expect(place.dy, lessThan(voice.dy));
  });

  testWidgets('sin coordenadas muestra la dirección y no el contorno',
      (tester) async {
    final milestone = Milestone(
      id: 'diary-2',
      userId: 'u1',
      title: 'Sin punto',
      eventDate: DateTime(2026, 4, 26),
      createdAt: DateTime(2026, 4, 26),
      locationName: 'Casa de Ana',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MilestoneDiaryBody(milestone: milestone),
        ),
      ),
    );
    expect(find.text('Casa de Ana'), findsOneWidget);
    expect(find.byType(MilestonePlaceMap), findsNothing);
  });

  test('un hito sin coordenadas no pide contorno', () {
    final milestone = Milestone(
      id: 'diary-3',
      userId: 'u1',
      title: 'Texto',
      eventDate: DateTime(2026, 4, 26),
      createdAt: DateTime(2026, 4, 26),
      locationName: 'Solo texto',
    );
    expect(milestoneNeedsContourFetch(milestone), isFalse);
  });

  test('un fallo de contorno no impide mostrar la hoja', () {
    expect(contourAfterFetchFailure(null), isNull);
  });

  test('un contorno ya consultado y vacío no se vuelve a pedir', () {
    final milestone = Milestone(
      id: 'diary-4',
      userId: 'u1',
      title: 'Sin silueta',
      eventDate: DateTime(2026, 4, 26),
      createdAt: DateTime(2026, 4, 26),
      locationName: 'Cabrales',
      latitude: 43.3,
      longitude: -4.8,
      contour: const MilestoneContour(name: '', ring: []),
    );
    expect(milestoneNeedsContourFetch(milestone), isFalse);
  });

  testWidgets('con contorno la hoja muestra el mapa del lugar', (tester) async {
    final milestone = Milestone(
      id: 'diary-5',
      userId: 'u1',
      title: 'Con zona',
      eventDate: DateTime(2026, 4, 26),
      createdAt: DateTime(2026, 4, 26),
      locationName: 'Cabrales',
      latitude: 43.3,
      longitude: -4.8,
      contour: const MilestoneContour(
        name: 'Cabrales',
        ring: [
          ContourPoint(latitude: 43.3, longitude: -4.8),
          ContourPoint(latitude: 43.31, longitude: -4.81),
          ContourPoint(latitude: 43.32, longitude: -4.79),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MilestoneDiaryBody(milestone: milestone),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(MilestonePlaceMap), findsOneWidget);
    expect(find.text('© OpenStreetMap'), findsOneWidget);
  });

  testWidgets('con coordenadas y sin contorno solo muestra la dirección',
      (tester) async {
    final milestone = Milestone(
      id: 'diary-6',
      userId: 'u1',
      title: 'Sin silueta',
      eventDate: DateTime(2026, 4, 26),
      createdAt: DateTime(2026, 4, 26),
      locationName: 'Cabrales',
      latitude: 43.3,
      longitude: -4.8,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MilestoneDiaryBody(milestone: milestone),
        ),
      ),
    );
    expect(find.byType(MilestonePlaceMap), findsNothing);
    expect(find.text('Cabrales'), findsOneWidget);
  });

  testWidgets('la hoja muestra a las personas entre el título y el relato',
      (tester) async {
    await sl.reset();
    final people = _MockPersonDs();
    final me = PersonCollection()
      ..id = 'me'
      ..name = 'Fernando';
    when(() => people.fetchByIds(any())).thenAnswer((_) async => [me]);
    sl.registerSingleton<IsarPersonDataSource>(people);
    sl.registerSingleton<PeopleFacesRevisionNotifier>(
      PeopleFacesRevisionNotifier(),
    );
    addTearDown(sl.reset);

    final milestone = Milestone(
      id: 'diary-people',
      userId: 'u1',
      title: 'Cena en casa',
      description: 'Fue una noche larga.',
      eventDate: DateTime(2026, 4, 26),
      createdAt: DateTime(2026, 4, 26),
      participantIds: const ['me'],
      protagonistIds: const ['me'],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MilestoneDiaryBody(milestone: milestone)),
      ),
    );
    await tester.pump();

    final titleY = tester.getTopLeft(find.text('Cena en casa')).dy;
    final personY = tester.getTopLeft(find.text('Fernando')).dy;
    final storyY = tester.getTopLeft(find.text('Fue una noche larga.')).dy;
    expect(titleY, lessThan(personY));
    expect(personY, lessThan(storyY));
    final avatar =
        tester.widget<PersonCircleAvatar>(find.byType(PersonCircleAvatar));
    expect(avatar.borderColor, AppTheme.ink);
  });

  testWidgets('sin relato el mapa sube y no queda el hueco', (tester) async {
    final milestone = Milestone(
      id: 'diary-empty-story',
      userId: 'u1',
      title: 'Sin relato',
      eventDate: DateTime(2026, 4, 26),
      createdAt: DateTime(2026, 4, 26),
      locationName: 'Cabrales',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MilestoneDiaryBody(milestone: milestone)),
      ),
    );
    expect(find.text('Sin relato guardado.'), findsNothing);
    final title = tester.getBottomLeft(find.text('Sin relato'));
    final place = tester.getTopLeft(find.text('Cabrales'));
    expect(place.dy - title.dy, lessThan(48));
  });

  testWidgets('un toque en la persona de la hoja no cambia protagonistas',
      (tester) async {
    await sl.reset();
    final people = _MockPersonDs();
    final groups = _MockGroups();
    final tree = _MockTree();
    final me = PersonCollection()
      ..id = 'me'
      ..name = 'Fernando';
    when(() => people.fetchByIds(any())).thenAnswer((_) async => [me]);
    when(() => groups.fetchAllGroupsOrdered()).thenAnswer((_) async => []);
    when(() => groups.buildPersonIdToGroupIds())
        .thenAnswer((_) async => <String, List<String>>{});
    when(() => tree.state).thenReturn(const RelationshipTreeState());
    when(() => tree.stream).thenAnswer((_) => const Stream.empty());
    when(() => tree.setCenterPerson(any())).thenAnswer((_) async {});
    when(() => tree.close()).thenAnswer((_) async {});
    sl.registerSingleton<IsarPersonDataSource>(people);
    sl.registerSingleton<PersonGroupLocalDataSource>(groups);
    sl.registerSingleton<RelationshipTreeCubit>(tree);
    sl.registerSingleton<PeopleFacesRevisionNotifier>(
      PeopleFacesRevisionNotifier(),
    );
    addTearDown(sl.reset);

    final milestone = Milestone(
      id: 'diary-tap',
      userId: 'u1',
      title: 'Cena en casa',
      description: 'Fue una noche larga.',
      eventDate: DateTime(2026, 4, 26),
      createdAt: DateTime(2026, 4, 26),
      participantIds: const ['me'],
      protagonistIds: const ['me'],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MilestoneDiaryBody(milestone: milestone)),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Fernando'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(milestone.protagonistIds, ['me']);
  });
}
