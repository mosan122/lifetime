import 'package:path/path.dart' as p;

/// Rechaza rutas de ZIP que puedan salir del directorio de destino (zip slip).
abstract final class ZipPathSafety {
  static bool isSafeEntryName(String raw) {
    final name = raw.trim();
    if (name.isEmpty) return false;
    if (name.contains('\x00')) return false;

    final normalized = name.replaceAll('\\', '/');
    if (normalized.startsWith('/') || normalized.startsWith('//')) return false;
    if (RegExp(r'^[a-zA-Z]:').hasMatch(normalized)) return false;

    final parts = normalized.split('/');
    for (final part in parts) {
      if (part == '..') return false;
    }
    return true;
  }

  /// Ruta absoluta resuelta dentro de [outputDir], o null si no es segura.
  static String? resolveInside(String outputDir, String entryName) {
    if (!isSafeEntryName(entryName)) return null;
    final normalized = entryName.replaceAll('\\', '/');
    final joined = p.normalize(p.join(outputDir, normalized));
    final root = p.normalize(outputDir);
    if (joined == root) return joined;
    final prefix = root.endsWith(p.separator) ? root : '$root${p.separator}';
    if (!joined.startsWith(prefix)) return null;
    return joined;
  }

  static String sanitizeSegment(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '_';
    return trimmed.replaceAll(RegExp(r'[\\/]+'), '_').replaceAll('..', '_');
  }
}
