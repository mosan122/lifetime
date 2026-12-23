/// Espacio libre en el volumen de [path], en bytes.
abstract class DeviceFreeSpace {
  Future<int> availableBytes(String path);
}

class InsufficientSpaceException implements Exception {
  const InsufficientSpaceException(this.message);
  final String message;

  @override
  String toString() => message;
}

class FreeSpaceUnavailableException implements Exception {
  const FreeSpaceUnavailableException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Margen extra para metadatos del ZIP y ficheros temporales.
int zipSpaceNeeded(int payloadBytes) {
  final overhead = 64 * 1024 + (payloadBytes * 0.05).ceil();
  return payloadBytes + overhead;
}

Future<void> ensureFreeSpace({
  required DeviceFreeSpace freeSpace,
  required String path,
  required int neededBytes,
  required String actionLabel,
}) async {
  final available = await freeSpace.availableBytes(path);
  if (available < neededBytes) {
    throw InsufficientSpaceException(
      'No hay espacio libre suficiente para $actionLabel. '
      'Hacen falta ${_formatBytes(neededBytes)} y hay ${_formatBytes(available)}.',
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
}
