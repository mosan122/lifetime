import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import 'package:isar/isar.dart';

import '../../../../core/failures/failure.dart';
import '../../../../core/services/bitacora_db_snapshot.dart';
import '../../../../core/services/bitacora_zip_paths.dart';
import '../../../../core/usecases/usecase.dart';
import '../../../../core/utils/missing_backup_files.dart';
import '../../../../domain/repositories/milestone_repository.dart';

class ImportBitacoraParams extends Equatable {
  const ImportBitacoraParams(this.json);

  final String json;

  @override
  List<Object?> get props => [json];
}

class BitacoraImportResult extends Equatable {
  const BitacoraImportResult({
    required this.imported,
    this.missingFiles = const [],
  });

  final int imported;
  final List<MissingBackupFile> missingFiles;

  @override
  List<Object?> get props => [imported, missingFiles];
}

class ImportBitacoraUseCase
    implements UseCase<BitacoraImportResult, ImportBitacoraParams> {
  ImportBitacoraUseCase(
    this._repository, {
    Isar? isar,
    BitacoraZipPaths paths = const BitacoraZipPaths(),
  })  : _isar = isar,
        _paths = paths;

  final MilestoneRepository _repository;
  final Isar? _isar;
  final BitacoraZipPaths _paths;

  @override
  Future<Either<Failure, BitacoraImportResult>> call(
    ImportBitacoraParams params,
  ) async {
    final snapshot = await BitacoraDbSnapshot.capture(_isar);
    try {
      final r = await _repository.importFromBackupJson(params.json);
      return await r.fold(
        (f) async {
          await _rollback(snapshot);
          return Left(f);
        },
        (n) async {
          final missing = await _paths.collectMissingFromJson(params.json);
          return Right(
            BitacoraImportResult(imported: n, missingFiles: missing),
          );
        },
      );
    } catch (e) {
      await _rollback(snapshot);
      return Left(DatabaseFailure(e.toString()));
    }
  }

  Future<void> _rollback(BitacoraDbSnapshot? snapshot) async {
    final isar = _isar;
    if (snapshot == null || isar == null) return;
    await snapshot.restore(isar);
  }
}
