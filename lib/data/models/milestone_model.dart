import '../../core/constants/milestone_category_seeds.dart';
import '../../domain/entities/milestone.dart';
import 'media_asset_model.dart';

class MilestoneModel extends Milestone {
  const MilestoneModel({
    required super.id,
    required super.userId,
    required super.title,
    super.description,
    super.participants = const [],
    super.participantIds = const [],
    super.protagonistIds = const [],
    super.tags = const [],
    super.media = const [],
    super.mediaItems = const [],
    super.galleryCoverIndex = 0,
    super.voiceNotePath,
    super.voiceNoteDurationMs,
    super.voiceNotes,
    super.contour,
    required super.eventDate,
    super.datePrecision,
    super.savedLocationId,
    super.locationName,
    super.locationCity,
    super.locationCountry,
    super.latitude,
    super.longitude,
    super.categoryId,
    super.isPublic = false,
    required super.createdAt,
    super.driveFileId,
    super.isSynced = true,
  });

  factory MilestoneModel.fromJson(Map<String, dynamic> json) {
    double? latitude;
    double? longitude;

    final latRaw = json['latitude'];
    final lngRaw = json['longitude'];
    if (latRaw is num && lngRaw is num) {
      latitude = latRaw.toDouble();
      longitude = lngRaw.toDouble();
    } else {
      final coords = json['location_coords'];
      if (coords is Map) {
        final rawCoords = coords['coordinates'];
        if (rawCoords is List && rawCoords.length >= 2) {
          longitude = (rawCoords[0] as num).toDouble();
          latitude = (rawCoords[1] as num).toDouble();
        }
      }
    }

    return MilestoneModel(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      title: json['title'] as String,
      description: json['description'] as String?,
      participants: List<String>.from(
        json['participant_ids'] as List? ?? json['participants'] as List? ?? [],
      ),
      participantIds: List<String>.from(
        json['participant_ids'] as List? ?? json['participants'] as List? ?? [],
      ),
      // Backend does not persist this (yet). It remains local-only.
      protagonistIds: const [],
      tags: List<String>.from(json['tags'] as List? ?? []),
      media: (json['media_assets'] as List? ?? [])
          .map((e) => MediaAssetModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      galleryCoverIndex:
          (json['gallery_cover_index'] as num?)?.toInt() ?? 0,
      eventDate: _parseRemoteEventDate(json),
      // Backend does not persist this (yet). It remains local-only.
      savedLocationId: null,
      locationName: json['location_name'] as String?,
      // Backend does not persist these (yet). They remain local-only.
      locationCity: null,
      locationCountry: null,
      latitude: latitude,
      longitude: longitude,
      categoryId: _categoryIdFromRemote(json['category'] as String?),
      isPublic: json['is_public'] as bool? ?? false,
      createdAt: DateTime.parse(json['created_at'] as String),
      driveFileId: json['drive_file_id'] as String?,
      isSynced: true,
    );
  }

  static DateTime _parseRemoteEventDate(Map<String, dynamic> json) {
    final raw = json['milestone_date'];
    if (raw is String && raw.trim().isNotEmpty) {
      return DateTime.parse(raw);
    }
    throw const FormatException('Missing milestone_date');
  }

  static String _remoteDateIso(DateTime date) => date.toUtc().toIso8601String();

  static void _putRemoteDate(Map<String, dynamic> map, DateTime eventDate) {
    map['milestone_date'] = _remoteDateIso(eventDate);
  }

  static final Set<String> _builtInCategoryIds = {
    for (final s in kMilestoneCategorySeeds) s.id.toLowerCase(),
  };

  static final RegExp _customCategoryClientId = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  static String? _categoryIdFromRemote(String? raw) {
    final v = (raw ?? '').trim().toLowerCase();
    if (v.isEmpty) return null;

    if (_builtInCategoryIds.contains(v)) return v;

    // Categorías personalizadas: client_id en custom_categories (UUID).
    if (_customCategoryClientId.hasMatch(v)) return v;

    // Textos legacy (antes de ids estables).
    if (v == 'general') return 'otros';
    if (v == 'cumpleaños' || v == 'cumpleanos') return 'familia';
    if (v == 'boda') return 'amor';
    if (v == 'especial') return 'otros';
    return 'otros';
  }

  // Método estático para construir el payload de inserción.
  // No incluye 'id', 'user_id' ni 'created_at' — los genera Supabase.
  static Map<String, dynamic> toInsertMap({
    required String title,
    required String? description,
    List<String> participantIds = const [],
    List<String> protagonistIds = const [],
    List<String> tags = const [],
    required DateTime eventDate,
    required String? locationName,
    required double? latitude,
    required double? longitude,
    required String categoryId,
    required bool isPublic,
    String? driveFileId,
  }) {
    final map = <String, dynamic>{
      'title': title,
      'participant_ids': participantIds,
      'tags': tags,
      'category': categoryId,
      'is_public': isPublic,
    };
    _putRemoteDate(map, eventDate);
    if (description != null) map['description'] = description;
    if (locationName != null) map['location_name'] = locationName;
    if (latitude != null && longitude != null) {
      map['latitude'] = latitude;
      map['longitude'] = longitude;
    }
    if (driveFileId != null) map['drive_file_id'] = driveFileId;
    return map;
  }

  static Map<String, dynamic> toUpdateMap({
    String? title,
    String? categoryId,
    required String description,
    DateTime? eventDate,
    String? locationName,
    double? latitude,
    double? longitude,
    List<String>? participantIds,
    List<String>? protagonistIds,
    List<String>? tags,
  }) {
    final map = <String, dynamic>{'description': description};
    if (title != null) map['title'] = title;
    if (categoryId != null) map['category'] = categoryId;
    if (eventDate != null) _putRemoteDate(map, eventDate);
    if (locationName != null) map['location_name'] = locationName;
    if (latitude != null && longitude != null) {
      map['latitude'] = latitude;
      map['longitude'] = longitude;
    }
    if (participantIds != null) map['participant_ids'] = participantIds;
    // protagonistIds is local-only for now.
    if (tags != null) map['tags'] = tags;
    return map;
  }
}
