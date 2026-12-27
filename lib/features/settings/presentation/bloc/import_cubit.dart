import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/utils/missing_backup_files.dart';
import '../../../milestones/domain/usecases/import_bitacora_usecase.dart';
import '../../../milestones/domain/usecases/import_bitacora_zip_usecase.dart';

part 'import_state.dart';

class ImportCubit extends Cubit<ImportState> {
  ImportCubit(this._importUseCase, this._importZipUseCase)
      : super(const ImportIdle());

  final ImportBitacoraUseCase _importUseCase;
  final ImportBitacoraZipUseCase _importZipUseCase;

  Future<void> importJson(String json) async {
    emit(const ImportLoading());
    try {
      final r = await _importUseCase(ImportBitacoraParams(json));
      r.fold(
        (f) => emit(ImportError(f.message)),
        (res) => emit(ImportSuccess(res.imported, res.missingFiles)),
      );
    } catch (e) {
      emit(ImportError(e.toString()));
    }
  }

  Future<void> importZip(String zipPath) async {
    emit(const ImportLoading());
    try {
      final r = await _importZipUseCase(ImportBitacoraZipParams(zipPath));
      r.fold(
        (f) => emit(ImportError(f.message)),
        (res) => emit(ImportSuccess(res.imported, res.missingFiles)),
      );
    } catch (e) {
      emit(ImportError(e.toString()));
    }
  }

  Future<ZipImportPreview?> previewZip(String zipPath) async {
    final r = await _importZipUseCase.preview(zipPath);
    return r.fold((f) {
      emit(ImportError(f.message));
      return null;
    }, (preview) => preview);
  }

  void reset() => emit(const ImportIdle());
}
