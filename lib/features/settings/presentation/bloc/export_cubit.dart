import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/usecases/usecase.dart';
import '../../../../core/utils/missing_backup_files.dart';
import '../../../milestones/domain/usecases/export_bitacora_usecase.dart';
import '../../../milestones/domain/usecases/export_bitacora_zip_usecase.dart';

part 'export_state.dart';

class ExportCubit extends Cubit<ExportState> {
  final ExportBitacoraUseCase _exportBitacora;
  final ExportBitacoraZipUseCase _exportZip;

  ExportCubit(this._exportBitacora, this._exportZip)
      : super(const ExportIdle());

  Future<void> export() async {
    emit(const ExportLoading());
    try {
      final result = await _exportBitacora(const NoParams());
      result.fold(
        (failure) => emit(ExportError(failure.message)),
        (exportResult) => emit(ExportReady(exportResult)),
      );
    } catch (e) {
      emit(ExportError(e.toString()));
    }
  }

  Future<void> exportZip() async {
    emit(const ExportLoading());
    try {
      final result = await _exportZip(const NoParams());
      result.fold(
        (failure) => emit(ExportError(failure.message)),
        (zip) => emit(ExportZipReady(zip.zipPath, zip.missingFiles)),
      );
    } catch (e) {
      emit(ExportError(e.toString()));
    }
  }

  void reset() => emit(const ExportIdle());
}
