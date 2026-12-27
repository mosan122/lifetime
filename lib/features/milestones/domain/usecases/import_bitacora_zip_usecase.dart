import 'dart:io';

import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import 'package:isar/isar.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../../core/failures/failure.dart';
import '../../../../core/services/bitacora_db_snapshot.dart';
import '../../../../core/services/bitacora_zip_codec.dart';
import '../../../../core/services/bitacora_zip_paths.dart';
import '../../../../core/services/device_free_space.dart';
import '../../../../core/services/local_media_store.dart';
import '../../../../core/usecases/usecase.dart';
import '../../../../core/utils/bitacora_backup_json.dart';
import '../../../../core/utils/missing_backup_files.dart';
import '../../../../domain/repositories/milestone_repository.dart';
import 'import_bitacora_usecase.dart';

class ImportBitacoraZipParams extends Equatable {
  const ImportBitacoraZipParams(this.zipPath);

  final String zipPath;

  @override
  List<Object?> get props => [zipPath];
}

class ImportBitacoraZipUseCase
    implements UseCase<BitacoraImportResult, ImportBitacoraZipParams> {
  ImportBitacoraZipUseCase(
    this._repository,
    this._mediaStore,
    this._freeSpace, {
    Isar? isar,
    BitacoraZipCodec codec = const BitacoraZipCodec(),
    BitacoraZipPaths paths = const BitacoraZipPaths(),
    Future<Directory> Function()? temporaryDirectory,
    Future<Directory> Function()? documentsDirectory,
  })  : _isar = isar,
        _codec = codec,
        _paths = paths,
        _temporaryDirectory = temporaryDirectory ?? getTemporaryDirectory,
        _documentsDirectory =
            documentsDirectory ?? getApplicationDocumentsDirectory;

  final MilestoneRepository _repository;
  final LocalMediaStore _mediaStore;
  final DeviceFreeSpace _freeSpace;
  final Isar? _isar;
  final BitacoraZipCodec _codec;
  final BitacoraZipPaths _paths;
  final Future<Directory> Function() _temporaryDirectory;
  final Future<Directory> Function() _documentsDirectory;

  /// Inspecciona el ZIP sin importar. Sirve para el diálogo de confirmación.
  Future<Either<Failure, ZipImportPreview>> preview(String zipPath) async {
    try {
      final inspection = await _codec.inspect(zipPath);
      if (!inspection.hasBitacoraJson) {
        return const Left(
          DatabaseFailure('El ZIP no contiene bitacora.json.'),
        );
      }
      final json = await _codec.readBitacoraJson(zipPath);
      final n = BitacoraBackupJson.countMilestones(json);
      final missing = _missingFromInspection(inspection, json);
      return Right(
        ZipImportPreview(
          json: json,
          milestoneCount: n,
          missingFiles: missing,
          uncompressedBytes: inspection.uncompressedBytes,
        ),
      );
    } on ZipSlipException catch (e) {
      return Left(DatabaseFailure(e.toString()));
    } on FormatException catch (e) {
      return Left(DatabaseFailure(e.message));
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, BitacoraImportResult>> call(
    ImportBitacoraZipParams params,
  ) async {
    Directory? staging;
    FileJournal? journal;
    BitacoraDbSnapshot? snapshot;
    try {
      final zipFile = File(params.zipPath);
      if (!await zipFile.exists()) {
        return const Left(DatabaseFailure('No se encontró el archivo ZIP.'));
      }

      final inspection = await _codec.inspect(params.zipPath);
      if (!inspection.hasBitacoraJson) {
        return const Left(
          DatabaseFailure('El ZIP no contiene bitacora.json.'),
        );
      }

      final temp = await _temporaryDirectory();
      final docs = await _documentsDirectory();
      final needed = zipSpaceNeeded(inspection.uncompressedBytes);
      await ensureFreeSpace(
        freeSpace: _freeSpace,
        path: temp.path,
        neededBytes: needed,
        actionLabel: 'extraer el ZIP',
      );
      await ensureFreeSpace(
        freeSpace: _freeSpace,
        path: docs.path,
        neededBytes: needed,
        actionLabel: 'restaurar los medios',
      );

      final jsonPreview = await _codec.readBitacoraJson(params.zipPath);
      final parsed = BitacoraBackupJson.parseImportPreview(jsonPreview);
      if (parsed.milestoneMaps.isNotEmpty) {
        final first = parsed.milestoneMaps.first;
        final id = (first['id'] as String?)?.trim() ?? 'import';
        final date = DateTime.tryParse(
              (first['event_date'] as String?) ?? '',
            ) ??
            DateTime.now();
        final folder = await _mediaStore.ensureMilestoneFolder(
          date: date,
          milestoneId: id,
        );
        if (folder != null) {
          await ensureFreeSpace(
            freeSpace: _freeSpace,
            path: folder,
            neededBytes: needed,
            actionLabel: 'restaurar fotos y vídeos',
          );
        }
      }

      staging = await temp.createTemp('lifetime_zip_import_');
      await _codec.extractTo(params.zipPath, staging.path);
      final json = await _codec.readJsonFromExtracted(staging.path);
      BitacoraBackupJson.parseImportPreview(json);

      snapshot = await BitacoraDbSnapshot.capture(_isar);
      journal = FileJournal(p.join(staging.path, '_rollback'));
      final restored = await _paths.restoreExtractedZip(
        extractedDir: staging.path,
        json: json,
        mediaStore: _mediaStore,
        facesDir: p.join(docs.path, 'faces'),
        journal: journal,
      );

      final imported = await _repository.importFromBackupJson(restored.json);
      return await imported.fold(
        (f) async {
          await _rollback(snapshot, journal);
          return Left(f);
        },
        (n) async {
          await journal?.discardBackups();
          return Right(
            BitacoraImportResult(
              imported: n,
              missingFiles: restored.missing,
            ),
          );
        },
      );
    } on ZipSlipException catch (e) {
      await _rollback(snapshot, journal);
      return Left(DatabaseFailure(e.toString()));
    } on ZipSlipRestoreException catch (e) {
      await _rollback(snapshot, journal);
      return Left(DatabaseFailure(e.toString()));
    } on InsufficientSpaceException catch (e) {
      await _rollback(snapshot, journal);
      return Left(DatabaseFailure(e.message));
    } on FreeSpaceUnavailableException catch (e) {
      await _rollback(snapshot, journal);
      return Left(DatabaseFailure(e.message));
    } on FormatException catch (e) {
      await _rollback(snapshot, journal);
      return Left(DatabaseFailure(e.message));
    } catch (e) {
      await _rollback(snapshot, journal);
      return Left(DatabaseFailure(e.toString()));
    } finally {
      final dir = staging;
      if (dir != null && await dir.exists()) {
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      }
    }
  }

  List<MissingBackupFile> _missingFromInspection(
    BitacoraZipInspection inspection,
    String json,
  ) {
    final present = {
      for (final e in inspection.entries)
        if (!e.isDirectory) e.name.replaceAll('\\', '/'),
    };
    final preview = BitacoraBackupJson.parseImportPreview(json);
    final missing = <MissingBackupFile>[];
    for (final map in preview.milestoneMaps) {
      final id = (map['id'] as String?)?.trim() ?? '';
      final mediaItems = map['media_items'];
      if (mediaItems is List) {
        for (final itemRaw in mediaItems) {
          if (itemRaw is! Map) continue;
          final item = Map<String, dynamic>.from(itemRaw);
          final local = (item['local_path'] as String?)?.trim() ?? '';
          final thumb = (item['thumbnail_path'] as String?)?.trim() ?? '';
          if (local.isNotEmpty &&
              BitacoraZipPaths.isArchiveRelative(local) &&
              !present.contains(local.replaceAll('\\', '/'))) {
            missing.add(MissingBackupFile(label: 'foto/vídeo $id', path: local));
          }
          if (thumb.isNotEmpty &&
              thumb != local &&
              BitacoraZipPaths.isArchiveRelative(thumb) &&
              !present.contains(thumb.replaceAll('\\', '/'))) {
            missing.add(MissingBackupFile(label: 'miniatura $id', path: thumb));
          }
        }
      }
      final voices = <String>[];
      final rawNotes = map['voice_notes'];
      if (rawNotes is List) {
        for (final noteRaw in rawNotes) {
          if (noteRaw is! Map) continue;
          final path = (noteRaw['path'] as String?)?.trim() ?? '';
          if (path.isNotEmpty) voices.add(path);
        }
      }
      if (voices.isEmpty) {
        final voice = (map['voice_note_path'] as String?)?.trim() ?? '';
        if (voice.isNotEmpty) voices.add(voice);
      }
      for (final voice in voices) {
        if (BitacoraZipPaths.isArchiveRelative(voice) &&
            !present.contains(voice.replaceAll('\\', '/'))) {
          missing.add(MissingBackupFile(label: 'voz $id', path: voice));
        }
      }
    }
    for (final map in preview.peopleMaps) {
      final id = (map['id'] as String?)?.trim() ?? '';
      final face = (map['face_image_path'] as String?)?.trim() ?? '';
      if (face.isNotEmpty &&
          BitacoraZipPaths.isArchiveRelative(face) &&
          !present.contains(face.replaceAll('\\', '/'))) {
        missing.add(MissingBackupFile(label: 'cara $id', path: face));
      }
    }
    return missing;
  }

  Future<void> _rollback(
    BitacoraDbSnapshot? snapshot,
    FileJournal? journal,
  ) async {
    await journal?.rollback();
    final isar = _isar;
    if (snapshot != null && isar != null) {
      await snapshot.restore(isar);
    }
  }
}

class ZipImportPreview extends Equatable {
  const ZipImportPreview({
    required this.json,
    required this.milestoneCount,
    required this.missingFiles,
    required this.uncompressedBytes,
  });

  final String json;
  final int milestoneCount;
  final List<MissingBackupFile> missingFiles;
  final int uncompressedBytes;

  @override
  List<Object?> get props =>
      [json, milestoneCount, missingFiles, uncompressedBytes];
}
