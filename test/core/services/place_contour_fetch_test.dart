import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lifetime/core/services/place_autocomplete_service.dart';

void main() {
  setUp(NominatimRateLimit.resetForTest);

  test('un parque se pide por su objeto OSM y no por el municipio', () async {
    final urls = <Uri>[];
    final client = MockClient((request) async {
      urls.add(request.url);
      if (request.url.path.endsWith('/lookup')) {
        return http.Response(
          jsonEncode([
            {
              'name': 'Parque de El Retiro',
              'display_name': 'Parque de El Retiro, Madrid',
              'geojson': {
                'type': 'Polygon',
                'coordinates': [
                  [
                    [-3.68, 40.41],
                    [-3.67, 40.41],
                    [-3.67, 40.42],
                    [-3.68, 40.41],
                  ],
                ],
              },
            },
          ]),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 200);
    });
    final service = PlaceAutocompleteService(httpClient: client);

    final contour = await service.fetchContour(
      latitude: 40.4153,
      longitude: -3.6845,
      osmType: 'relation',
      osmId: 12345,
    );

    expect(contour, isNotNull);
    expect(contour!.name, 'Parque de El Retiro');
    expect(contour.ring.length, greaterThanOrEqualTo(3));
    expect(urls, hasLength(1));
    expect(urls.single.path, contains('lookup'));
    expect(urls.single.queryParameters['osm_ids'], 'R12345');
  });

  test('si Nominatim no responde, el contorno vuelve antes de bloquear',
      () async {
    final client = MockClient((request) async {
      await Completer<void>().future;
      return http.Response('{}', 200);
    });
    final service = PlaceAutocompleteService(httpClient: client);

    final contour = await service
        .fetchContour(latitude: 43.3, longitude: -4.8)
        .timeout(const Duration(seconds: 10));

    expect(contour, isNull);
  });
}
