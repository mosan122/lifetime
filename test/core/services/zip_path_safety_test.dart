import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/services/zip_path_safety.dart';

void main() {
  test('acepta rutas relativas internas', () {
    expect(ZipPathSafety.isSafeEntryName('bitacora.json'), isTrue);
    expect(ZipPathSafety.isSafeEntryName('media/ms-1/foto.jpg'), isTrue);
    expect(ZipPathSafety.isSafeEntryName('faces/p1.jpg'), isTrue);
  });

  test('rechaza zip slip y rutas absolutas', () {
    expect(ZipPathSafety.isSafeEntryName('../secret.txt'), isFalse);
    expect(ZipPathSafety.isSafeEntryName('media/../../etc/passwd'), isFalse);
    expect(ZipPathSafety.isSafeEntryName('/tmp/abs.txt'), isFalse);
    expect(ZipPathSafety.isSafeEntryName(r'C:\Windows\notepad.exe'), isFalse);
    expect(ZipPathSafety.resolveInside('/tmp/out', '../escape.txt'), isNull);
    expect(
      ZipPathSafety.resolveInside('/tmp/out', 'media/ms-1/a.jpg'),
      '/tmp/out/media/ms-1/a.jpg',
    );
  });
}
