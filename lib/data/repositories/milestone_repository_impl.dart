// lib/data/repositories/milestone_repository_impl.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartz/dartz.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../core/failures/failure.dart';
import '../../core/utils/bitacora_backup_json.dart';
import '../../core/utils/milestone_title_utils.dart';
import '../../core/services/local_media_store.dart';
import '../../core/services/text_metadata_extractor.dart';
import '../../core/services/premium_service.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/milestone.dart';
import '../../domain/entities/milestone_contour.dart';
import '../../domain/entities/milestone_voice_note.dart';
import '../../domain/repositories/milestone_repository.dart';
import '../datasources/isar_milestone_datasource.dart';
import '../datasources/milestone_remote_datasource.dart';
import '../../features/milestones/data/models/local/milestone_collection.dart';
import '../../features/milestones/data/models/local/media_item_embed.dart';
import '../../features/milestones/data/models/local/voice_note_embed.dart';
import '../../features/milestones/data/datasources/isar_category_datasource.dart';
import '../../features/milestones/data/datasources/isar_person_datasource.dart';
import '../../features/milestones/data/datasources/isar_relationship_datasource.dart';
import '../../features/milestones/data/datasources/isar_saved_location_datasource.dart';
import '../../features/milestones/data/datasources/person_group_local_datasource.dart';
import '../../features/milestones/data/models/local/category_collection.dart';
import '../../features/milestones/data/models/local/group_collection.dart';
import '../../features/milestones/data/models/local/person_collection.dart';
import '../../features/milestones/data/models/local/relationship_collection.dart';
import '../../features/milestones/data/models/local/saved_location_collection.dart';
import '../../features/sync/schedule_cloud_sync.dart';

class MilestoneRepositoryImpl implements MilestoneRepository {
  final IsarMilestoneDataSource _local;
  final MilestoneRemoteDataSource _remote;
  final PremiumService _premium;
  final String Function() _getUserId;
  final LocalMediaStore _localMedia;
  final IsarPersonDataSource _personDs;
  final IsarCategoryDataSource _categoryDs;
  final IsarSavedLocationDataSource _savedLocationDs;
  final IsarRelationshipDataSource _relationshipDs;
  final PersonGroupLocalDataSource _personGroupDs;

  MilestoneRepositoryImpl(
    this._local,
    this._remote,
    this._premium,
    this._getUserId,
    this._localMedia,
    this._personDs,
    this._categoryDs,
    this._savedLocationDs,
    this._relationshipDs,
    this._personGroupDs,
  );

  static const _uuid = Uuid();

  // ── getMilestones ──────────────────────────────────────────────────────────

  @override
  Future<Either<Failure, List<Milestone>>> getMilestones() async {
    try {
      final local = await _local.fetchAll();
      if (local.isNotEmpty) {
        return Right(local.map((c) => c.toDomain()).toList());
      }

      // Hitos borrados localmente (soft-delete): no reimportar desde Supabase
      // o el último hito "resucita" al refrescar el timeline.
      if ((await _local.fetchDeleted()).isNotEmpty) {
        return const Right([]);
      }

      if (!_premium.isPremium) {
        return const Right([]);
      }
      // Premium + vacío real → seed from Supabase
      final remoteModels = await _remote.fetchMilestones();
      for (final model in remoteModels) {
        final existing = await _local.fetchCollectionById(model.id);
        if (existing?.isDeleted == true) continue;
        final collection =
            MilestoneCollection.fromMilestone(model, SyncStatus.synced);
        if (existing != null) collection.preserveLocalOnlyFrom(existing);
        await _local.upsert(collection);
      }
      final seeded = await _local.fetchAll();
      return Right(seeded.map((c) => c.toDomain()).toList());
    } on AuthException {
      return const Left(AuthFailure());
    } on PostgrestException catch (e) {
      final cached = await _local.fetchAll();
      if (cached.isNotEmpty) {
        return Right(cached.map((c) => c.toDomain()).toList());
      }
      if (_isRemoteSchemaMismatch(e)) {
        return const Right([]);
      }
      return Left(
        DatabaseFailure(_friendlyPostgrestMessage(e), code: e.code),
      );
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }

  static bool _isRemoteSchemaMismatch(PostgrestException e) {
    final code = e.code ?? '';
    final msg = e.message.toLowerCase();
    if (code == 'PGRST204') return true;
    if (msg.contains('schema cache')) return true;
    if (msg.contains('relationship') && msg.contains('media_assets')) {
      return true;
    }
    return false;
  }

  static String _friendlyPostgrestMessage(PostgrestException e) {
    final msg = e.message;
    if (msg.contains('milestone_date')) {
      return 'Falta la columna milestone_date en Supabase. Ejecuta: supabase db push';
    }
    if (msg.contains('category')) {
      return 'Falta la columna category en Supabase. Ejecuta: supabase db push';
    }
    if (msg.contains('media_assets')) {
      return 'Esquema de hitos desactualizado. Actualiza la app y ejecuta supabase db push';
    }
    return msg;
  }

  @override
  Future<Either<Failure, void>> syncFromCloud() async {
    if (!_premium.isPremium) return const Right(null);
    try {
      final remoteModels = await _remote.fetchMilestones();
      for (final model in remoteModels) {
        final existing = await _local.fetchCollectionById(model.id);
        if (existing?.isDeleted == true) continue;
        final collection =
            MilestoneCollection.fromMilestone(model, SyncStatus.synced);
        if (existing != null) collection.preserveLocalOnlyFrom(existing);
        await _local.upsert(collection);
      }
      return const Right(null);
    } on AuthException {
      return const Left(AuthFailure());
    } on PostgrestException catch (e) {
      return Left(DatabaseFailure(e.message, code: e.code));
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }

  // ── getMilestoneById ───────────────────────────────────────────────────────

  @override
  Future<Either<Failure, Milestone>> getMilestoneById(String id) async {
    try {
      final local = await _local.fetchById(id);
      if (local != null) return Right(local.toDomain());
      if (!_premium.isPremium) {
        return Left(DatabaseFailure('Milestone $id not found'));
      }
      final model = await _remote.fetchMilestoneById(id);
      return Right(model);
    } on AuthException {
      return const Left(AuthFailure());
    } on PostgrestException catch (e) {
      return Left(DatabaseFailure(e.message, code: e.code));
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }

  // ── createMilestone ────────────────────────────────────────────────────────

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
    final userId = _getUserId();
    final precision = datePrecision.trim().toLowerCase() == 'year' ? 'year' : 'day';
    final storedDate =
        precision == 'year' ? DateTime(eventDate.year, 1, 1) : eventDate;
    final safeCategoryId = (categoryId == null || categoryId.trim().isEmpty)
        ? 'otros'
        : categoryId.trim().toLowerCase();

    final extracted = TextMetadataExtractor.extract(userNote);
    final tags = extracted.hashtags;
    final participantIds = _dedupeParticipantIds(participants);
    final safeProtagonists = _dedupeParticipantIds(protagonistIds)
        .where(participantIds.contains)
        .toList();

    if (!_premium.isPremium) {
      return _saveLocalOnly(
        title: (title == null || title.trim().isEmpty)
            ? milestoneFallbackTitleFromDescription(userNote)
            : title.trim(),
        description: userNote,
        userId: userId,
        eventDate: storedDate,
        savedLocationId: savedLocationId,
        locationName: locationName,
        locationCity: locationCity,
        locationCountry: locationCountry,
        latitude: latitude,
        longitude: longitude,
        categoryId: safeCategoryId,
        participants: participants,
        participantIds: participantIds,
        protagonistIds: safeProtagonists,
        tags: tags,
        isPublic: isPublic,
        driveFileId: driveFileId,
        localMediaPaths: localMediaPaths,
        localMediaTypes: localMediaTypes,
        voiceNotePath: voiceNotePath,
        voiceNoteDurationMs: voiceNoteDurationMs,
        voiceNotes: voiceNotes,
        contour: contour,
        datePrecision: precision,
      );
    }

    // Premium: local-first; Supabase + Drive en segundo plano (SyncService).
    final initialTitle = (title == null || title.trim().isEmpty)
        ? milestoneFallbackTitleFromDescription(userNote)
        : title.trim();

    final localResult = await _saveLocalOnly(
      title: initialTitle,
      description: userNote,
      userId: userId,
      eventDate: storedDate,
      savedLocationId: savedLocationId,
      locationName: locationName,
      locationCity: locationCity,
      locationCountry: locationCountry,
      latitude: latitude,
      longitude: longitude,
      categoryId: safeCategoryId,
      participants: participants,
      participantIds: participantIds,
      protagonistIds: safeProtagonists,
      tags: tags,
      isPublic: isPublic,
      driveFileId: driveFileId,
      localMediaPaths: localMediaPaths,
      localMediaTypes: localMediaTypes,
      voiceNotePath: voiceNotePath,
      voiceNoteDurationMs: voiceNoteDurationMs,
      voiceNotes: voiceNotes,
      contour: contour,
      datePrecision: precision,
    );

    return localResult.fold(
      Left.new,
      (saved) {
        unawaited(
          _enrichMilestoneWithBiographer(
            milestoneId: saved.id,
            title: title,
            userNote: userNote,
            eventDate: storedDate,
            locationName: locationName,
            imageBase64: imageBase64,
          ),
        );
        return Right(saved);
      },
    );
  }

  /// Narrativa IA en segundo plano; no bloquea guardar el hito.
  Future<void> _enrichMilestoneWithBiographer({
    required String milestoneId,
    required String? title,
    required String userNote,
    required DateTime eventDate,
    required String? locationName,
    required String? imageBase64,
  }) async {
    try {
      final bio = await _remote
          .callBiographerNarrative(
            userNote: userNote,
            date: eventDate,
            location: locationName,
            imageBase64: imageBase64,
          )
          .timeout(const Duration(seconds: 45));
      final raw = await _local.fetchCollectionById(milestoneId);
      if (raw == null) return;

      final aiTitle = bio.title.trim();
      if ((title == null || title.trim().isEmpty) && aiTitle.isNotEmpty) {
        raw.title = aiTitle;
      }
      final narrative = bio.narrative.trim();
      if (narrative.isNotEmpty) {
        raw.description = narrative;
      }
      raw.syncStatus = SyncStatus.pending;
      raw.isSynced = false;
      await _local.upsert(raw);
      scheduleCloudDataSync();
    } catch (_) {
      // Biographer opcional; el hito ya está en Isar.
    }
  }

  // ── deleteMilestone ────────────────────────────────────────────────────────

  @override
  Future<Either<Failure, void>> deleteMilestone(
    String id, {
    String? accessToken,
  }) async {
    try {
      final existing = await _local.fetchById(id);
      if (existing == null) {
        return const Right(null);
      }

      final premium = _premium.isPremium;
      if (premium) {
        await _local.deleteById(id, softDelete: true);
        scheduleCloudDataSync();
      } else {
        await _local.deleteById(id);
      }

      try {
        await _localMedia.deleteFolder(existing.eventDate, id);
      } catch (_) {
        // Best-effort local media cleanup.
      }

      return const Right(null);
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }

  // ── updateMilestone ────────────────────────────────────────────────────────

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
    try {
      final existing = await _local.fetchById(id);
      if (existing == null) {
        return Left(DatabaseFailure('Milestone $id not found'));
      }

      final extracted = TextMetadataExtractor.extract(description);
      final tags = extracted.hashtags;
      final resolvedIds = _dedupeParticipantIds(participantIds);
      final safeProtagonists = _dedupeParticipantIds(protagonistIds)
          .where(resolvedIds.contains)
          .toList();

      final dateForPaths = eventDate ?? existing.eventDate;
      final newPersistedItems = newMediaFiles.isEmpty
          ? <MediaItem>[]
          : await _persistLocalMediaItems(
              date: dateForPaths,
              milestoneId: existing.id,
              paths: newMediaFiles.map((f) => f.path).toList(),
              types: newMediaTypes,
            );
      final newEmbeds =
          newPersistedItems.map(MediaItemEmbed.fromDomain).toList();

      existing
        ..title = title
        ..description = description
        ..participants = resolvedIds
        ..protagonists = safeProtagonists
        ..tags = tags
        ..mediaItems = _mergeMediaOnUpdate(
          existing: existing,
          mediaToKeep: mediaToKeep,
          newEmbeds: newEmbeds,
          softDeleteRemoved: _premium.isPremium,
        )
        ..syncStatus = SyncStatus.pending
        ..isSynced = false;
      if (galleryCoverIndex != null) {
        existing.galleryCoverIndex = galleryCoverIndex;
      }
      _clampGalleryCoverIndex(existing);
      if (datePrecision != null) {
        existing.datePrecision =
            datePrecision.trim().toLowerCase() == 'year' ? 'year' : 'day';
      }
      if (eventDate != null) {
        final yearOnly =
            (existing.datePrecision ?? '').trim().toLowerCase() == 'year';
        existing.eventDate =
            yearOnly ? DateTime(eventDate.year, 1, 1) : eventDate;
      }
      existing.savedLocationId = savedLocationId;
      if (clearLocation) {
        existing.locationName = null;
        existing.latitude = null;
        existing.longitude = null;
        existing.location = null;
        existing.savedLocationId = null;
      } else {
      if (locationName != null) existing.locationName = locationName;
      if (clearCoordinates) {
        existing.latitude = null;
        existing.longitude = null;
      } else {
        if (latitude != null) existing.latitude = latitude;
        if (longitude != null) existing.longitude = longitude;
      }
      if (locationName != null ||
          locationCity != null ||
          locationCountry != null ||
          latitude != null ||
          longitude != null ||
          clearCoordinates) {
        final prev = existing.location;
        final name = locationName ?? prev?.name ?? existing.locationName;
        final lat = clearCoordinates
            ? null
            : (latitude ?? prev?.latitude ?? existing.latitude);
        final lon = clearCoordinates
            ? null
            : (longitude ?? prev?.longitude ?? existing.longitude);
        existing.location = (name == null || name.trim().isEmpty) &&
                lat == null &&
                lon == null
            ? null
            : (MilestoneLocationDataEmbed()
              ..name = name
              ..city = locationCity ?? prev?.city
              ..country = locationCountry ?? prev?.country
              ..latitude = lat
              ..longitude = lon);
      }
      }
      if (clearLocation || clearCoordinates) {
        clearContour = true;
      }
      if (categoryId != null) existing.categoryId = categoryId;
      await _applyVoiceNoteUpdate(
        existing: existing,
        date: dateForPaths,
        voiceNotePath: voiceNotePath,
        voiceNoteDurationMs: voiceNoteDurationMs,
        clearVoiceNote: clearVoiceNote,
        voiceNotes: voiceNotes,
      );
      _applyContourUpdate(
        existing: existing,
        contour: contour,
        clearContour: clearContour,
      );
      await _local.upsert(existing);
      scheduleCloudDataSync();

      return Right(existing.toDomain());
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, Milestone>> updateMilestoneContour({
    required String id,
    required MilestoneContour contour,
  }) async {
    try {
      final existing = await _local.fetchById(id);
      if (existing == null) {
        return Left(DatabaseFailure('Milestone $id not found'));
      }
      _writeContour(existing, contour);
      existing.syncStatus = SyncStatus.pending;
      existing.isSynced = false;
      await _local.upsert(existing);
      scheduleCloudDataSync();
      return Right(existing.toDomain());
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, Milestone>> setGalleryCoverIndex({
    required String id,
    required int index,
  }) async {
    try {
      final existing = await _local.fetchById(id);
      if (existing == null) {
        return Left(DatabaseFailure('Milestone $id not found'));
      }
      final n = existing.mediaItems.length;
      if (n == 0) {
        return Left(DatabaseFailure('El hito no tiene medios'));
      }
      existing.galleryCoverIndex = index.clamp(0, n - 1);
      existing.syncStatus = SyncStatus.pending;
      existing.isSynced = false;
      await _local.upsert(existing);
      scheduleCloudDataSync();
      return Right(existing.toDomain());
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, int>> importFromBackupJson(String json) async {
    try {
      final preview = BitacoraBackupJson.parseImportPreview(json);
      final refToIsar = <String, int>{};
      if (!preview.isLegacyMilestonesOnly) {
        await _importBackupSidecars(preview, refToIsar);
      }
      final milestones = BitacoraBackupJson.decodeMilestonesFromPreview(
        preview,
        userId: _getUserId(),
        forceUserId: true,
        savedLocationRefToIsarId: refToIsar.isEmpty ? null : refToIsar,
      );
      var n = 0;
      for (var i = 0; i < milestones.length; i++) {
        var ms = milestones[i];
        final raw = i < preview.milestoneMaps.length
            ? preview.milestoneMaps[i]
            : const <String, dynamic>{};
        ms = await _restoreImportedVoiceNote(ms, raw);
        final c = MilestoneCollection.fromMilestone(ms, SyncStatus.pending);
        _clampGalleryCoverIndex(c);
        await _local.upsert(c);
        n++;
      }
      return Right(n);
    } on FormatException catch (e) {
      return Left(DatabaseFailure(e.message));
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  Future<void> _importBackupSidecars(
    BitacoraImportPreview p,
    Map<String, int> refToIsarOut,
  ) async {
    for (final map in p.customCategoriesMaps) {
      final id = (map['id'] as String?)?.trim();
      if (id == null || id.isEmpty) continue;
      final name = (map['name'] as String?)?.trim();
      if (name == null || name.isEmpty) continue;
      final icon = (map['icon_name'] as String?)?.trim();
      if (icon == null || icon.isEmpty) continue;
      final colorVal = map['color_value'];
      final color = colorVal is int
          ? colorVal
          : (colorVal is num)
              ? colorVal.toInt()
              : 0xFF000000;
      final row = CategoryCollection()
        ..id = id
        ..name = name
        ..iconName = icon
        ..colorValue = color;
      await _categoryDs.upsert(row);
    }

    for (final map in p.groupsMaps) {
      final id = (map['id'] as String?)?.trim();
      if (id == null || id.isEmpty) continue;
      final name = (map['name'] as String?)?.trim();
      if (name == null || name.isEmpty) continue;
      final row = GroupCollection()
        ..id = id
        ..name = name
        ..builtIn = map['built_in'] as bool? ?? false;
      await _personGroupDs.upsertGroup(row);
    }

    for (final map in p.peopleMaps) {
      final id = (map['id'] as String?)?.trim();
      if (id == null || id.isEmpty) continue;
      final name = (map['name'] as String?)?.trim();
      String? facePath = (map['face_image_path'] as String?)?.trim();
      final embedded = map['face_portrait_base64'];
      final restored = await _persistImportedPersonFaceIfAny(
        personId: id,
        base64Body: embedded,
      );
      if (restored != null && restored.isNotEmpty) {
        facePath = restored;
      }
      final row = PersonCollection()
        ..id = id
        ..name = (name != null && name.isNotEmpty) ? name : id
        ..firstName = (map['first_name'] as String?)?.trim()
        ..lastName = (map['last_name'] as String?)?.trim()
        ..birthDate = _parseOptionalIsoDate(map['birth_date'] as String?)
        ..group = ''
        ..notes = (map['notes'] as String?) ?? ''
        ..linkedUserEmail = (map['linked_user_email'] as String?)?.trim()
        ..linkedUserId = (map['linked_user_id'] as String?)?.trim()
        ..faceImagePath = facePath
        ..driveFaceFileId = (map['drive_face_file_id'] as String?)?.trim();
      await _personDs.upsert(row);
    }

    for (final map in p.savedLocationsMaps) {
      final ref = (map['ref'] as String?)?.trim();
      if (ref == null || ref.isEmpty) continue;
      final locName = (map['name'] as String?)?.trim();
      if (locName == null || locName.isEmpty) continue;
      final row = SavedLocationCollection()
        ..clientId = (map['client_id'] as String?)?.trim() ?? const Uuid().v4()
        ..name = locName
        ..city = (map['city'] as String?)?.trim()
        ..country = (map['country'] as String?)?.trim()
        ..latitude = (map['latitude'] as num?)?.toDouble()
        ..longitude = (map['longitude'] as num?)?.toDouble();
      final saved = await _savedLocationDs.upsert(row);
      refToIsarOut[ref] = saved.isarId;
    }

    for (final map in p.personGroupLinksMaps) {
      final pid = (map['person_id'] as String?)?.trim();
      final gid = (map['group_id'] as String?)?.trim();
      if (pid == null || gid == null) continue;
      await _personGroupDs.putPersonGroupLinkForImport(pid, gid);
    }

    for (final map in p.relationshipsMaps) {
      final id = (map['id'] as String?)?.trim();
      if (id == null || id.isEmpty) continue;
      final personId = (map['person_id'] as String?)?.trim();
      final relatedId = (map['related_person_id'] as String?)?.trim();
      if (personId == null || relatedId == null) continue;
      final type = (map['relationship_type'] as String?)?.trim();
      if (type == null || type.isEmpty) continue;
      final row = RelationshipCollection()
        ..id = id
        ..personId = personId
        ..relatedPersonId = relatedId
        ..relationshipType = type
        ..startDate = _parseOptionalIsoDate(map['start_date'] as String?)
        ..endDate = _parseOptionalIsoDate(map['end_date'] as String?)
        ..isCurrent = map['is_current'] as bool? ?? true;
      await _relationshipDs.put(row);
    }
  }

  static DateTime? _parseOptionalIsoDate(String? raw) {
    final v = raw?.trim();
    if (v == null || v.isEmpty) return null;
    return DateTime.tryParse(v);
  }

  /// Decodifica [face_portrait_base64] del backup y escribe `faces/<personId>.jpg`.
  Future<String?> _persistImportedPersonFaceIfAny({
    required String personId,
    Object? base64Body,
  }) async {
    if (base64Body is! String) return null;
    final normalized = base64Body.replaceAll(RegExp(r'\s'), '');
    if (normalized.isEmpty) return null;
    try {
      final bytes = base64Decode(normalized);
      if (bytes.isEmpty) return null;
      final appDir = await getApplicationDocumentsDirectory();
      final facesDir = Directory('${appDir.path}/faces');
      if (!facesDir.existsSync()) {
        await facesDir.create(recursive: true);
      }
      final destPath = '${facesDir.path}/$personId.jpg';
      await File(destPath).writeAsBytes(bytes, flush: true);
      return destPath;
    } catch (_) {
      return null;
    }
  }

  List<MediaItemEmbed> _mergeMediaOnUpdate({
    required MilestoneCollection existing,
    required List<MediaItem> mediaToKeep,
    required List<MediaItemEmbed> newEmbeds,
    required bool softDeleteRemoved,
  }) {
    final keepByPath = {for (final k in mediaToKeep) k.localPath: k};
    final merged = <MediaItemEmbed>[];

    for (final old in existing.mediaItems) {
      if (old.isDeleted) {
        merged.add(old);
        continue;
      }
      final kept = keepByPath.remove(old.localPath);
      if (kept != null) {
        merged.add(MediaItemEmbed.fromDomain(kept)
          ..driveFileId = old.driveFileId ?? kept.driveFileId
          ..isSynced = old.isSynced
          ..isDeleted = false);
      } else if (softDeleteRemoved) {
        merged.add(MediaItemEmbed()
          ..localPath = old.localPath
          ..thumbnailPath = old.thumbnailPath
          ..mediaType = old.mediaType
          ..driveFileId = old.driveFileId
          ..isSynced = false
          ..isDeleted = true);
      }
    }

    for (final kept in keepByPath.values) {
      merged.add(MediaItemEmbed.fromDomain(kept));
    }
    merged.addAll(newEmbeds);
    return merged;
  }

  void _clampGalleryCoverIndex(MilestoneCollection c) {
    final n = c.mediaItems.where((e) => !e.isDeleted).length;
    if (n <= 0) {
      c.galleryCoverIndex = 0;
    } else if (c.galleryCoverIndex < 0) {
      c.galleryCoverIndex = 0;
    } else if (c.galleryCoverIndex >= n) {
      c.galleryCoverIndex = n - 1;
    }
  }

  // ── Private helpers ────────────────────────────────────────────────────────

  Future<Either<Failure, Milestone>> _saveLocalOnly({
    required String title,
    required String? description,
    required String userId,
    required DateTime eventDate,
    required int? savedLocationId,
    required String? locationName,
    required String? locationCity,
    required String? locationCountry,
    required double? latitude,
    required double? longitude,
    required String categoryId,
    required List<String> participants,
    required List<String> participantIds,
    required List<String> protagonistIds,
    required List<String> tags,
    required bool isPublic,
    required String? driveFileId,
    required List<String> localMediaPaths,
    required List<MediaType> localMediaTypes,
    String? voiceNotePath,
    int? voiceNoteDurationMs,
    List<MilestoneVoiceNote> voiceNotes = const [],
    MilestoneContour? contour,
    String datePrecision = 'day',
  }) async {
    try {
      final milestoneId = _uuid.v4();
      final collection = MilestoneCollection()
        ..id = milestoneId
        ..userId = userId
        ..title = title
        ..description = description
        ..participants = List<String>.from(participantIds)
        ..protagonists = List<String>.from(protagonistIds)
        ..tags = List<String>.from(tags)
        ..eventDate = eventDate
        ..datePrecision = datePrecision
        ..savedLocationId = savedLocationId
        ..location = (() {
          final name = locationName;
          final lat = latitude;
          final lon = longitude;
          if ((name == null || name.trim().isEmpty) && lat == null && lon == null) {
            return null;
          }
          final city = (locationCity?.trim().isEmpty ?? true)
              ? null
              : locationCity?.trim();
          final country = (locationCountry?.trim().isEmpty ?? true)
              ? null
              : locationCountry?.trim();
          return MilestoneLocationDataEmbed()
            ..name = name
            ..city = city
            ..country = country
            ..latitude = lat
            ..longitude = lon;
        })()
        ..locationName = locationName
        ..latitude = latitude
        ..longitude = longitude
        ..categoryId = categoryId
        ..isPublic = isPublic
        ..createdAt = DateTime.now()
        ..driveFileId = driveFileId
        ..syncStatus = SyncStatus.pending
        ..isSynced = false
        ..media = [];

      if (localMediaPaths.isNotEmpty) {
        final items = await _persistLocalMediaItems(
          date: eventDate,
          milestoneId: milestoneId,
          paths: localMediaPaths,
          types: localMediaTypes,
        );
        collection.mediaItems = items.map(MediaItemEmbed.fromDomain).toList();
      }
      await _persistVoiceNotesOnCollection(
        collection: collection,
        date: eventDate,
        notes: resolveMilestoneVoiceNotes(
          voiceNotes: voiceNotes,
          voiceNotePath: voiceNotePath,
          voiceNoteDurationMs: voiceNoteDurationMs,
        ),
      );
      _writeContour(collection, contour);
      final saved = await _local.upsert(collection);
      scheduleCloudDataSync();

      return Right(saved.toDomain());
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  Future<List<MediaItem>> _persistLocalMediaItems({
    required DateTime date,
    required String milestoneId,
    required List<String> paths,
    required List<MediaType> types,
  }) async {
    final out = <MediaItem>[];

    for (var i = 0; i < paths.length; i++) {
      final path = paths[i];
      final type = i < types.length ? types[i] : MediaType.image;

      final destPath = await _localMedia.moveFileToMilestoneFolder(
        date: date,
        milestoneId: milestoneId,
        sourcePath: path,
      );
      if (destPath == null) continue;

      if (type == MediaType.video) {
        final thumbPath = await _localMedia.generateVideoThumbnail(
          date: date,
          milestoneId: milestoneId,
          videoPath: destPath,
        );
        out.add(
          MediaItem(
            localPath: destPath,
            thumbnailPath: thumbPath ?? destPath,
            mediaType: MediaType.video,
            isSynced: false,
          ),
        );
      } else {
        out.add(
          MediaItem(
            localPath: destPath,
            thumbnailPath: destPath,
            mediaType: MediaType.image,
            isSynced: false,
          ),
        );
      }
    }

    return out;
  }

  Future<void> _persistVoiceNotesOnCollection({
    required MilestoneCollection collection,
    required DateTime date,
    required List<MilestoneVoiceNote> notes,
  }) async {
    final stored = <VoiceNoteEmbed>[];
    for (final note in notes) {
      final dest = await _storeVoiceFile(
        date: date,
        milestoneId: collection.id,
        sourcePath: note.path,
      );
      if (dest == null) continue;
      stored.add(
        VoiceNoteEmbed()
          ..path = dest
          ..durationMs = note.durationMs,
      );
    }
    _writeVoiceNotes(collection, stored);
  }

  Future<void> _applyVoiceNoteUpdate({
    required MilestoneCollection existing,
    required DateTime date,
    required String? voiceNotePath,
    required int? voiceNoteDurationMs,
    required bool clearVoiceNote,
    required List<MilestoneVoiceNote>? voiceNotes,
  }) async {
    final previous = resolveMilestoneVoiceNotes(
      voiceNotes: existing.voiceNotes.map((e) => e.toDomain()).toList(),
      voiceNotePath: existing.voiceNotePath,
      voiceNoteDurationMs: existing.voiceNoteDurationMs,
    );

    if (clearVoiceNote) {
      for (final note in previous) {
        await _deleteVoiceFile(note.path);
      }
      _writeVoiceNotes(existing, const []);
      return;
    }

    final List<MilestoneVoiceNote> next;
    if (voiceNotes != null) {
      next = voiceNotes;
    } else {
      final src = (voiceNotePath ?? '').trim();
      if (src.isEmpty) {
        if (existing.voiceNotes.isEmpty && previous.isNotEmpty) {
          existing.voiceNotes =
              previous.map(VoiceNoteEmbed.fromDomain).toList();
        }
        return;
      }
      next = [
        MilestoneVoiceNote(path: src, durationMs: voiceNoteDurationMs),
      ];
    }

    final kept = <String>{};
    final stored = <VoiceNoteEmbed>[];
    for (final note in next) {
      final src = note.path.trim();
      if (src.isEmpty) continue;
      final already = previous.any((old) => old.path.trim() == src);
      final dest = already
          ? src
          : await _storeVoiceFile(
              date: date,
              milestoneId: existing.id,
              sourcePath: src,
            );
      if (dest == null) {
        throw StateError('No se pudo guardar la nota de voz');
      }
      if (!already && dest != src) {
        try {
          final original = File(src);
          if (await original.exists()) await original.delete();
        } catch (_) {}
      }
      kept.add(dest);
      stored.add(
        VoiceNoteEmbed()
          ..path = dest
          ..durationMs = note.durationMs,
      );
    }
    for (final note in previous) {
      if (!kept.contains(note.path.trim())) {
        await _deleteVoiceFile(note.path);
      }
    }
    _writeVoiceNotes(existing, stored);
  }

  Future<String?> _storeVoiceFile({
    required DateTime date,
    required String milestoneId,
    required String sourcePath,
  }) async {
    final src = sourcePath.trim();
    if (src.isEmpty) return null;
    final source = File(src);
    if (!await source.exists()) return null;
    final folder = await _localMedia.ensureMilestoneFolder(
      date: date,
      milestoneId: milestoneId,
    );
    if (folder == null) return null;
    if (p.equals(p.dirname(src), folder)) return src;

    final ext = p.extension(src);
    final staged = p.join(
      Directory.systemTemp.path,
      'voice_note_${_uuid.v4()}${ext.isEmpty ? '.m4a' : ext}',
    );
    try {
      await source.copy(staged);
      final dest = await _localMedia.moveFileToMilestoneFolder(
        date: date,
        milestoneId: milestoneId,
        sourcePath: staged,
      );
      return dest;
    } catch (_) {
      return null;
    } finally {
      try {
        final stagedFile = File(staged);
        if (await stagedFile.exists()) await stagedFile.delete();
      } catch (_) {}
    }
  }

  void _writeVoiceNotes(
    MilestoneCollection collection,
    List<VoiceNoteEmbed> notes,
  ) {
    collection.voiceNotes = List<VoiceNoteEmbed>.from(notes);
    if (notes.isEmpty) {
      collection.voiceNotePath = null;
      collection.voiceNoteDurationMs = null;
      return;
    }
    collection.voiceNotePath = notes.first.path;
    collection.voiceNoteDurationMs = notes.first.durationMs;
  }

  void _writeContour(MilestoneCollection collection, MilestoneContour? contour) {
    if (contour == null) {
      collection.contourLatitudes = [];
      collection.contourLongitudes = [];
      collection.contourName = null;
      return;
    }
    collection.contourLatitudes = [
      for (final point in contour.ring) point.latitude,
    ];
    collection.contourLongitudes = [
      for (final point in contour.ring) point.longitude,
    ];
    collection.contourName = contour.name ?? '';
  }

  void _applyContourUpdate({
    required MilestoneCollection existing,
    required MilestoneContour? contour,
    required bool clearContour,
  }) {
    if (clearContour) {
      _writeContour(existing, null);
      return;
    }
    if (contour != null) _writeContour(existing, contour);
  }

  Future<void> _deleteVoiceFile(String? path) async {
    final filePath = (path ?? '').trim();
    if (filePath.isEmpty) return;
    try {
      final file = File(filePath);
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  Future<Milestone> _restoreImportedVoiceNote(
    Milestone milestone,
    Map<String, dynamic> raw,
  ) async {
    final notes = resolveMilestoneVoiceNotes(
      voiceNotes: milestone.voiceNotes,
      voiceNotePath: milestone.voiceNotePath,
      voiceNoteDurationMs: milestone.voiceNoteDurationMs,
    );
    final rawNotes = raw['voice_notes'];
    final embeddedNotes = <String?>[];
    if (rawNotes is List) {
      for (final item in rawNotes) {
        if (item is Map && item['base64'] is String) {
          embeddedNotes.add((item['base64'] as String).trim());
        } else {
          embeddedNotes.add(null);
        }
      }
    }
    final legacyEmbedded = raw['voice_note_base64'];
    final hasLegacy =
        legacyEmbedded is String && legacyEmbedded.trim().isNotEmpty;
    final hasAnyEmbedded =
        hasLegacy || embeddedNotes.any((e) => e != null && e.isNotEmpty);
    if (!hasAnyEmbedded) return milestone;

    try {
      final folder = await _localMedia.ensureMilestoneFolder(
        date: milestone.eventDate,
        milestoneId: milestone.id,
      );
      if (folder == null) return milestone;

      final restored = <MilestoneVoiceNote>[];
      final count = notes.isEmpty ? (hasLegacy ? 1 : 0) : notes.length;
      for (var i = 0; i < count; i++) {
        final note = i < notes.length
            ? notes[i]
            : MilestoneVoiceNote(
                path: '',
                durationMs: milestone.voiceNoteDurationMs,
              );
        String? payload;
        if (i < embeddedNotes.length) payload = embeddedNotes[i];
        if ((payload == null || payload.isEmpty) && i == 0 && hasLegacy) {
          payload = legacyEmbedded.trim();
        }
        if (payload == null || payload.isEmpty) {
          if (note.path.trim().isNotEmpty) restored.add(note);
          continue;
        }
        final bytes = base64Decode(payload);
        if (bytes.isEmpty) {
          if (note.path.trim().isNotEmpty) restored.add(note);
          continue;
        }
        final dest = i == 0
            ? p.join(folder, 'voice_note.m4a')
            : p.join(folder, 'voice_note_$i.m4a');
        await File(dest).writeAsBytes(bytes, flush: true);
        restored.add(
          MilestoneVoiceNote(path: dest, durationMs: note.durationMs),
        );
      }
      if (restored.isEmpty) return milestone;
      return Milestone(
        id: milestone.id,
        userId: milestone.userId,
        title: milestone.title,
        description: milestone.description,
        participants: milestone.participants,
        participantIds: milestone.participantIds,
        protagonistIds: milestone.protagonistIds,
        tags: milestone.tags,
        media: milestone.media,
        mediaItems: milestone.mediaItems,
        galleryCoverIndex: milestone.galleryCoverIndex,
        voiceNotePath: restored.first.path,
        voiceNoteDurationMs: restored.first.durationMs,
        voiceNotes: restored,
        contour: milestone.contour,
        eventDate: milestone.eventDate,
        datePrecision: milestone.datePrecision,
        savedLocationId: milestone.savedLocationId,
        locationName: milestone.locationName,
        locationCity: milestone.locationCity,
        locationCountry: milestone.locationCountry,
        latitude: milestone.latitude,
        longitude: milestone.longitude,
        categoryId: milestone.categoryId,
        isPublic: milestone.isPublic,
        createdAt: milestone.createdAt,
        driveFileId: milestone.driveFileId,
        isSynced: milestone.isSynced,
      );
    } catch (_) {
      return milestone;
    }
  }

  static List<String> _dedupeParticipantIds(List<String> ids) {
    final seen = <String>{};
    final out = <String>[];
    for (final id in ids) {
      final t = id.trim();
      if (t.isEmpty) continue;
      if (seen.add(t)) out.add(t);
    }
    return out;
  }

}
