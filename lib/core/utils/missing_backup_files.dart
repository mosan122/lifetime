class MissingBackupFile {
  const MissingBackupFile({required this.label, required this.path});

  final String label;
  final String path;

  @override
  bool operator ==(Object other) =>
      other is MissingBackupFile && other.label == label && other.path == path;

  @override
  int get hashCode => Object.hash(label, path);

  @override
  String toString() => '$label: $path';
}

String missingBackupFilesMessage(
  List<MissingBackupFile> missing, {
  required String action,
}) {
  if (missing.isEmpty) return '';
  final buf = StringBuffer()
    ..writeln(
      'Faltan ${missing.length} archivo${missing.length == 1 ? '' : 's'} al $action:',
    );
  for (final item in missing) {
    buf.writeln('• ${item.label}: ${item.path}');
  }
  return buf.toString().trimRight();
}
