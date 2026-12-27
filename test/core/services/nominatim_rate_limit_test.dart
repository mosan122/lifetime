import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/services/place_autocomplete_service.dart';

void main() {
  setUp(NominatimRateLimit.resetForTest);

  test('dos peticiones seguidas quedan separadas al menos un segundo', () async {
    final watch = Stopwatch()..start();
    await NominatimRateLimit.acquire();
    await NominatimRateLimit.acquire();
    expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(950));
  });
}
