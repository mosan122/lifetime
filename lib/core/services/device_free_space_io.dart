import 'dart:io';

import 'package:flutter/services.dart';

import 'device_free_space.dart';

DeviceFreeSpace createDeviceFreeSpace() => DeviceFreeSpaceImpl();

class DeviceFreeSpaceImpl implements DeviceFreeSpace {
  static const _channel = MethodChannel('lifetime/storage');

  @override
  Future<int> availableBytes(String path) async {
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        final value = await _channel.invokeMethod<dynamic>(
          'availableBytes',
          {'path': path},
        );
        if (value is int) return value;
        if (value is num) return value.toInt();
      } on PlatformException catch (e) {
        throw FreeSpaceUnavailableException(
          e.message ?? 'No se pudo comprobar el espacio libre.',
        );
      }
      throw const FreeSpaceUnavailableException(
        'No se pudo comprobar el espacio libre.',
      );
    }

    return _linuxAvailableBytes(path);
  }

  Future<int> _linuxAvailableBytes(String path) async {
    var target = path;
    final entity = FileSystemEntity.typeSync(path);
    if (entity == FileSystemEntityType.notFound) {
      target = File(path).parent.path;
    }
    final result = await Process.run(
      'df',
      ['-B1', '--output=avail', target],
    );
    if (result.exitCode != 0) {
      throw FreeSpaceUnavailableException(
        'No se pudo comprobar el espacio libre: ${result.stderr}',
      );
    }
    final lines = (result.stdout as String)
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.length < 2) {
      throw const FreeSpaceUnavailableException(
        'No se pudo comprobar el espacio libre.',
      );
    }
    final parsed = int.tryParse(lines.last);
    if (parsed == null) {
      throw const FreeSpaceUnavailableException(
        'No se pudo comprobar el espacio libre.',
      );
    }
    return parsed;
  }
}
