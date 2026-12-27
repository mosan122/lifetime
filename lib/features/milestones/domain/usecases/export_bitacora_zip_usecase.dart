import 'dart:io';

import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../../core/failures/failure.dart';
import '../../../../core/services/bitacora_zip_codec.dart';
import '../../../../core/services/bitacora_zip_paths.dart';
import '../../../../core/services/device_free_space.dart';
import '../../../../core/usecases/usecase.dart';
import '../../../../core/utils/missing_backup_files.dart';
import '../../../../domain/repositories/milestone_repository.dart';
import '../../../milestones/data/datasources/isar_person_datasource.dart';
import 'export_bitacora_usecase.dart';

class ZipExportResult extends Equatable {
  const ZipExportResult({
    required this.zipPath,
    required this.missingFiles,
  });

  final String zipPath;
  final List<MissingBackupFile> missingFiles;

  @override
  List<Object?> get props => [zipPath, missingFiles];
}

class ExportBitacoraZipUseCase implements UseCase<ZipExportResult, NoParams> {
  ExportBitacoraZipUseCase(
    this._exportBitacora,
    this._repository,
    this._personDs,
    this._freeSpace, {
    BitacoraZipCodec codec = const BitacoraZipCodec(),
    BitacoraZipPaths paths = const BitacoraZipPaths(),
    Future<Directory> Function()? temporaryDirectory,
  })  : _codec = codec,
        _paths = paths,
        _temporaryDirectory =
            temporaryDirectory ?? getTemporaryDirectory;

  final ExportBitacoraUseCase _exportBitacora;
  final MilestoneRepository _repository;
  final IsarPersonDataSource _personDs;
  final DeviceFreeSpace _freeSpace;
  final BitacoraZipCodec _codec;
  final BitacoraZipPaths _paths;
  final Future<Directory> Function() _temporaryDirectory;

  @override
  Future<Either<Failure, ZipExportResult>> call(NoParams params) async {
    Directory? workDir;
    try {
      final exported = await _exportBitacora.export(embedBinaries: false);
      return await exported.fold<Future<Either<Failure, ZipExportResult>>>(
        (f) async => Left(f),
        (result) async {
          final milestonesResult = await _repository.getMilestones();
          return await milestonesResult.fold(
            (f) async => Left(f),
            (milestones) async {
              final peopleRows = await _personDs.fetchAll();
              final peopleMaps = [
                for (final c in peopleRows)
                  <String, dynamic>{
                    'id': c.id,
                    'face_image_path': c.faceImagePath,
                  },
              ];
              final plan = await _paths.buildPackPlan(
                encodedJson: result.json,
                milestones: milestones,
                peopleMaps: peopleMaps,
              );

              final tempRoot = await _temporaryDirectory();
              await ensureFreeSpace(
                freeSpace: _freeSpace,
                path: tempRoot.path,
                neededBytes: zipSpaceNeeded(plan.payloadBytes),
                actionLabel: 'exportar el ZIP',
              );

              workDir = await tempRoot.createTemp('lifetime_zip_export_');
              final jsonPath = p.join(workDir!.path, 'bitacora.json');
              await File(jsonPath).writeAsString(plan.json, flush: true);

              final now = DateTime.now();
              final dateTag =
                  '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
              final zipPath = p.join(
                tempRoot.path,
                'lifetime-bitacora-$dateTag.zip',
              );

              await _codec.writeZip(
                zipPath: zipPath,
                jsonPath: jsonPath,
                files: [
                  for (final f in plan.files)
                    ZipSourceFile(sourcePath: f.sourcePath, zipPath: f.zipPath),
                ],
              );

              return Right(
                ZipExportResult(
                  zipPath: zipPath,
                  missingFiles: plan.missing,
                ),
              );
            },
          );
        },
      );
    } on InsufficientSpaceException catch (e) {
      return Left(DatabaseFailure(e.message));
    } on FreeSpaceUnavailableException catch (e) {
      return Left(DatabaseFailure(e.message));
    } on ZipSlipException catch (e) {
      return Left(DatabaseFailure(e.toString()));
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    } finally {
      final dir = workDir;
      if (dir != null && await dir.exists()) {
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      }
    }
  }
}
