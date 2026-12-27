import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/failures/failure.dart';
import 'package:lifetime/core/notifiers/cloud_sync_activity_notifier.dart';
import 'package:lifetime/core/notifiers/people_faces_revision_notifier.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lifetime/core/services/place_autocomplete_service.dart';
import 'package:lifetime/core/services/premium_service.dart';
import 'package:lifetime/core/theme/app_theme.dart';
import 'package:lifetime/domain/entities/media_item.dart';
import 'package:lifetime/domain/entities/milestone.dart';
import 'package:lifetime/domain/entities/milestone_contour.dart';
import 'package:lifetime/domain/entities/milestone_voice_note.dart';
import 'package:lifetime/domain/repositories/milestone_repository.dart';
import 'package:lifetime/domain/services/face_cropper_service.dart';
import 'package:lifetime/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:lifetime/features/milestones/data/datasources/isar_category_datasource.dart';
import 'package:lifetime/features/milestones/data/datasources/isar_person_datasource.dart';
import 'package:lifetime/features/milestones/data/models/local/category_collection.dart';
import 'package:lifetime/features/milestones/data/models/local/person_collection.dart';
import 'package:lifetime/features/milestones/domain/usecases/create_milestone_usecase.dart';
import 'package:lifetime/features/milestones/domain/usecases/delete_milestone_usecase.dart';
import 'package:lifetime/features/milestones/domain/usecases/get_milestones_usecase.dart';
import 'package:lifetime/features/milestones/domain/usecases/update_milestone_usecase.dart';
import 'package:lifetime/features/milestones/presentation/bloc/create_milestone_cubit.dart';
import 'package:lifetime/features/milestones/presentation/bloc/delete_milestone_cubit.dart';
import 'package:lifetime/features/milestones/presentation/bloc/edit_milestone_cubit.dart';
import 'package:lifetime/features/milestones/presentation/bloc/map_cubit.dart';
import 'package:lifetime/features/milestones/presentation/bloc/milestone_timeline_cubit.dart';
import 'package:lifetime/features/milestones/presentation/pages/add_milestone_page.dart';
import 'package:lifetime/features/milestones/presentation/pages/milestone_detail_page.dart';
import 'package:lifetime/features/milestones/presentation/widgets/milestone_place_map.dart';
import 'package:lifetime/features/milestones/presentation/pages/milestones_map_page.dart';
import 'package:lifetime/features/milestones/presentation/pages/timeline_page.dart';
import 'package:lifetime/injection_container.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuth extends Mock implements AuthCubit {}

class _MockPersonDs extends Mock implements IsarPersonDataSource {}

class _MockCategoryDs extends Mock implements IsarCategoryDataSource {}

class _MockFace extends Mock implements FaceCropperService {}

class _MemoryMilestones implements MilestoneRepository {
  final items = <Milestone>[];

  @override
  Future<Either<Failure, Milestone>> createMilestone({
    String? title,
    required String userNote,
    required DateTime eventDate,
    int? savedLocationId,
    String? locationName,
    String? locationCity,
    String? locationCountry,
    double? latitude,
    double? longitude,
    String? categoryId,
    List<String> participants = const [],
    List<String> protagonistIds = const [],
    bool isPublic = false,
    String? driveFileId,
    String? imageBase64,
    List<String> localMediaPaths = const [],
    List<MediaType> localMediaTypes = const [],
    String? voiceNotePath,
    int? voiceNoteDurationMs,
    List<MilestoneVoiceNote> voiceNotes = const [],
    MilestoneContour? contour,
    String datePrecision = 'day',
  }) async {
    final milestone = Milestone(
      id: 'ms-${items.length + 1}',
      userId: 'local',
      title: (title ?? '').trim().isEmpty ? 'Sin título' : title!.trim(),
      description: userNote,
      eventDate: eventDate,
      createdAt: eventDate,
      locationName: locationName,
      latitude: latitude,
      longitude: longitude,
      categoryId: categoryId ?? 'otros',
      datePrecision: datePrecision,
    );
    items.add(milestone);
    return Right(milestone);
  }

  @override
  Future<Either<Failure, List<Milestone>>> getMilestones() async =>
      Right(List<Milestone>.from(items));

  @override
  Future<Either<Failure, void>> syncFromCloud() async => const Right(null);

  @override
  Future<Either<Failure, Milestone>> getMilestoneById(String id) async {
    final match = items.where((m) => m.id == id);
    if (match.isEmpty) {
      return const Left(DatabaseFailure('missing'));
    }
    return Right(match.first);
  }

  @override
  Future<Either<Failure, void>> deleteMilestone(
    String id, {
    String? accessToken,
  }) async {
    items.removeWhere((m) => m.id == id);
    return const Right(null);
  }

  @override
  Future<Either<Failure, Milestone>> updateMilestone({
    required String id,
    required String title,
    required String description,
    String? categoryId,
    DateTime? eventDate,
    int? savedLocationId,
    String? locationName,
    String? locationCity,
    String? locationCountry,
    double? latitude,
    double? longitude,
    List<String> participantIds = const [],
    List<String> protagonistIds = const [],
    List<MediaItem> mediaToKeep = const [],
    List<File> newMediaFiles = const [],
    List<MediaType> newMediaTypes = const [],
    int? galleryCoverIndex,
    String? voiceNotePath,
    int? voiceNoteDurationMs,
    bool clearVoiceNote = false,
    List<MilestoneVoiceNote>? voiceNotes,
    MilestoneContour? contour,
    bool clearContour = false,
    bool clearLocation = false,
    bool clearCoordinates = false,
    String? datePrecision,
  }) async {
    final index = items.indexWhere((m) => m.id == id);
    if (index < 0) return const Left(DatabaseFailure('missing'));
    final prev = items[index];
    final updated = Milestone(
      id: prev.id,
      userId: prev.userId,
      title: title,
      description: description,
      eventDate: eventDate ?? prev.eventDate,
      createdAt: prev.createdAt,
      locationName: locationName ?? prev.locationName,
      latitude: latitude ?? prev.latitude,
      longitude: longitude ?? prev.longitude,
      categoryId: categoryId ?? prev.categoryId,
      datePrecision: datePrecision ?? prev.datePrecision,
      contour: clearContour ? null : (contour ?? prev.contour),
      voiceNotes: voiceNotes ?? prev.voiceNotes,
      mediaItems: mediaToKeep,
    );
    items[index] = updated;
    return Right(updated);
  }

  @override
  Future<Either<Failure, Milestone>> updateMilestoneContour({
    required String id,
    required MilestoneContour contour,
  }) async {
    final index = items.indexWhere((m) => m.id == id);
    if (index < 0) return const Left(DatabaseFailure('missing'));
    final prev = items[index];
    final updated = Milestone(
      id: prev.id,
      userId: prev.userId,
      title: prev.title,
      description: prev.description,
      eventDate: prev.eventDate,
      createdAt: prev.createdAt,
      locationName: prev.locationName,
      latitude: prev.latitude,
      longitude: prev.longitude,
      categoryId: prev.categoryId,
      contour: contour,
      voiceNotes: prev.voiceNotes,
      mediaItems: prev.mediaItems,
    );
    items[index] = updated;
    return Right(updated);
  }

  @override
  Future<Either<Failure, Milestone>> setGalleryCoverIndex({
    required String id,
    required int index,
  }) async =>
      getMilestoneById(id);

  @override
  Future<Either<Failure, int>> importFromBackupJson(String json) async =>
      const Right(0);
}

AuthCubit _auth() {
  final auth = _MockAuth();
  when(() => auth.state).thenReturn(const AuthUnauthenticated());
  when(() => auth.stream).thenAnswer((_) => const Stream<AuthState>.empty());
  when(() => auth.close()).thenAnswer((_) async {});
  return auth;
}

Future<void> _register(_MemoryMilestones repo) async {
  await sl.reset();
  final people = _MockPersonDs();
  when(() => people.getRootUser()).thenAnswer((_) async => null);
  when(() => people.fetchByIds(any())).thenAnswer((_) async => []);
  final categories = _MockCategoryDs();
  final otros = CategoryCollection()
    ..id = 'otros'
    ..name = 'Otros'
    ..iconName = 'category'
    ..colorValue = 0xFF000000;
  when(() => categories.ensureSeeded()).thenAnswer((_) async {});
  when(() => categories.fetchAll()).thenAnswer((_) async => [otros]);
  when(() => categories.fetchByCategoryId(any())).thenAnswer((_) async => otros);

  sl.registerSingleton<MilestoneRepository>(repo);
  sl.registerSingleton<IsarPersonDataSource>(people);
  sl.registerSingleton<IsarCategoryDataSource>(categories);
  sl.registerSingleton<FaceCropperService>(_MockFace());
  sl.registerSingleton<PeopleFacesRevisionNotifier>(
    PeopleFacesRevisionNotifier(),
  );
  sl.registerSingleton<CloudSyncActivityNotifier>(CloudSyncActivityNotifier());
  sl.registerSingleton<PremiumService>(PremiumService());
  sl.registerFactory(() => CreateMilestoneCubit(
        CreateMilestoneUseCase(repo),
        sl<PremiumService>(),
      ));
  sl.registerFactory(
    () => EditMilestoneCubit(UpdateMilestoneUseCase(repo)),
  );
  sl.registerFactory(
    () => DeleteMilestoneCubit(DeleteMilestoneUseCase(repo)),
  );
  sl.registerFactory(() => UpdateMilestoneUseCase(repo));
  sl.registerFactory(
    () => MilestoneTimelineCubit(GetMilestonesUseCase(repo)),
  );
}

Widget _app(Widget home, AuthCubit auth) {
  return BlocProvider<AuthCubit>.value(
    value: auth,
    child: MaterialApp(
      theme: AppTheme.light,
      home: home,
    ),
  );
}

void main() {
  late _MemoryMilestones repo;
  late AuthCubit auth;

  setUp(() async {
    NominatimRateLimit.resetForTest();
    repo = _MemoryMilestones();
    auth = _auth();
    await _register(repo);
  });

  tearDown(() async {
    await sl.reset();
  });

  testWidgets('crear un hito y volver muestra el título en la bitácora',
      (tester) async {
    await tester.pumpWidget(_app(const TimelinePage(), auth));
    await tester.pumpAndSettle();
    expect(find.text('Tu bitácora está vacía'), findsOneWidget);

    await tester.tap(find.byTooltip('Nuevo hito'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Primer hito');
    await tester.pump();
    await tester.ensureVisible(find.text('Guardar'));
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Primer hito'), findsWidgets);

    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(find.text('Tu bitácora está vacía'), findsNothing);
    expect(find.text('Primer hito'), findsOneWidget);
  });

  testWidgets('editar el título y volver actualiza la bitácora', (tester) async {
    repo.items.add(
      Milestone(
        id: 'ms-1',
        userId: 'local',
        title: 'Titulo viejo',
        description: 'Relato',
        eventDate: DateTime(2026, 4, 26),
        createdAt: DateTime(2026, 4, 26),
        categoryId: 'otros',
      ),
    );
    await tester.pumpWidget(_app(const TimelinePage(), auth));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Titulo viejo'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Titulo nuevo');
    await tester.pump();
    await tester.ensureVisible(find.text('Actualizar'));
    await tester.tap(find.text('Actualizar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(find.text('Titulo nuevo'), findsOneWidget);
    expect(find.text('Titulo viejo'), findsNothing);
  });

  testWidgets('eliminar desde editar quita el hito de la bitácora',
      (tester) async {
    repo.items.add(
      Milestone(
        id: 'ms-1',
        userId: 'local',
        title: 'Para borrar',
        description: 'Relato',
        eventDate: DateTime(2026, 4, 26),
        createdAt: DateTime(2026, 4, 26),
        categoryId: 'otros',
      ),
    );
    await tester.pumpWidget(_app(const TimelinePage(), auth));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Para borrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Editar'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Eliminar'));
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(find.text('¿Seguro? Esta acción no se puede deshacer.'), findsOneWidget);
    await tester.tap(find.text('Borrar'));
    await tester.pumpAndSettle();
    expect(find.text('Para borrar'), findsNothing);
    expect(find.text('Tu bitácora está vacía'), findsOneWidget);
  });

  testWidgets('abrir la hoja relee el hito guardado, no la copia de la tarjeta',
      (tester) async {
    repo.items.add(
      Milestone(
        id: 'ms-1',
        userId: 'local',
        title: 'Título guardado',
        description: 'Relato nuevo',
        eventDate: DateTime(2026, 4, 26),
        createdAt: DateTime(2026, 4, 26),
        voiceNotes: const [
          MilestoneVoiceNote(path: '/media/voz.m4a', durationMs: 1000),
        ],
      ),
    );
    await tester.pumpWidget(_app(const TimelinePage(), auth));
    await tester.pumpAndSettle();
    // La tarjeta muestra el título en memoria; al abrir, la hoja debe releer.
    repo.items[0] = Milestone(
      id: 'ms-1',
      userId: 'local',
      title: 'Título releído',
      description: 'Relato nuevo',
      eventDate: DateTime(2026, 4, 26),
      createdAt: DateTime(2026, 4, 26),
      voiceNotes: const [
        MilestoneVoiceNote(path: '/media/voz.m4a', durationMs: 1000),
      ],
    );
    await tester.tap(find.text('Título guardado'));
    await tester.pumpAndSettle();
    expect(find.text('Título releído'), findsOneWidget);
  });

  testWidgets('volver desde un hito del mapa no cierra el mapa', (tester) async {
    final milestone = Milestone(
      id: 'ms-map',
      userId: 'local',
      title: 'En el mapa',
      description: 'Relato',
      eventDate: DateTime(2026, 4, 26),
      createdAt: DateTime(2026, 4, 26),
      latitude: 43.3,
      longitude: -4.8,
      locationName: 'Cabrales',
      categoryId: 'otros',
      contour: const MilestoneContour(
        name: 'Cabrales',
        ring: [
          ContourPoint(latitude: 43.3, longitude: -4.8),
          ContourPoint(latitude: 43.31, longitude: -4.81),
          ContourPoint(latitude: 43.32, longitude: -4.79),
        ],
      ),
    );
    repo.items.add(milestone);
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () {
                Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => BlocProvider(
                      create: (_) => MapCubit(GetMilestonesUseCase(repo)),
                      child: MilestonesMapPage(
                        milestonesWithCoords: [milestone],
                      ),
                    ),
                  ),
                );
              },
              child: const Text('abrir mapa'),
            ),
          ),
        ),
        auth,
      ),
    );
    await tester.tap(find.text('abrir mapa'));
    await tester.pumpAndSettle();
    expect(find.byType(MilestonesMapPage), findsOneWidget);

    await tester.tap(find.byIcon(Icons.category));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver hito completo'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Editar'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Eliminar'));
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Borrar'));
    await tester.pumpAndSettle();
    expect(find.text('abrir mapa'), findsNothing);
    expect(find.byType(MilestonesMapPage), findsOneWidget);
  });

  testWidgets('desplazar la bitácora no lanza al medir el año', (tester) async {
    for (var i = 0; i < 8; i++) {
      repo.items.add(
        Milestone(
          id: 'ms-$i',
          userId: 'local',
          title: 'Hito $i',
          description: 'Relato',
          eventDate: DateTime(i < 4 ? 2026 : 2025, 4, 26 - (i % 4)),
          createdAt: DateTime(2026, 4, 26),
        ),
      );
    }
    await tester.pumpWidget(_app(const TimelinePage(), auth));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('editar relee el hito y no borra la voz guardada', (tester) async {
    final stale = Milestone(
      id: 'ms-1',
      userId: 'local',
      title: 'Con voz',
      description: 'Relato',
      eventDate: DateTime(2026, 4, 26),
      createdAt: DateTime(2026, 4, 26),
      categoryId: 'otros',
    );
    repo.items.add(
      Milestone(
        id: 'ms-1',
        userId: 'local',
        title: 'Con voz',
        description: 'Relato',
        eventDate: DateTime(2026, 4, 26),
        createdAt: DateTime(2026, 4, 26),
        categoryId: 'otros',
        voiceNotes: const [
          MilestoneVoiceNote(path: '/media/voz.m4a', durationMs: 1000),
        ],
      ),
    );
    await tester.pumpWidget(_app(AddMilestonePage(initial: stale), auth));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Solo el título');
    await tester.pump();
    await tester.ensureVisible(find.text('Actualizar'));
    await tester.tap(find.text('Actualizar'));
    await tester.pumpAndSettle();
    expect(repo.items.single.title, 'Solo el título');
    expect(repo.items.single.voiceNotes, hasLength(1));
  });

  testWidgets('guardar no espera a un contorno que no responde', (tester) async {
    final milestone = Milestone(
      id: 'ms-1',
      userId: 'local',
      title: 'Con lugar',
      description: 'Relato',
      eventDate: DateTime(2026, 4, 26),
      createdAt: DateTime(2026, 4, 26),
      categoryId: 'otros',
      latitude: 43.3,
      longitude: -4.8,
      locationName: 'Cabrales',
    );
    repo.items.add(milestone);
    final hanging = PlaceAutocompleteService(
      httpClient: MockClient((request) async {
        await Completer<void>().future;
        return http.Response('{}', 200);
      }),
    );
    await tester.pumpWidget(
      _app(
        AddMilestonePage(initial: milestone, placeService: hanging),
        auth,
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Guardado ya');
    await tester.pump();
    await tester.ensureVisible(find.text('Actualizar'));
    await tester.tap(find.text('Actualizar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(repo.items.single.title, 'Guardado ya');
    await tester.pump(const Duration(seconds: 21));
  });

  testWidgets('crear un hito no añade al usuario solo', (tester) async {
    final people = sl<IsarPersonDataSource>() as _MockPersonDs;
    final me = PersonCollection()
      ..id = 'me'
      ..name = 'Fernando'
      ..isMe = true;
    when(() => people.getRootUser()).thenAnswer((_) async => me);
    await tester.pumpWidget(_app(const AddMilestonePage(), auth));
    await tester.pumpAndSettle();
    expect(find.text('Fernando'), findsNothing);
  });

  testWidgets('al abrir un hito con punto y sin contorno, la hoja lo guarda',
      (tester) async {
    NominatimRateLimit.resetForTest();
    final milestone = Milestone(
      id: 'ms-contour',
      userId: 'local',
      title: 'Con punto',
      description: 'Relato',
      eventDate: DateTime(2026, 4, 26),
      createdAt: DateTime(2026, 4, 26),
      categoryId: 'otros',
      latitude: 43.3,
      longitude: -4.8,
      locationName: 'Cabrales',
    );
    repo.items.add(milestone);
    final service = PlaceAutocompleteService(
      httpClient: MockClient((request) async {
        return http.Response(
          jsonEncode({
            'name': 'Cabrales',
            'display_name': 'Cabrales, Asturias, España',
            'category': 'boundary',
            'type': 'administrative',
            'osm_type': 'relation',
            'geojson': {
              'type': 'Polygon',
              'coordinates': [
                [
                  [-4.82, 43.30],
                  [-4.80, 43.32],
                  [-4.78, 43.29],
                  [-4.82, 43.30],
                ],
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await tester.pumpWidget(
      _app(
        MilestoneDetailPage(milestone: milestone, placeService: service),
        auth,
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.items.single.contour, isNotNull);
    expect(repo.items.single.contour!.hasRing, isTrue);
  });

  testWidgets('al volver de editar sin contorno, la hoja lo pide',
      (tester) async {
    NominatimRateLimit.resetForTest();
    final milestone = Milestone(
      id: 'ms-edit-contour',
      userId: 'local',
      title: 'Con punto',
      description: 'Relato',
      eventDate: DateTime(2026, 4, 26),
      createdAt: DateTime(2026, 4, 26),
      categoryId: 'otros',
      latitude: 43.3,
      longitude: -4.8,
      locationName: 'Cabrales',
    );
    repo.items.add(milestone);
    final gate = Completer<void>();
    final service = PlaceAutocompleteService(
      httpClient: MockClient((request) async {
        await gate.future;
        return http.Response(
          jsonEncode({
            'name': 'Cabrales',
            'display_name': 'Cabrales, Asturias, España',
            'category': 'boundary',
            'type': 'administrative',
            'osm_type': 'relation',
            'geojson': {
              'type': 'Polygon',
              'coordinates': [
                [
                  [-4.82, 43.30],
                  [-4.80, 43.32],
                  [-4.78, 43.29],
                  [-4.82, 43.30],
                ],
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await tester.pumpWidget(
      _app(
        MilestoneDetailPage(milestone: milestone, placeService: service),
        auth,
      ),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Ya editado');
    await tester.pump();
    gate.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(find.text('Actualizar'));
    await tester.tap(find.text('Actualizar'));
    await tester.pumpAndSettle();
    expect(repo.items.single.contour, isNotNull);
    expect(find.byType(MilestonePlaceMap), findsOneWidget);
  });

  testWidgets('un contorno viejo no pisa el lugar nuevo', (tester) async {
    NominatimRateLimit.resetForTest();
    final milestone = Milestone(
      id: 'ms-race',
      userId: 'local',
      title: 'Con punto',
      description: 'Relato',
      eventDate: DateTime(2026, 4, 26),
      createdAt: DateTime(2026, 4, 26),
      categoryId: 'otros',
      latitude: 43.3,
      longitude: -4.8,
      locationName: 'Cabrales',
    );
    repo.items.add(milestone);
    final gate = Completer<void>();
    final service = PlaceAutocompleteService(
      httpClient: MockClient((request) async {
        await gate.future;
        return http.Response(
          jsonEncode({
            'name': 'Cabrales',
            'display_name': 'Cabrales, Asturias, España',
            'category': 'boundary',
            'type': 'administrative',
            'osm_type': 'relation',
            'geojson': {
              'type': 'Polygon',
              'coordinates': [
                [
                  [-4.82, 43.30],
                  [-4.80, 43.32],
                  [-4.78, 43.29],
                  [-4.82, 43.30],
                ],
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await tester.pumpWidget(
      _app(
        MilestoneDetailPage(milestone: milestone, placeService: service),
        auth,
      ),
    );
    await tester.pump();
    final current = repo.items.single;
    repo.items[0] = Milestone(
      id: current.id,
      userId: current.userId,
      title: current.title,
      description: current.description,
      eventDate: current.eventDate,
      createdAt: current.createdAt,
      categoryId: current.categoryId,
      latitude: 40.4168,
      longitude: -3.7038,
      locationName: 'Madrid',
    );
    gate.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(repo.items.single.locationName, 'Madrid');
    expect(repo.items.single.contour, isNull);
  });
}
