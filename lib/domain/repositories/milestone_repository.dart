import 'dart:io';

import 'package:dartz/dartz.dart';
import '../entities/media_item.dart';
import '../entities/milestone.dart';
import '../entities/milestone_contour.dart';
import '../entities/milestone_voice_note.dart';
import '../../core/failures/failure.dart';

abstract class MilestoneRepository {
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
  });

  Future<Either<Failure, List<Milestone>>> getMilestones();

  /// Pulls all milestones from Supabase and upserts them into Isar.
  /// Intended for "new device" bootstrap on premium accounts.
  Future<Either<Failure, void>> syncFromCloud();

  Future<Either<Failure, Milestone>> getMilestoneById(String id);

  Future<Either<Failure, void>> deleteMilestone(
    String id, {
    String? accessToken,
  });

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
  });

  /// Escribe solo el contorno. No toca título, medios ni voces.
  Future<Either<Failure, Milestone>> updateMilestoneContour({
    required String id,
    required MilestoneContour contour,
  });

  /// Medio que se muestra en el timeline y en el encabezado del detalle.
  Future<Either<Failure, Milestone>> setGalleryCoverIndex({
    required String id,
    required int index,
  });

  /// Importa hitos desde JSON LifeTime (v2 solo hitos; v3 hitos + personas, categorías
  /// personalizadas, lugares favoritos, grupos, enlaces y relaciones).
  /// Misma [id] sustituye el hito local. Los JSON antiguos conservan las rutas
  /// originales; un ZIP reescribe las rutas tras restaurar los archivos.
  Future<Either<Failure, int>> importFromBackupJson(String json);
}
