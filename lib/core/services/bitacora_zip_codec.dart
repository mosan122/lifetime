import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;

import 'zip_path_safety.dart';

class ZipSlipException implements Exception {
  const ZipSlipException(this.entryName);
  final String entryName;

  @override
  String toString() => 'Ruta no segura en el ZIP: $entryName';
}

class BitacoraZipEntry {
  const BitacoraZipEntry({
    required this.name,
    required this.uncompressedSize,
    required this.isDirectory,
  });

  final String name;
  final int uncompressedSize;
  final bool isDirectory;
}

class BitacoraZipInspection {
  const BitacoraZipInspection({
    required this.entries,
    required this.uncompressedBytes,
    required this.hasBitacoraJson,
  });

  final List<BitacoraZipEntry> entries;
  final int uncompressedBytes;
  final bool hasBitacoraJson;
}

class ZipSourceFile {
  const ZipSourceFile({required this.sourcePath, required this.zipPath});

  final String sourcePath;
  final String zipPath;
}

/// Lectura y escritura de ZIP en streaming, sin cargar el archivo entero.
class BitacoraZipCodec {
  const BitacoraZipCodec();

  static const jsonEntryName = 'bitacora.json';

  Future<BitacoraZipInspection> inspect(String zipPath) async {
    final input = InputFileStream(zipPath);
    try {
      final archive = ZipDecoder().decodeStream(input);
      final entries = <BitacoraZipEntry>[];
      var uncompressed = 0;
      var hasJson = false;
      for (final file in archive) {
        final name = file.name;
        if (!ZipPathSafety.isSafeEntryName(name)) {
          throw ZipSlipException(name);
        }
        if (file.isSymbolicLink) {
          throw ZipSlipException(name);
        }
        final isDir = file.isDirectory || name.endsWith('/');
        entries.add(
          BitacoraZipEntry(
            name: name.replaceAll('\\', '/'),
            uncompressedSize: isDir ? 0 : file.size,
            isDirectory: isDir,
          ),
        );
        if (!isDir) uncompressed += file.size;
        final normalized = name.replaceAll('\\', '/');
        if (normalized == jsonEntryName) hasJson = true;
      }
      return BitacoraZipInspection(
        entries: entries,
        uncompressedBytes: uncompressed,
        hasBitacoraJson: hasJson,
      );
    } finally {
      await input.close();
    }
  }

  Future<void> writeZip({
    required String zipPath,
    required String jsonPath,
    required List<ZipSourceFile> files,
  }) async {
    final encoder = ZipFileEncoder();
    encoder.create(zipPath);
    try {
      await encoder.addFile(File(jsonPath), jsonEntryName);
      for (final file in files) {
        if (!ZipPathSafety.isSafeEntryName(file.zipPath)) {
          throw ZipSlipException(file.zipPath);
        }
        await encoder.addFile(File(file.sourcePath), file.zipPath);
      }
    } catch (_) {
      try {
        await encoder.close();
      } catch (_) {}
      final partial = File(zipPath);
      if (await partial.exists()) {
        await partial.delete();
      }
      rethrow;
    }
    await encoder.close();
  }

  /// Extrae a [outputDir]. Falla si alguna ruta no es segura.
  Future<void> extractTo(String zipPath, String outputDir) async {
    final destRoot = Directory(outputDir);
    if (!await destRoot.exists()) {
      await destRoot.create(recursive: true);
    }

    final input = InputFileStream(zipPath);
    try {
      final archive = ZipDecoder().decodeStream(input);
      for (final file in archive) {
        final resolved = ZipPathSafety.resolveInside(outputDir, file.name);
        if (resolved == null || file.isSymbolicLink) {
          throw ZipSlipException(file.name);
        }
        if (file.isDirectory || file.name.endsWith('/')) {
          await Directory(resolved).create(recursive: true);
          continue;
        }
        await Directory(p.dirname(resolved)).create(recursive: true);
        final output = OutputFileStream(resolved);
        try {
          file.writeContent(output, freeMemory: true);
        } finally {
          await output.close();
        }
      }
    } finally {
      await input.close();
    }
  }

  Future<String> readJsonFromExtracted(String extractedDir) async {
    final jsonFile = File(p.join(extractedDir, jsonEntryName));
    if (!await jsonFile.exists()) {
      throw const FormatException('El ZIP no contiene bitacora.json.');
    }
    return jsonFile.readAsString(encoding: utf8);
  }

  /// Lee solo `bitacora.json` del ZIP, sin extraer el resto.
  Future<String> readBitacoraJson(String zipPath) async {
    final input = InputFileStream(zipPath);
    try {
      final archive = ZipDecoder().decodeStream(input);
      for (final file in archive) {
        if (!ZipPathSafety.isSafeEntryName(file.name) || file.isSymbolicLink) {
          throw ZipSlipException(file.name);
        }
        final normalized = file.name.replaceAll('\\', '/');
        if (normalized != jsonEntryName) continue;
        final bytes = file.readBytes();
        if (bytes == null || bytes.isEmpty) {
          throw const FormatException('bitacora.json está vacío.');
        }
        return utf8.decode(bytes);
      }
      throw const FormatException('El ZIP no contiene bitacora.json.');
    } finally {
      await input.close();
    }
  }
}
