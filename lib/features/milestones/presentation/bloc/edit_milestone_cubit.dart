import 'dart:io';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../domain/entities/media_item.dart';
import '../../../../domain/entities/milestone.dart';
import '../../../../domain/entities/milestone_contour.dart';
import '../../../../domain/entities/milestone_voice_note.dart';
import '../../domain/usecases/update_milestone_usecase.dart';

part 'edit_milestone_state.dart';

class EditMilestoneCubit extends Cubit<EditMilestoneState> {
  final UpdateMilestoneUseCase _updateMilestone;

  EditMilestoneCubit(this._updateMilestone) : super(const EditMilestoneIdle());

  Future<void> submit({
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
    emit(const EditMilestoneSubmitting());
    final result = await _updateMilestone(
      UpdateMilestoneParams(
        id: id,
        title: title,
        description: description,
        categoryId: categoryId,
        eventDate: eventDate,
        savedLocationId: savedLocationId,
        locationName: locationName,
        locationCity: locationCity,
        locationCountry: locationCountry,
        latitude: latitude,
        longitude: longitude,
        participantIds: participantIds,
        protagonistIds: protagonistIds,
        mediaToKeep: mediaToKeep,
        newMediaFiles: newMediaFiles,
        newMediaTypes: newMediaTypes,
        galleryCoverIndex: galleryCoverIndex,
        voiceNotePath: voiceNotePath,
        voiceNoteDurationMs: voiceNoteDurationMs,
        clearVoiceNote: clearVoiceNote,
        voiceNotes: voiceNotes,
        contour: contour,
        clearContour: clearContour,
        clearLocation: clearLocation,
        clearCoordinates: clearCoordinates,
        datePrecision: datePrecision,
      ),
    );
    result.fold(
      (failure) => emit(EditMilestoneError(failure.message)),
      (milestone) => emit(EditMilestoneSuccess(milestone)),
    );
  }
}
