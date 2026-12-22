import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

/// Lee texto UTF-8 de un archivo elegido con [FilePicker].
///
/// En Android el plugin suele dejar el fichero en caché con [PlatformFile.path].
/// Si no hay ruta local, se leen los bytes con [PlatformFile.readAsBytes].
Future<String?> readPickedFileAsUtf8Text(PlatformFile file) async {
  final path = file.path?.trim();
  if (!kIsWeb && path != null && path.isNotEmpty) {
    final ioFile = File(path);
    if (await ioFile.exists()) {
      return ioFile.readAsString(encoding: utf8);
    }
  }

  try {
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return null;
    return utf8.decode(bytes);
  } on FormatException {
    rethrow;
  } catch (_) {
    return null;
  }
}
