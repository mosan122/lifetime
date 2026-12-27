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
              'class': 'leisure',
              'type': 'park',
              'osm_type': 'relation',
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
        .timeout(const Duration(seconds: 22));

    expect(contour, isNull);
  });

  test('reverse no copia el objeto OSM más cercano', () {
    final place = milestoneLocationFromReverseJson(
      {
        'display_name': 'Calle Velázquez, Madrid, España',
        'osm_type': 'way',
        'osm_id': 999,
      },
      fallbackLat: 40.43,
      fallbackLon: -3.68,
    );
    expect(place, isNotNull);
    expect(place!.osmType, isNull);
    expect(place.osmId, isNull);
    expect(place.latitude, 40.43);
    expect(place.longitude, -3.68);
  });

  test('un edificio con polígono no sustituye al municipio', () async {
    final urls = <Uri>[];
    final client = MockClient((request) async {
      urls.add(request.url);
      if (request.url.path.endsWith('/lookup')) {
        return http.Response(
          jsonEncode([
            {
              'name': 'Parroquia de los Doce Apóstoles',
              'display_name': 'Parroquia de los Doce Apóstoles, Madrid',
              'class': 'amenity',
              'type': 'place_of_worship',
              'osm_type': 'way',
              'geojson': {
                'type': 'Polygon',
                'coordinates': [
                  [
                    [-3.681, 40.430],
                    [-3.680, 40.430],
                    [-3.680, 40.431],
                    [-3.681, 40.430],
                  ],
                ],
              },
            },
          ]),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode({
          'name': 'Madrid',
          'display_name': 'Madrid, España',
          'class': 'boundary',
          'type': 'administrative',
          'osm_type': 'relation',
          'geojson': {
            'type': 'Polygon',
            'coordinates': [
              [
                [-3.89, 40.31],
                [-3.52, 40.31],
                [-3.52, 40.64],
                [-3.89, 40.31],
              ],
            ],
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final service = PlaceAutocompleteService(httpClient: client);

    final contour = await service.fetchContour(
      latitude: 40.4305,
      longitude: -3.6805,
      osmType: 'way',
      osmId: 999,
    );

    expect(contour, isNotNull);
    expect(contour!.name, 'Madrid');
    expect(urls.any((url) => url.path.endsWith('/lookup')), isTrue);
    expect(urls.any((url) => url.path.endsWith('/reverse')), isTrue);
  });
}
