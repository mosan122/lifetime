import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:lifetime/core/services/bitacora_zip_codec.dart';
import 'package:lifetime/core/services/device_free_space.dart';
import 'package:lifetime/core/services/local_media_store.dart';
import 'package:lifetime/core/services/premium_service.dart';
import 'package:lifetime/core/usecases/usecase.dart';
import 'package:lifetime/data/datasources/isar_milestone_datasource.dart';
import 'package:lifetime/data/datasources/no_cloud_milestone_remote_datasource.dart';
import 'package:lifetime/data/repositories/milestone_repository_impl.dart';
import 'package:lifetime/domain/entities/media_item.dart';
import 'package:lifetime/domain/entities/milestone.dart';
import 'package:lifetime/domain/entities/milestone_voice_note.dart';
import 'package:lifetime/features/milestones/data/datasources/isar_category_datasource.dart';
import 'package:lifetime/features/milestones/data/datasources/isar_person_datasource.dart';
import 'package:lifetime/features/milestones/data/datasources/isar_relationship_datasource.dart';
import 'package:lifetime/features/milestones/data/datasources/isar_saved_location_datasource.dart';
import 'package:lifetime/features/milestones/data/datasources/person_group_local_datasource.dart';
import 'package:lifetime/features/milestones/data/models/local/category_collection.dart';
import 'package:lifetime/features/milestones/data/models/local/group_collection.dart';
import 'package:lifetime/features/milestones/data/models/local/milestone_collection.dart';
import 'package:lifetime/features/milestones/data/models/local/person_collection.dart';
import 'package:lifetime/features/milestones/data/models/local/person_group_link_collection.dart';
import 'package:lifetime/features/milestones/data/models/local/relationship_collection.dart';
import 'package:lifetime/features/milestones/data/models/local/saved_location_collection.dart';
import 'package:lifetime/features/milestones/domain/usecases/export_bitacora_usecase.dart';
import 'package:lifetime/features/milestones/domain/usecases/export_bitacora_zip_usecase.dart';
import 'package:lifetime/features/milestones/domain/usecases/import_bitacora_usecase.dart';
import 'package:lifetime/features/milestones/domain/usecases/import_bitacora_zip_usecase.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.root);
  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;

  @override
  Future<String?> getTemporaryPath() async => p.join(root, 'tmp');
}

class _FakeFreeSpace implements DeviceFreeSpace {
  _FakeFreeSpace(this.bytes);
  int bytes;

  @override
  Future<int> availableBytes(String path) async => bytes;
}

class _TempMediaStore implements LocalMediaStore {
  _TempMediaStore(this.root);
  final String root;

  String _folder(DateTime date, String milestoneId) => p.join(
        root,
        'media',
        date.year.toString().padLeft(4, '0'),
        date.month.toString().padLeft(2, '0'),
        date.day.toString().padLeft(2, '0'),
        milestoneId,
      );

  @override
  Future<void> deleteFolder(DateTime date, String milestoneId) async {
    final dir = Directory(_folder(date, milestoneId));
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  @override
  Future<String?> ensureMilestoneFolder({
    required DateTime date,
    required String milestoneId,
  }) async {
    final path = _folder(date, milestoneId);
    await Directory(path).create(recursive: true);
    return path;
  }

  @override
  Future<String?> moveFileToMilestoneFolder({
    required DateTime date,
    required String milestoneId,
    required String sourcePath,
  }) async =>
      null;

  @override
  Future<String?> generateVideoThumbnail({
    required DateTime date,
    required String milestoneId,
    required String videoPath,
  }) async =>
      null;
}

class _Install {
  _Install({
    required this.root,
    required this.isar,
    required this.repository,
    required this.exportUseCase,
    required this.exportZip,
    required this.importJson,
    required this.importZip,
    required this.mediaStore,
  });

  final Directory root;
  final Isar isar;
  final MilestoneRepositoryImpl repository;
  final ExportBitacoraUseCase exportUseCase;
  final ExportBitacoraZipUseCase exportZip;
  final ImportBitacoraUseCase importJson;
  final ImportBitacoraZipUseCase importZip;
  final _TempMediaStore mediaStore;
}

Future<void> _initIsar() async {
  final configFile = File('.dart_tool/package_config.json');
  if (!configFile.existsSync()) return;
  final decoded =
      jsonDecode(configFile.readAsStringSync()) as Map<String, dynamic>;
  final packages = (decoded['packages'] as List<dynamic>? ?? [])
      .whereType<Map<String, dynamic>>();
  final entry =
      packages.where((p) => p['name'] == 'isar_flutter_libs').firstOrNull;
  final rootUriRaw = entry?['rootUri'] as String?;
  if (rootUriRaw == null) return;
  final pkgUri = configFile.parent.uri.resolve(
    rootUriRaw.endsWith('/') ? rootUriRaw : '$rootUriRaw/',
  );
  final relPath = Platform.isLinux
      ? 'linux/libisar.so'
      : Platform.isMacOS
          ? 'macos/libisar.dylib'
          : Platform.isWindows
              ? 'windows/isar.dll'
              : null;
  if (relPath == null) return;
  final libFile = File.fromUri(pkgUri.resolve(relPath));
  if (libFile.existsSync()) {
    await Isar.initializeIsarCore(libraries: {Abi.current(): libFile.path});
  }
}

Future<Isar> _openIsar(Directory dir, String name) {
  return Isar.open(
    [
      MilestoneCollectionSchema,
      PersonCollectionSchema,
      GroupCollectionSchema,
      PersonGroupLinkCollectionSchema,
      RelationshipCollectionSchema,
      CategoryCollectionSchema,
      SavedLocationCollectionSchema,
    ],
    directory: dir.path,
    name: name,
  );
}

Future<_Install> _openInstall(String label, _FakeFreeSpace space) async {
  final root = await Directory.systemTemp.createTemp('lifetime_$label');
  await Directory(p.join(root.path, 'tmp')).create(recursive: true);
  PathProviderPlatform.instance = _FakePathProvider(root.path);
  final dbDir = Directory(p.join(root.path, 'db'));
  await dbDir.create();
  final isar = await _openIsar(dbDir, 'db_$label');
  final media = _TempMediaStore(root.path);
  final milestones = IsarMilestoneDataSourceImpl(isar);
  final people = IsarPersonDataSourceImpl(isar);
  final categories = IsarCategoryDataSourceImpl(isar);
  final locations = IsarSavedLocationDataSourceImpl(isar);
  final relationships = IsarRelationshipDataSourceImpl(isar);
  final groups = PersonGroupLocalDataSourceImpl(isar);
  final     repository = MilestoneRepositoryImpl(
    milestones,
    NoCloudMilestoneRemoteDataSource(),
    PremiumService(),
    () => 'local-user',
    media,
    people,
    categories,
    locations,
    relationships,
    groups,
  );
  final exportUseCase = ExportBitacoraUseCase(
    repository,
    people,
    categories,
    locations,
    relationships,
    groups,
  );
  return _Install(
    root: root,
    isar: isar,
    repository: repository,
    exportUseCase: exportUseCase,
    exportZip: ExportBitacoraZipUseCase(
      exportUseCase,
      repository,
      people,
      space,
      temporaryDirectory: () async => Directory(p.join(root.path, 'tmp')),
    ),
    importJson: ImportBitacoraUseCase(repository, isar: isar),
    importZip: ImportBitacoraZipUseCase(
      repository,
      media,
      space,
      isar: isar,
      temporaryDirectory: () async => Directory(p.join(root.path, 'tmp')),
      documentsDirectory: () async => root,
    ),
    mediaStore: media,
  );
}

Future<String> _sha256(String path) async {
  final bytes = await File(path).readAsBytes();
  return sha256.convert(bytes).toString();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeFreeSpace space;

  setUpAll(_initIsar);

  setUp(() {
    space = _FakeFreeSpace(1024 * 1024 * 1024);
  });

  test('ida y vuelta ZIP en instalación limpia conserva hashes de medios',
      () async {
    final source = await _openInstall('src', space);
    addTearDown(() async {
      await source.isar.close();
      await source.root.delete(recursive: true);
    });

    const milestoneId = 'ms-round';
    const personId = 'p-ana';
    final date = DateTime(2026, 4, 26);
    final folder = (await source.mediaStore.ensureMilestoneFolder(
      date: date,
      milestoneId: milestoneId,
    ))!;
    final photo = p.join(folder, 'foto.jpg');
    final video = p.join(folder, 'clip.mp4');
    final thumb = p.join(folder, 'clip.jpg');
    final voice = p.join(folder, 'voice_note.m4a');
    final voice2 = p.join(folder, 'voice_note_1.m4a');
    final facesDir = Directory(p.join(source.root.path, 'faces'));
    await facesDir.create();
    final face = p.join(facesDir.path, '$personId.jpg');

    await File(photo).writeAsBytes(List<int>.generate(64, (i) => i));
    await File(video).writeAsBytes(List<int>.generate(128, (i) => 255 - i));
    await File(thumb).writeAsBytes(List<int>.generate(32, (i) => i * 3));
    await File(voice).writeAsBytes(utf8.encode('voice-bytes-lifetime'));
    await File(voice2).writeAsBytes(utf8.encode('voice-bytes-lifetime-2'));
    await File(face).writeAsBytes(utf8.encode('face-bytes-lifetime'));

    final sourceHashes = {
      'photo': await _sha256(photo),
      'video': await _sha256(video),
      'thumb': await _sha256(thumb),
      'voice': await _sha256(voice),
      'voice2': await _sha256(voice2),
      'face': await _sha256(face),
    };

    await source.isar.writeTxn(() async {
      await source.isar.personCollections.put(
        PersonCollection()
          ..id = personId
          ..name = 'Ana'
          ..faceImagePath = face,
      );
      await source.isar.milestoneCollections.put(
        MilestoneCollection.fromMilestone(
          Milestone(
            id: milestoneId,
            userId: 'local-user',
            title: 'Viaje',
            eventDate: date,
            createdAt: date,
            voiceNotePath: voice,
            voiceNoteDurationMs: 1200,
            voiceNotes: [
              MilestoneVoiceNote(path: voice, durationMs: 1200),
              MilestoneVoiceNote(path: voice2, durationMs: 800),
            ],
            mediaItems: [
              MediaItem(
                localPath: photo,
                thumbnailPath: photo,
                mediaType: MediaType.image,
              ),
              MediaItem(
                localPath: video,
                thumbnailPath: thumb,
                mediaType: MediaType.video,
              ),
            ],
          ),
          SyncStatus.pending,
        ),
      );
    });

    final exported = await source.exportZip(const NoParams());
    expect(exported.isRight(), isTrue, reason: exported.fold((f) => f.message, (_) => ''));
    final zipPath = exported.getOrElse(() => throw StateError('zip')).zipPath;
    expect(exported.getOrElse(() => throw StateError('zip')).missingFiles, isEmpty);

    const codec = BitacoraZipCodec();
    final inspection = await codec.inspect(zipPath);
    expect(inspection.hasBitacoraJson, isTrue);
    expect(
      inspection.entries.map((e) => e.name),
      containsAll([
        'bitacora.json',
        'media/$milestoneId/foto.jpg',
        'media/$milestoneId/clip.mp4',
        'media/$milestoneId/clip.jpg',
        'media/$milestoneId/voice_note.m4a',
        'media/$milestoneId/voice_note_1.m4a',
        'faces/$personId.jpg',
      ]),
    );
    final zipJson = await codec.readBitacoraJson(zipPath);
    expect(zipJson, isNot(contains('voice_note_base64')));
    expect(zipJson, isNot(contains('face_portrait_base64')));
    expect(zipJson, contains('media/$milestoneId/foto.jpg'));

    final dest = await _openInstall('dst', space);
    addTearDown(() async {
      await dest.isar.close();
      await dest.root.delete(recursive: true);
    });
    expect(await dest.isar.milestoneCollections.count(), 0);

    final imported = await dest.importZip(ImportBitacoraZipParams(zipPath));
    expect(
      imported.isRight(),
      isTrue,
      reason: imported.fold((f) => f.message, (_) => ''),
    );
    expect(imported.getOrElse(() => throw StateError('import')).missingFiles, isEmpty);

    final restored = await dest.repository.getMilestones();
    final milestone = restored.getOrElse(() => []).single;
    expect(milestone.mediaItems, hasLength(2));
    expect(await File(milestone.mediaItems[0].localPath).exists(), isTrue);
    expect(await File(milestone.mediaItems[1].localPath).exists(), isTrue);
    expect(await File(milestone.mediaItems[1].thumbnailPath).exists(), isTrue);
    expect(await File(milestone.voiceNotePath!).exists(), isTrue);
    expect(milestone.voiceNotes, hasLength(2));
    expect(await File(milestone.voiceNotes[1].path).exists(), isTrue);

    final person = await dest.isar.personCollections
        .filter()
        .idEqualTo(personId)
        .findFirst();
    expect(person, isNotNull);
    expect(await File(person!.faceImagePath!).exists(), isTrue);

    expect(await _sha256(milestone.mediaItems[0].localPath), sourceHashes['photo']);
    expect(await _sha256(milestone.mediaItems[1].localPath), sourceHashes['video']);
    expect(
      await _sha256(milestone.mediaItems[1].thumbnailPath),
      sourceHashes['thumb'],
    );
    expect(await _sha256(milestone.voiceNotePath!), sourceHashes['voice']);
    expect(await _sha256(milestone.voiceNotes[1].path), sourceHashes['voice2']);
    expect(await _sha256(person.faceImagePath!), sourceHashes['face']);
  });

  test('exportar e importar informan archivos que faltan', () async {
    final source = await _openInstall('miss_src', space);
    addTearDown(() async {
      await source.isar.close();
      await source.root.delete(recursive: true);
    });

    final date = DateTime(2026, 5, 1);
    final missingPhoto = p.join(source.root.path, 'no-existe-foto.jpg');
    await source.isar.writeTxn(() async {
      await source.isar.milestoneCollections.put(
        MilestoneCollection.fromMilestone(
          Milestone(
            id: 'ms-miss',
            userId: 'local-user',
            title: 'Sin foto',
            eventDate: date,
            createdAt: date,
            mediaItems: [
              MediaItem(
                localPath: missingPhoto,
                thumbnailPath: missingPhoto,
                mediaType: MediaType.image,
              ),
            ],
          ),
          SyncStatus.pending,
        ),
      );
    });

    final exported = await source.exportZip(const NoParams());
    expect(exported.isRight(), isTrue);
    final zip = exported.getOrElse(() => throw StateError('zip'));
    expect(zip.missingFiles, isNotEmpty);
    expect(zip.missingFiles.single.path, missingPhoto);

    final dest = await _openInstall('miss_dst', space);
    addTearDown(() async {
      await dest.isar.close();
      await dest.root.delete(recursive: true);
    });
    final imported = await dest.importZip(ImportBitacoraZipParams(zip.zipPath));
    expect(imported.isRight(), isTrue);
    final result = imported.getOrElse(() => throw StateError('import'));
    expect(result.missingFiles, isNotEmpty);
    expect(
      result.missingFiles.any((f) => f.path.contains('no-existe-foto.jpg')),
      isTrue,
    );
  });

  test('rechaza zip slip y no importa nada', () async {
    final dest = await _openInstall('slip', space);
    addTearDown(() async {
      await dest.isar.close();
      await dest.root.delete(recursive: true);
    });

    final zipPath = p.join(dest.root.path, 'slip.zip');
    final encoder = ZipFileEncoder()..create(zipPath);
    final jsonFile = File(p.join(dest.root.path, 'bitacora.json'));
    await jsonFile.writeAsString(
      jsonEncode({
        'app': 'LifeTime',
        'version': '3.0',
        'schema': 'bitacora',
        'milestones': [
          {'id': 'ms-slip', 'title': 'Slip', 'event_date': '2026-01-01'},
        ],
      }),
    );
    await encoder.addFile(jsonFile, 'bitacora.json');
    final evil = File(p.join(dest.root.path, 'evil.txt'));
    await evil.writeAsString('nope');
    await encoder.addFile(evil, '../escape.txt');
    await encoder.close();

    final imported = await dest.importZip(ImportBitacoraZipParams(zipPath));
    expect(imported.isLeft(), isTrue);
    expect(
      imported.fold((f) => f.message, (_) => ''),
      contains('Ruta no segura'),
    );
    expect(await dest.isar.milestoneCollections.count(), 0);
    expect(File(p.join(dest.root.path, '..', 'escape.txt')).existsSync(), isFalse);
  });

  test('JSON antiguo sigue importándose y lista medios ausentes', () async {
    final dest = await _openInstall('legacy', space);
    addTearDown(() async {
      await dest.isar.close();
      await dest.root.delete(recursive: true);
    });

    const legacy = '''
{
  "app": "LifeTime",
  "version": "2.0",
  "schema": "bitacora_milestones",
  "milestones": [
    {
      "id": "ms-legacy",
      "title": "Antiguo",
      "event_date": "2024-02-03",
      "created_at": "2024-02-03T10:00:00.000Z",
      "media_items": [
        {
          "local_path": "/old/phone/foto.jpg",
          "thumbnail_path": "/old/phone/foto.jpg",
          "media_type": "image"
        }
      ]
    }
  ]
}
''';
    final imported = await dest.importJson(const ImportBitacoraParams(legacy));
    expect(imported.isRight(), isTrue);
    final result = imported.getOrElse(() => throw StateError('import'));
    expect(result.imported, 1);
    expect(result.missingFiles, isNotEmpty);
    expect(result.missingFiles.single.path, '/old/phone/foto.jpg');
    expect(await dest.isar.milestoneCollections.count(), 1);
  });

  test('sin espacio libre no exporta el ZIP', () async {
    space.bytes = 0;
    final source = await _openInstall('nospace', space);
    addTearDown(() async {
      await source.isar.close();
      await source.root.delete(recursive: true);
    });
    final exported = await source.exportZip(const NoParams());
    expect(exported.isLeft(), isTrue);
    expect(
      exported.fold((f) => f.message, (_) => ''),
      contains('espacio libre'),
    );
  });
}
