// lib/features/milestones/data/models/local/milestone_collection.dart
import 'package:isar/isar.dart';
import '../../../../../domain/entities/milestone.dart';
import '../../../../../domain/entities/milestone_contour.dart';
import '../../../../../domain/entities/milestone_voice_note.dart';
import 'media_asset_embed.dart';
import 'media_item_embed.dart';
import 'voice_note_embed.dart';

part 'milestone_collection.g.dart';

// 
enum SyncStatus { synced, pending }

@embedded
class MilestoneLocationDataEmbed {
  String? name;
  String? city;
  String? country;
  double? latitude;
  double? longitude;
}

@Collection()
class MilestoneCollection {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true)
  late String id;

  late String userId;
  late String title;
  String? description;
  // Centralized people: store Person IDs here (was previously plain names).
  List<String> participants = [];
  /// Subset of [participants] marked as protagonists.
  List<String> protagonists = [];
  List<String> tags = [];
  DateTime eventDate = DateTime.fromMillisecondsSinceEpoch(0);

  /// `day` o `year`. Nulo en bases anteriores: se lee como día.
  /// El nombre Isar queda al final del alfabeto para no renumerar propiedades ya guardadas.
  @Name('zzDatePrecision')
  String? datePrecision;

  /// Link to a saved favorite location (Isar `SavedLocationCollection.isarId`).
  int? savedLocationId;
  /// New location structure (preferred).
  MilestoneLocationDataEmbed? location;

  /// Legacy fields (kept for backward compatibility with older local DB data).
  String? locationName;
  double? latitude;
  double? longitude;
  String? categoryId;
  late bool isPublic;
  DateTime createdAt = DateTime.fromMillisecondsSinceEpoch(0);
  String? driveFileId;
  String? driveFolderId;

  @Enumerated(EnumType.name)
  late SyncStatus syncStatus;

  /// UUID de la fila en Supabase (null hasta el primer insert remoto).
  String? supabaseId;

  /// `true` solo tras confirmación de guardado en Supabase.
  bool isSynced = false;

  /// Borrado lógico (premium); purga física tras sincronizar con la nube.
  bool isDeleted = false;

  List<MediaAssetEmbed> media = [];
  List<MediaItemEmbed> mediaItems = [];
  int galleryCoverIndex = 0;

  /// Nota de voz local (opcional). No forma parte de [mediaItems].
  String? voiceNotePath;
  int? voiceNoteDurationMs;

  /// Notas de voz. Vacío en bases anteriores: se lee [voiceNotePath].
  List<VoiceNoteEmbed> voiceNotes = [];

  /// Contorno simplificado. Listas paralelas; vacías si no hay silueta.
  List<double> contourLatitudes = [];
  List<double> contourLongitudes = [];
  String? contourName;

  static MilestoneCollection fromMilestone(
      Milestone milestone, SyncStatus status) {
    return MilestoneCollection()
      ..id = milestone.id
      ..userId = milestone.userId
      ..title = milestone.title
      ..description = milestone.description
      ..participants = List<String>.from(milestone.participantIds)
      ..protagonists = List<String>.from(milestone.protagonistIds)
      ..tags = List<String>.from(milestone.tags)
      ..eventDate = milestone.eventDate
      ..datePrecision = milestone.datePrecision
      ..savedLocationId = milestone.savedLocationId
      ..location = (() {
        final name = milestone.locationName;
        final lat = milestone.latitude;
        final lon = milestone.longitude;
        if ((name == null || name.trim().isEmpty) && lat == null && lon == null) {
          return null;
        }
        return MilestoneLocationDataEmbed()
          ..name = name
          ..city = milestone.locationCity
          ..country = milestone.locationCountry
          ..latitude = lat
          ..longitude = lon;
      })()
      ..locationName = milestone.locationName
      ..latitude = milestone.latitude
      ..longitude = milestone.longitude
      ..categoryId = milestone.categoryId
      ..isPublic = milestone.isPublic
      ..createdAt = milestone.createdAt
      ..driveFileId = milestone.driveFileId
      ..syncStatus = status
      ..isSynced = status == SyncStatus.synced
      ..supabaseId = status == SyncStatus.synced ? milestone.id : null
      ..media = milestone.media.map(MediaAssetEmbed.fromEntity).toList()
      ..mediaItems = milestone.mediaItems.map(MediaItemEmbed.fromDomain).toList()
      ..galleryCoverIndex = milestone.galleryCoverIndex
      ..voiceNotePath = milestone.voiceNotePath
      ..voiceNoteDurationMs = milestone.voiceNoteDurationMs
      ..voiceNotes = resolveMilestoneVoiceNotes(
        voiceNotes: milestone.voiceNotes,
        voiceNotePath: milestone.voiceNotePath,
        voiceNoteDurationMs: milestone.voiceNoteDurationMs,
      ).map(VoiceNoteEmbed.fromDomain).toList()
      ..contourLatitudes =
          milestone.contour?.ring.map((p) => p.latitude).toList() ?? []
      ..contourLongitudes =
          milestone.contour?.ring.map((p) => p.longitude).toList() ?? []
      ..contourName = milestone.contour?.name;
  }

  Milestone toDomain() {
    final loc = location;
    final legacyName = locationName;
    final name = (loc?.name?.trim().isNotEmpty ?? false)
        ? loc!.name!.trim()
        : (legacyName?.trim().isNotEmpty ?? false)
            ? legacyName!.trim()
            : null;
    final lat = loc?.latitude ?? latitude;
    final lon = loc?.longitude ?? longitude;

    return Milestone(
      id: id,
      userId: userId,
      title: title,
      description: description,
      participants: const [],
      participantIds: List<String>.from(participants),
      protagonistIds: List<String>.from(protagonists),
      tags: List<String>.from(tags),
      media: media.map((e) => e.toDomain()).toList(),
      mediaItems: mediaItems
          .where((e) => !e.isDeleted)
          .map((e) => e.toDomain())
          .toList(),
      galleryCoverIndex: galleryCoverIndex,
      voiceNotePath: voiceNotePath,
      voiceNoteDurationMs: voiceNoteDurationMs,
      voiceNotes: resolveMilestoneVoiceNotes(
        voiceNotes: voiceNotes.map((e) => e.toDomain()).toList(),
        voiceNotePath: voiceNotePath,
        voiceNoteDurationMs: voiceNoteDurationMs,
      ),
      contour: _contourFromLists(),
      eventDate: eventDate,
      datePrecision: (datePrecision ?? '').trim().toLowerCase() == 'year'
          ? 'year'
          : 'day',
      savedLocationId: savedLocationId,
      locationName: name,
      locationCity: (loc?.city?.trim().isNotEmpty ?? false) ? loc!.city!.trim() : null,
      locationCountry:
          (loc?.country?.trim().isNotEmpty ?? false) ? loc!.country!.trim() : null,
      latitude: lat,
      longitude: lon,
      categoryId: categoryId,
      isPublic: isPublic,
      createdAt: createdAt,
      driveFileId: driveFileId,
      isSynced: isSynced,
    );
  }

  /// Campos que no viajan a Supabase. Un pull remoto no debe borrarlos.
  void preserveLocalOnlyFrom(MilestoneCollection existing) {
    datePrecision = existing.datePrecision;
    voiceNotePath = existing.voiceNotePath;
    voiceNoteDurationMs = existing.voiceNoteDurationMs;
    voiceNotes = List<VoiceNoteEmbed>.from(existing.voiceNotes);
    contourLatitudes = List<double>.from(existing.contourLatitudes);
    contourLongitudes = List<double>.from(existing.contourLongitudes);
    contourName = existing.contourName;
  }

  MilestoneContour? _contourFromLists() {
    final n = contourLatitudes.length < contourLongitudes.length
        ? contourLatitudes.length
        : contourLongitudes.length;
    if (n < 3) {
      final name = contourName?.trim();
      if (name == null) return null;
      return MilestoneContour(name: name.isEmpty ? null : name, ring: const []);
    }
    return MilestoneContour(
      name: contourName,
      ring: [
        for (var i = 0; i < n; i++)
          ContourPoint(
            latitude: contourLatitudes[i],
            longitude: contourLongitudes[i],
          ),
      ],
    );
  }
}
