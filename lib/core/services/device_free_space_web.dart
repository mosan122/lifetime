import 'device_free_space.dart';

DeviceFreeSpace createDeviceFreeSpace() => _WebDeviceFreeSpace();

class _WebDeviceFreeSpace implements DeviceFreeSpace {
  @override
  Future<int> availableBytes(String path) async {
    throw const FreeSpaceUnavailableException(
      'La exportación ZIP no está disponible en web.',
    );
  }
}
