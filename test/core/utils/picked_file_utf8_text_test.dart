import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/utils/picked_file_utf8_text.dart';

base class _FakePlatformFile extends PlatformFile {
  _FakePlatformFile({
    required this.name,
    this.filePath,
    this.bytes,
  });

  @override
  final String name;
  final String? filePath;
  final Uint8List? bytes;

  @override
  Uri get uri =>
      filePath != null ? Uri.file(filePath!) : Uri.parse('memory://$name');

  @override
  XFile get xFile => XFile(filePath ?? name);

  @override
  int? lengthSync() => bytes?.length;

  @override
  Future<int?> length() async =>
      bytes?.length ?? (filePath == null ? null : File(filePath!).lengthSync());

  @override
  Future<Uint8List> readAsBytes() async {
    if (bytes != null) return bytes!;
    if (filePath == null) return Uint8List(0);
    return File(filePath!).readAsBytes();
  }

  @override
  Stream<Uint8List> readAsByteStream() async* {
    yield await readAsBytes();
  }
}

void main() {
  test('lee desde path cuando bytes es null (Android file_picker)', () async {
    final dir = await Directory.systemTemp.createTemp('lifetime_import_');
    addTearDown(() => dir.deleteSync(recursive: true));

    final file = File('${dir.path}/backup.json');
    await file.writeAsString(
      jsonEncode({
        'app': 'LifeTime',
        'milestones': [
          {'id': 'ms-1', 'title': 'Test'},
        ],
      }),
      encoding: utf8,
    );

    final text = await readPickedFileAsUtf8Text(
      _FakePlatformFile(name: 'backup.json', filePath: file.path),
    );

    expect(text, isNotNull);
    expect(text, contains('"milestones"'));
  });

  test('prefiere bytes inline cuando están disponibles', () async {
    const payload = '{"milestones":[]}';
    final text = await readPickedFileAsUtf8Text(
      _FakePlatformFile(
        name: 'x.json',
        bytes: utf8.encode(payload),
      ),
    );
    expect(text, payload);
  });
}
