import 'package:isar/isar.dart';

import '../../features/milestones/data/models/local/category_collection.dart';
import '../../features/milestones/data/models/local/group_collection.dart';
import '../../features/milestones/data/models/local/media_asset_embed.dart';
import '../../features/milestones/data/models/local/media_item_embed.dart';
import '../../features/milestones/data/models/local/milestone_collection.dart';
import '../../features/milestones/data/models/local/person_collection.dart';
import '../../features/milestones/data/models/local/person_group_link_collection.dart';
import '../../features/milestones/data/models/local/relationship_collection.dart';
import '../../features/milestones/data/models/local/saved_location_collection.dart';
import '../../features/milestones/data/models/local/voice_note_embed.dart';

/// Copia en memoria de las colecciones que toca la importación.
class BitacoraDbSnapshot {
  BitacoraDbSnapshot._({
    required this.milestones,
    required this.people,
    required this.categories,
    required this.savedLocations,
    required this.groups,
    required this.links,
    required this.relationships,
  });

  final List<MilestoneCollection> milestones;
  final List<PersonCollection> people;
  final List<CategoryCollection> categories;
  final List<SavedLocationCollection> savedLocations;
  final List<GroupCollection> groups;
  final List<PersonGroupLinkCollection> links;
  final List<RelationshipCollection> relationships;

  static Future<BitacoraDbSnapshot?> capture(Isar? isar) async {
    if (isar == null) return null;
    return BitacoraDbSnapshot._(
      milestones: (await isar.milestoneCollections.where().findAll())
          .map(_cloneMilestone)
          .toList(),
      people: (await isar.personCollections.where().findAll())
          .map(_clonePerson)
          .toList(),
      categories: (await isar.categoryCollections.where().findAll())
          .map(_cloneCategory)
          .toList(),
      savedLocations: (await isar.savedLocationCollections.where().findAll())
          .map(_cloneSavedLocation)
          .toList(),
      groups: (await isar.groupCollections.where().findAll())
          .map(_cloneGroup)
          .toList(),
      links: (await isar.personGroupLinkCollections.where().findAll())
          .map(_cloneLink)
          .toList(),
      relationships: (await isar.relationshipCollections.where().findAll())
          .map(_cloneRelationship)
          .toList(),
    );
  }

  Future<void> restore(Isar isar) async {
    await isar.writeTxn(() async {
      await isar.milestoneCollections.clear();
      await isar.personCollections.clear();
      await isar.categoryCollections.clear();
      await isar.savedLocationCollections.clear();
      await isar.groupCollections.clear();
      await isar.personGroupLinkCollections.clear();
      await isar.relationshipCollections.clear();

      await isar.milestoneCollections.putAll(milestones.map(_cloneMilestone).toList());
      await isar.personCollections.putAll(people.map(_clonePerson).toList());
      await isar.categoryCollections.putAll(categories.map(_cloneCategory).toList());
      await isar.savedLocationCollections
          .putAll(savedLocations.map(_cloneSavedLocation).toList());
      await isar.groupCollections.putAll(groups.map(_cloneGroup).toList());
      await isar.personGroupLinkCollections.putAll(links.map(_cloneLink).toList());
      await isar.relationshipCollections
          .putAll(relationships.map(_cloneRelationship).toList());
    });
  }

  static MilestoneCollection _cloneMilestone(MilestoneCollection s) {
    return MilestoneCollection()
      ..isarId = s.isarId
      ..id = s.id
      ..userId = s.userId
      ..title = s.title
      ..description = s.description
      ..participants = List<String>.from(s.participants)
      ..protagonists = List<String>.from(s.protagonists)
      ..tags = List<String>.from(s.tags)
      ..eventDate = s.eventDate
      ..datePrecision = s.datePrecision
      ..savedLocationId = s.savedLocationId
      ..location = s.location == null
          ? null
          : (MilestoneLocationDataEmbed()
            ..name = s.location!.name
            ..city = s.location!.city
            ..country = s.location!.country
            ..latitude = s.location!.latitude
            ..longitude = s.location!.longitude)
      ..locationName = s.locationName
      ..latitude = s.latitude
      ..longitude = s.longitude
      ..categoryId = s.categoryId
      ..isPublic = s.isPublic
      ..createdAt = s.createdAt
      ..driveFileId = s.driveFileId
      ..driveFolderId = s.driveFolderId
      ..syncStatus = s.syncStatus
      ..supabaseId = s.supabaseId
      ..isSynced = s.isSynced
      ..isDeleted = s.isDeleted
      ..media = s.media.map(_cloneMediaAsset).toList()
      ..mediaItems = s.mediaItems.map(_cloneMediaItem).toList()
      ..galleryCoverIndex = s.galleryCoverIndex
      ..voiceNotePath = s.voiceNotePath
      ..voiceNoteDurationMs = s.voiceNoteDurationMs
      ..voiceNotes = [
        for (final note in s.voiceNotes)
          VoiceNoteEmbed()
            ..path = note.path
            ..durationMs = note.durationMs,
      ]
      ..contourLatitudes = List<double>.from(s.contourLatitudes)
      ..contourLongitudes = List<double>.from(s.contourLongitudes)
      ..contourName = s.contourName;
  }

  static MediaAssetEmbed _cloneMediaAsset(MediaAssetEmbed s) {
    return MediaAssetEmbed()
      ..id = s.id
      ..milestoneId = s.milestoneId
      ..cloudFileId = s.cloudFileId
      ..thumbnailUrl = s.thumbnailUrl
      ..mediaType = s.mediaType
      ..createdAt = s.createdAt
      ..metadataJson = s.metadataJson;
  }

  static MediaItemEmbed _cloneMediaItem(MediaItemEmbed s) {
    return MediaItemEmbed()
      ..localPath = s.localPath
      ..thumbnailPath = s.thumbnailPath
      ..mediaType = s.mediaType
      ..driveFileId = s.driveFileId
      ..isSynced = s.isSynced
      ..isDeleted = s.isDeleted;
  }

  static PersonCollection _clonePerson(PersonCollection s) {
    return PersonCollection()
      ..isarId = s.isarId
      ..id = s.id
      ..name = s.name
      ..firstName = s.firstName
      ..lastName = s.lastName
      ..birthDate = s.birthDate
      ..group = s.group
      ..notes = s.notes
      ..linkedUserEmail = s.linkedUserEmail
      ..linkedUserId = s.linkedUserId
      ..faceImagePath = s.faceImagePath
      ..driveFaceFileId = s.driveFaceFileId
      ..supabaseId = s.supabaseId
      ..isSynced = s.isSynced
      ..isDeleted = s.isDeleted
      ..isMe = s.isMe;
  }

  static CategoryCollection _cloneCategory(CategoryCollection s) {
    return CategoryCollection()
      ..isarId = s.isarId
      ..id = s.id
      ..name = s.name
      ..iconName = s.iconName
      ..colorValue = s.colorValue;
  }

  static SavedLocationCollection _cloneSavedLocation(SavedLocationCollection s) {
    return SavedLocationCollection()
      ..isarId = s.isarId
      ..clientId = s.clientId
      ..name = s.name
      ..address = s.address
      ..city = s.city
      ..country = s.country
      ..latitude = s.latitude
      ..longitude = s.longitude;
  }

  static GroupCollection _cloneGroup(GroupCollection s) {
    return GroupCollection()
      ..isarId = s.isarId
      ..id = s.id
      ..name = s.name
      ..builtIn = s.builtIn;
  }

  static PersonGroupLinkCollection _cloneLink(PersonGroupLinkCollection s) {
    return PersonGroupLinkCollection()
      ..isarId = s.isarId
      ..linkKey = s.linkKey
      ..personId = s.personId
      ..groupId = s.groupId;
  }

  static RelationshipCollection _cloneRelationship(RelationshipCollection s) {
    return RelationshipCollection()
      ..isarId = s.isarId
      ..id = s.id
      ..personId = s.personId
      ..relatedPersonId = s.relatedPersonId
      ..relationshipType = s.relationshipType
      ..startDate = s.startDate
      ..endDate = s.endDate
      ..isCurrent = s.isCurrent
      ..supabaseId = s.supabaseId
      ..isSynced = s.isSynced
      ..isDeleted = s.isDeleted;
  }
}
