import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../domain/entities/milestone.dart';
import '../utils/missing_backup_files.dart';
import 'local_media_store.dart';
import 'zip_path_safety.dart';

class ZipPackedFile {
  const ZipPackedFile({
    required this.sourcePath,
    required this.zipPath,
    required this.label,
  });

  final String sourcePath;
  final String zipPath;
  final String label;
}

class ZipPackPlan {
  const ZipPackPlan({
    required this.json,
    required this.files,
    required this.missing,
    required this.payloadBytes,
  });

  final String json;
  final List<ZipPackedFile> files;
  final List<MissingBackupFile> missing;
  final int payloadBytes;
}

class BitacoraZipPaths {
  const BitacoraZipPaths();

  static bool isArchiveRelative(String path) {
    final n = path.replaceAll('\\', '/').trim();
    return n.startsWith('media/') || n.startsWith('faces/');
  }

  Future<ZipPackPlan> buildPackPlan({
    required String encodedJson,
    required List<Milestone> milestones,
    required List<Map<String, dynamic>> peopleMaps,
  }) async {
    final decoded = jsonDecode(encodedJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('El JSON de exportación no es un objeto.');
    }

    decoded.remove('face_portrait_base64');
    final files = <ZipPackedFile>[];
    final missing = <MissingBackupFile>[];
    final usedZipPaths = <String>{};
    var payload = 0;

    final milestoneMaps = decoded['milestones'];
    if (milestoneMaps is List) {
      final byId = {for (final m in milestones) m.id: m};
      for (final raw in milestoneMaps) {
        if (raw is! Map) continue;
        final map = raw.cast<String, dynamic>();
        map.remove('voice_note_base64');
        final id = (map['id'] as String?)?.trim() ?? '';
        if (id.isEmpty) continue;
        final milestone = byId[id];
        final usedNames = <String>{};

        final mediaItems = map['media_items'];
        if (mediaItems is List) {
          for (final itemRaw in mediaItems) {
            if (itemRaw is! Map) continue;
            final item = itemRaw.cast<String, dynamic>();
            final local = (item['local_path'] as String?)?.trim() ?? '';
            final thumb = (item['thumbnail_path'] as String?)?.trim() ?? '';
            if (local.isNotEmpty) {
              final packed = await _packExisting(
                sourcePath: local,
                milestoneId: id,
                usedNames: usedNames,
                usedZipPaths: usedZipPaths,
                label: 'foto/vídeo $id',
                missing: missing,
                files: files,
              );
              final zipPath = packed?.zipPath ??
                  _plannedMediaZipPath(
                    sourcePath: local,
                    milestoneId: id,
                    usedNames: usedNames,
                  );
              item['local_path'] = zipPath;
              if (packed != null) payload += packed.bytes;
              if (thumb.isEmpty || thumb == local) {
                item['thumbnail_path'] = zipPath;
              }
            }
            if (thumb.isNotEmpty && thumb != local) {
              final packed = await _packExisting(
                sourcePath: thumb,
                milestoneId: id,
                usedNames: usedNames,
                usedZipPaths: usedZipPaths,
                label: 'miniatura $id',
                missing: missing,
                files: files,
              );
              item['thumbnail_path'] = packed?.zipPath ??
                  _plannedMediaZipPath(
                    sourcePath: thumb,
                    milestoneId: id,
                    usedNames: usedNames,
                  );
              if (packed != null) payload += packed.bytes;
            }
          }
        }

        final voice = (milestone?.voiceNotePath ??
                map['voice_note_path'] as String? ??
                '')
            .trim();
        if (voice.isNotEmpty) {
          final packed = await _packExisting(
            sourcePath: voice,
            milestoneId: id,
            usedNames: usedNames,
            usedZipPaths: usedZipPaths,
            label: 'voz $id',
            missing: missing,
            files: files,
            preferredName: 'voice_note${p.extension(voice)}',
          );
          map['voice_note_path'] = packed?.zipPath ??
              _plannedMediaZipPath(
                sourcePath: voice,
                milestoneId: id,
                usedNames: usedNames,
                preferredName: 'voice_note${p.extension(voice)}',
              );
          if (packed != null) payload += packed.bytes;
        }
      }
    }

    final people = decoded['people'];
    if (people is List) {
      for (final raw in people) {
        if (raw is! Map) continue;
        final map = raw.cast<String, dynamic>();
        map.remove('face_portrait_base64');
        final id = (map['id'] as String?)?.trim() ?? '';
        final face = (map['face_image_path'] as String?)?.trim() ?? '';
        if (id.isEmpty || face.isEmpty) continue;
        final file = File(face);
        final zipPath = 'faces/${ZipPathSafety.sanitizeSegment(id)}.jpg';
        map['face_image_path'] = zipPath;
        if (!await file.exists()) {
          missing.add(MissingBackupFile(label: 'cara $id', path: face));
          continue;
        }
        if (usedZipPaths.add(zipPath)) {
          files.add(
            ZipPackedFile(sourcePath: face, zipPath: zipPath, label: 'cara $id'),
          );
          payload += await file.length();
        }
      }
    } else {
      for (final person in peopleMaps) {
        final id = (person['id'] as String?)?.trim() ?? '';
        final face = (person['face_image_path'] as String?)?.trim() ?? '';
        if (id.isEmpty || face.isEmpty) continue;
        if (!await File(face).exists()) {
          missing.add(MissingBackupFile(label: 'cara $id', path: face));
        }
      }
    }

    decoded['archive'] = 'zip';
    final json = const JsonEncoder.withIndent('  ').convert(decoded);
    payload += utf8.encode(json).length;
    return ZipPackPlan(
      json: json,
      files: files,
      missing: missing,
      payloadBytes: payload,
    );
  }

  Future<List<MissingBackupFile>> collectMissingFromJson(String json) async {
    final decoded = jsonDecode(json);
    if (decoded is! Map) return const [];
    final missing = <MissingBackupFile>[];

    final milestones = decoded['milestones'];
    if (milestones is List) {
      for (final raw in milestones) {
        if (raw is! Map) continue;
        final map = Map<String, dynamic>.from(raw);
        final id = (map['id'] as String?)?.trim() ?? '';
        final mediaItems = map['media_items'];
        if (mediaItems is List) {
          for (final itemRaw in mediaItems) {
            if (itemRaw is! Map) continue;
            final item = Map<String, dynamic>.from(itemRaw);
            final local = (item['local_path'] as String?)?.trim() ?? '';
            final thumb = (item['thumbnail_path'] as String?)?.trim() ?? '';
            if (local.isNotEmpty && !await File(local).exists()) {
              missing.add(
                MissingBackupFile(label: 'foto/vídeo $id', path: local),
              );
            }
            if (thumb.isNotEmpty &&
                thumb != local &&
                !await File(thumb).exists()) {
              missing.add(
                MissingBackupFile(label: 'miniatura $id', path: thumb),
              );
            }
          }
        }
        final voice = (map['voice_note_path'] as String?)?.trim() ?? '';
        final voiceEmbedded = map['voice_note_base64'];
        final hasVoiceBytes =
            voiceEmbedded is String && voiceEmbedded.trim().isNotEmpty;
        if (voice.isNotEmpty && !hasVoiceBytes && !await File(voice).exists()) {
          missing.add(MissingBackupFile(label: 'voz $id', path: voice));
        }
      }
    }

    final people = decoded['people'];
    if (people is List) {
      for (final raw in people) {
        if (raw is! Map) continue;
        final map = Map<String, dynamic>.from(raw);
        final id = (map['id'] as String?)?.trim() ?? '';
        final face = (map['face_image_path'] as String?)?.trim() ?? '';
        final embedded = map['face_portrait_base64'];
        final hasFaceBytes = embedded is String && embedded.trim().isNotEmpty;
        if (face.isNotEmpty && !hasFaceBytes && !await File(face).exists()) {
          missing.add(MissingBackupFile(label: 'cara $id', path: face));
        }
      }
    }
    return missing;
  }

  Future<({String json, List<MissingBackupFile> missing})> restoreExtractedZip({
    required String extractedDir,
    required String json,
    required LocalMediaStore mediaStore,
    required String facesDir,
    required FileJournal journal,
  }) async {
    final decoded = jsonDecode(json);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('El JSON del ZIP no es un objeto.');
    }
    final missing = <MissingBackupFile>[];

    final milestones = decoded['milestones'];
    if (milestones is List) {
      for (final raw in milestones) {
        if (raw is! Map) continue;
        final map = raw.cast<String, dynamic>();
        final id = (map['id'] as String?)?.trim() ?? '';
        if (id.isEmpty) continue;
        final eventDate = _parseDate(map['event_date'] as String?);
        final folder = await mediaStore.ensureMilestoneFolder(
          date: eventDate,
          milestoneId: id,
        );
        if (folder == null) {
          throw const FileSystemException(
            'No se pudo crear la carpeta de medios del hito.',
          );
        }

        Future<String?> restoreRelative(String relative, String label) async {
          final normalized = relative.replaceAll('\\', '/').trim();
          if (!isArchiveRelative(normalized)) return relative;
          final source = ZipPathSafety.resolveInside(extractedDir, normalized);
          if (source == null) {
            throw ZipSlipRestoreException(normalized);
          }
          final dest = p.join(folder, p.basename(normalized));
          final copied = await journal.copyIntoPlace(source, dest);
          if (!copied) {
            missing.add(MissingBackupFile(label: label, path: normalized));
            return dest;
          }
          return dest;
        }

        final mediaItems = map['media_items'];
        if (mediaItems is List) {
          for (final itemRaw in mediaItems) {
            if (itemRaw is! Map) continue;
            final item = itemRaw.cast<String, dynamic>();
            final local = (item['local_path'] as String?)?.trim() ?? '';
            final thumb = (item['thumbnail_path'] as String?)?.trim() ?? '';
            if (local.isNotEmpty) {
              final restored =
                  await restoreRelative(local, 'foto/vídeo $id');
              if (restored != null) item['local_path'] = restored;
              if (thumb.isEmpty || thumb == local) {
                item['thumbnail_path'] = restored ?? local;
              }
            }
            if (thumb.isNotEmpty && thumb != local) {
              final restored = await restoreRelative(thumb, 'miniatura $id');
              if (restored != null) item['thumbnail_path'] = restored;
            }
          }
        }

        final voice = (map['voice_note_path'] as String?)?.trim() ?? '';
        if (voice.isNotEmpty) {
          final restored = await restoreRelative(voice, 'voz $id');
          if (restored != null) map['voice_note_path'] = restored;
        }
      }
    }

    final people = decoded['people'];
    if (people is List) {
      final faces = Directory(facesDir);
      if (!await faces.exists()) {
        await faces.create(recursive: true);
      }
      for (final raw in people) {
        if (raw is! Map) continue;
        final map = raw.cast<String, dynamic>();
        final id = (map['id'] as String?)?.trim() ?? '';
        final face = (map['face_image_path'] as String?)?.trim() ?? '';
        if (id.isEmpty || face.isEmpty) continue;
        if (!isArchiveRelative(face)) continue;
        final source = ZipPathSafety.resolveInside(extractedDir, face);
        if (source == null) throw ZipSlipRestoreException(face);
        final dest = p.join(
          facesDir,
          '${ZipPathSafety.sanitizeSegment(id)}.jpg',
        );
        final copied = await journal.copyIntoPlace(source, dest);
        if (!copied) {
          missing.add(MissingBackupFile(label: 'cara $id', path: face));
        }
        map['face_image_path'] = dest;
      }
    }

    return (
      json: const JsonEncoder.withIndent('  ').convert(decoded),
      missing: missing,
    );
  }

  String _plannedMediaZipPath({
    required String sourcePath,
    required String milestoneId,
    required Set<String> usedNames,
    String? preferredName,
  }) {
    var name = preferredName?.trim().isNotEmpty == true
        ? preferredName!.trim()
        : p.basename(sourcePath);
    name = ZipPathSafety.sanitizeSegment(name);
    if (name.isEmpty) name = 'archivo';
    var unique = name;
    var i = 1;
    while (!usedNames.add(unique)) {
      unique = '${p.basenameWithoutExtension(name)}_$i${p.extension(name)}';
      i++;
    }
    return 'media/${ZipPathSafety.sanitizeSegment(milestoneId)}/$unique';
  }

  Future<({ZipPackedFile file, String zipPath, int bytes})?> _packExisting({
    required String sourcePath,
    required String milestoneId,
    required Set<String> usedNames,
    required Set<String> usedZipPaths,
    required String label,
    required List<MissingBackupFile> missing,
    required List<ZipPackedFile> files,
    String? preferredName,
  }) async {
    final file = File(sourcePath);
    if (!await file.exists()) {
      missing.add(MissingBackupFile(label: label, path: sourcePath));
      return null;
    }
    var name = preferredName?.trim().isNotEmpty == true
        ? preferredName!.trim()
        : p.basename(sourcePath);
    name = ZipPathSafety.sanitizeSegment(name);
    if (name.isEmpty) name = 'archivo';
    var unique = name;
    var i = 1;
    while (!usedNames.add(unique)) {
      unique = '${p.basenameWithoutExtension(name)}_$i${p.extension(name)}';
      i++;
    }
    final zipPath =
        'media/${ZipPathSafety.sanitizeSegment(milestoneId)}/$unique';
    if (usedZipPaths.add(zipPath)) {
      files.add(
        ZipPackedFile(sourcePath: sourcePath, zipPath: zipPath, label: label),
      );
    }
    return (
      file: ZipPackedFile(sourcePath: sourcePath, zipPath: zipPath, label: label),
      zipPath: zipPath,
      bytes: await file.length(),
    );
  }

  static DateTime _parseDate(String? raw) {
    final v = (raw ?? '').trim();
    final parts = v.split('-');
    if (parts.length == 3) {
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final d = int.tryParse(parts[2]);
      if (y != null && m != null && d != null) {
        return DateTime(y, m, d);
      }
    }
    return DateTime.tryParse(v) ?? DateTime.now();
  }
}

class ZipSlipRestoreException implements Exception {
  const ZipSlipRestoreException(this.path);
  final String path;

  @override
  String toString() => 'Ruta no segura en el ZIP: $path';
}

/// Copia archivos y permite deshacer si la importación falla.
class FileJournal {
  FileJournal(this.backupDir);

  final String backupDir;
  final List<String> _created = [];
  final Map<String, String> _overwritten = {};

  Future<bool> copyIntoPlace(String sourcePath, String destPath) async {
    final source = File(sourcePath);
    if (!await source.exists()) return false;

    final dest = File(destPath);
    await dest.parent.create(recursive: true);
    if (await dest.exists()) {
      final backup = p.join(
        backupDir,
        '${_overwritten.length}_${p.basename(destPath)}',
      );
      await Directory(backupDir).create(recursive: true);
      await dest.copy(backup);
      _overwritten[destPath] = backup;
    } else {
      _created.add(destPath);
    }

    await _copyStreaming(source, dest);
    return true;
  }

  Future<void> rollback() async {
    for (final path in _created.reversed) {
      try {
        final file = File(path);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
    for (final entry in _overwritten.entries) {
      try {
        final backup = File(entry.value);
        if (await backup.exists()) {
          await backup.copy(entry.key);
        }
      } catch (_) {}
    }
  }

  Future<void> discardBackups() async {
    try {
      final dir = Directory(backupDir);
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  static Future<void> _copyStreaming(File source, File dest) async {
    final input = source.openRead();
    final output = dest.openWrite();
    try {
      await input.pipe(output);
    } catch (_) {
      await output.close();
      rethrow;
    }
  }
}
