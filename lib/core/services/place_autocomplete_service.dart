import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:osm_nominatim/osm_nominatim.dart';

import '../../domain/entities/milestone_contour.dart';
import '../models/milestone_location_data.dart';
import '../utils/contour_simplify.dart';
import 'osm_identity.dart';

/// Espacia las peticiones a Nominatim: como máximo una por segundo en toda la app.
class NominatimRateLimit {
  NominatimRateLimit._();

  static Future<void> _tail = Future<void>.value();
  static DateTime? _lastStarted;

  static Future<void> acquire() {
    final previous = _tail;
    final gate = previous.then((_) => _waitTurn());
    _tail = gate.catchError((_) {});
    return gate;
  }

  static Future<void> _waitTurn() async {
    final last = _lastStarted;
    if (last != null) {
      final elapsed = DateTime.now().difference(last);
      const gap = Duration(seconds: 1);
      if (elapsed < gap) {
        await Future<void>.delayed(gap - elapsed);
      }
    }
    _lastStarted = DateTime.now();
  }

  /// Solo tests: deja el limitador como al arrancar.
  static void resetForTest() {
    _tail = Future<void>.value();
    _lastStarted = null;
  }
}

/// Lee un resultado Nominatim y conserva el tipo y el id OSM si vienen.
MilestoneLocationData? milestoneLocationFromNominatimJson(
  Map<String, dynamic> json, {
  required double fallbackLat,
  required double fallbackLon,
}) {
  final name = (json['display_name'] as String?)?.trim();
  if (name == null || name.isEmpty) return null;
  final addr = json['address'];
  final Map<dynamic, dynamic> addrMap =
      addr is Map ? addr : const <dynamic, dynamic>{};
  String? addrStr(String key) {
    final v = addrMap[key];
    return v is String ? v : null;
  }

  final city = addrStr('city') ??
      addrStr('town') ??
      addrStr('village') ??
      addrStr('municipality') ??
      addrStr('county') ??
      addrStr('state');
  final country = addrStr('country');
  final osmType = json['osm_type']?.toString().trim();
  return MilestoneLocationData(
    name: name,
    city: (city?.trim().isEmpty ?? true) ? null : city?.trim(),
    country: (country?.trim().isEmpty ?? true) ? null : country?.trim(),
    latitude: fallbackLat,
    longitude: fallbackLon,
    osmType: (osmType == null || osmType.isEmpty) ? null : osmType,
    osmId: _osmIdFromJson(json['osm_id']),
  );
}

/// Reverse de un punto: el objeto OSM más cercano no es el lugar elegido.
MilestoneLocationData? milestoneLocationFromReverseJson(
  Map<String, dynamic> json, {
  required double fallbackLat,
  required double fallbackLon,
}) {
  final place = milestoneLocationFromNominatimJson(
    json,
    fallbackLat: fallbackLat,
    fallbackLon: fallbackLon,
  );
  if (place == null) return null;
  return MilestoneLocationData(
    name: place.name,
    city: place.city,
    country: place.country,
    latitude: place.latitude,
    longitude: place.longitude,
  );
}

int? _osmIdFromJson(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim());
  return null;
}

class PlaceAutocompleteService {
  final Nominatim _nominatim;
  final http.Client _http;

  PlaceAutocompleteService({
    Nominatim? nominatim,
    http.Client? httpClient,
  })  : _nominatim = nominatim ??
            Nominatim(
              userAgent: kLifeTimeOsmUserAgent,
            ),
        _http = httpClient ?? http.Client();

  Future<List<MilestoneLocationData>> search(String query) async {
    final q = query.trim();
    if (q.length < 3) return const [];

    await NominatimRateLimit.acquire();
    final results = await _nominatim.searchByName(
      query: q,
      limit: 6,
      addressDetails: true,
      language: 'es',
    );

    return results.map((p) {
      final addr = p.address;
      final Map<dynamic, dynamic> addrMap = addr ?? const <dynamic, dynamic>{};
      String? addrStr(String key) {
        final v = addrMap[key];
        return v is String ? v : null;
      }

      final city = addr == null
          ? null
          : (addrStr('city') ??
              addrStr('town') ??
              addrStr('village') ??
              addrStr('municipality') ??
              addrStr('county') ??
              addrStr('state'));
      final country = addr == null ? null : addrStr('country');

      double? lat;
      double? lon;
      try {
        lat = p.lat;
        lon = p.lon;
      } catch (_) {
        // ignore parsing failures; keep nulls
      }

      final name = p.displayName.trim();
      return MilestoneLocationData(
        name: name.isEmpty ? q : name,
        city: (city?.trim().isEmpty ?? true) ? null : city?.trim(),
        country: (country?.trim().isEmpty ?? true) ? null : country?.trim(),
        latitude: lat,
        longitude: lon,
        osmType: p.osmType,
        osmId: p.osmId,
      );
    }).toList();
  }

  Future<MilestoneLocationData?> reverse({
    required double latitude,
    required double longitude,
  }) async {
    try {
      await NominatimRateLimit.acquire();
      final p = await _nominatim.reverseSearch(
        lat: latitude,
        lon: longitude,
        addressDetails: true,
        language: 'es',
      );
      final place =
          _placeToLocation(p, fallbackLat: latitude, fallbackLon: longitude);
      if (place == null) return null;
      return MilestoneLocationData(
        name: place.name,
        city: place.city,
        country: place.country,
        latitude: place.latitude,
        longitude: place.longitude,
      );
    } on FormatException {
      // Some responses (rate limit / forbidden / captive portal) are HTML/XML.
      return _reverseViaHttp(latitude: latitude, longitude: longitude);
    } catch (_) {
      // Best-effort fallback: try direct call.
      return _reverseViaHttp(latitude: latitude, longitude: longitude);
    }
  }

  Future<MilestoneLocationData?> _reverseViaHttp({
    required double latitude,
    required double longitude,
  }) async {
    final uri = Uri.https(
      'nominatim.openstreetmap.org',
      '/reverse',
      <String, String>{
        'format': 'jsonv2',
        'lat': latitude.toString(),
        'lon': longitude.toString(),
        'addressdetails': '1',
        'accept-language': 'es',
      },
    );
    await NominatimRateLimit.acquire();
    final resp = await _http.get(
      uri,
      headers: const {
        'Accept': 'application/json',
        'User-Agent': kLifeTimeOsmUserAgent,
      },
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) return null;
    final body = resp.body;
    if (body.trimLeft().startsWith('<')) return null;
    final data = jsonDecode(body);
    if (data is! Map<String, dynamic>) return null;
    if (data['error'] != null) return null;
    return milestoneLocationFromReverseJson(
      data,
      fallbackLat: latitude,
      fallbackLon: longitude,
    );
  }

  MilestoneLocationData? _placeToLocation(
    Place p, {
    required double fallbackLat,
    required double fallbackLon,
  }) {
    final addr = p.address;
    final Map<dynamic, dynamic> addrMap = addr ?? const <dynamic, dynamic>{};
    String? addrStr(String key) {
      final v = addrMap[key];
      return v is String ? v : null;
    }

    final city = addr == null
        ? null
        : (addrStr('city') ??
            addrStr('town') ??
            addrStr('village') ??
            addrStr('municipality') ??
            addrStr('county') ??
            addrStr('state'));
    final country = addr == null ? null : addrStr('country');

    final name = (p.displayName).trim();
    if (name.isEmpty) return null;
    return MilestoneLocationData(
      name: name,
      city: (city?.trim().isEmpty ?? true) ? null : city?.trim(),
      country: (country?.trim().isEmpty ?? true) ? null : country?.trim(),
      latitude: fallbackLat,
      longitude: fallbackLon,
      osmType: p.osmType,
      osmId: p.osmId,
    );
  }

  /// Contorno del municipio, o de la zona si el punto ya es un área.
  /// Null si no hay polígono o falla la red. No lanza.
  Future<MilestoneContour?> fetchContour({
    required double latitude,
    required double longitude,
    String? osmType,
    int? osmId,
  }) async {
    try {
      return await _fetchContourBody(
        latitude: latitude,
        longitude: longitude,
        osmType: osmType,
        osmId: osmId,
      ).timeout(const Duration(seconds: 20));
    } catch (_) {
      return null;
    }
  }

  Future<MilestoneContour?> _fetchContourBody({
    required double latitude,
    required double longitude,
    String? osmType,
    int? osmId,
  }) async {
    final lookupId = _lookupOsmId(osmType, osmId);
    if (lookupId != null) {
      final looked = await _lookupContour(lookupId);
      if (looked != null) return looked;
    }
    final local = await _reverseContour(
      latitude: latitude,
      longitude: longitude,
      zoom: 16,
    );
    if (local != null && _looksLikeOwnArea(local.raw)) {
      return local.contour;
    }
    final municipal = await _reverseContour(
      latitude: latitude,
      longitude: longitude,
      zoom: 10,
    );
    if (municipal != null) return municipal.contour;
    // Nominatim respondió sin polígono: se guarda vacío para no repetir.
    return const MilestoneContour(name: '', ring: []);
  }

  String? _lookupOsmId(String? osmType, int? osmId) {
    if (osmId == null || osmId <= 0) return null;
    final raw = (osmType ?? '').trim().toLowerCase();
    final prefix = switch (raw) {
      'r' || 'relation' => 'R',
      'w' || 'way' => 'W',
      'n' || 'node' => 'N',
      _ => '',
    };
    if (prefix.isEmpty) return null;
    return '$prefix$osmId';
  }

  Future<MilestoneContour?> _lookupContour(String osmIds) async {
    final uri = Uri.https(
      'nominatim.openstreetmap.org',
      '/lookup',
      <String, String>{
        'osm_ids': osmIds,
        'format': 'json',
        'polygon_geojson': '1',
        'accept-language': 'es',
      },
    );
    await NominatimRateLimit.acquire();
    final resp = await _http.get(
      uri,
      headers: const {
        'Accept': 'application/json',
        'User-Agent': kLifeTimeOsmUserAgent,
      },
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) return null;
    final decoded = jsonDecode(resp.body);
    if (decoded is! List || decoded.isEmpty) return null;
    final first = decoded.first;
    if (first is! Map<String, dynamic>) return null;
    final ring = _ringFromGeoJson(first['geojson']);
    if (ring.length < 3) return null;
    if (!_looksLikeOwnArea(first)) return null;
    final name = (first['name'] as String?)?.trim();
    final display = (first['display_name'] as String?)?.trim();
    return MilestoneContour(
      name: (name != null && name.isNotEmpty)
          ? name
          : (display == null || display.isEmpty ? null : display),
      ring: simplifyContourRing(ring),
    );
  }

  Future<({MilestoneContour contour, Map<String, dynamic> raw})?>
      _reverseContour({
    required double latitude,
    required double longitude,
    required int zoom,
  }) async {
    final uri = Uri.https(
      'nominatim.openstreetmap.org',
      '/reverse',
      <String, String>{
        'format': 'jsonv2',
        'lat': latitude.toString(),
        'lon': longitude.toString(),
        'polygon_geojson': '1',
        'zoom': '$zoom',
        'addressdetails': '1',
        'accept-language': 'es',
      },
    );
    await NominatimRateLimit.acquire();
    final resp = await _http.get(
      uri,
      headers: const {
        'Accept': 'application/json',
        'User-Agent': kLifeTimeOsmUserAgent,
      },
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw StateError('Nominatim ${resp.statusCode}');
    }
    if (resp.body.trimLeft().startsWith('<')) {
      throw StateError('Nominatim HTML');
    }
    final decoded = jsonDecode(resp.body);
    if (decoded is! Map<String, dynamic>) return null;
    if (decoded['error'] != null) return null;
    final ring = _ringFromGeoJson(decoded['geojson']);
    if (ring.length < 3) return null;
    final name = (decoded['name'] as String?)?.trim();
    final display = (decoded['display_name'] as String?)?.trim();
    return (
      contour: MilestoneContour(
        name: (name != null && name.isNotEmpty)
            ? name
            : (display == null || display.isEmpty ? null : display),
        ring: simplifyContourRing(ring),
      ),
      raw: decoded,
    );
  }

  bool _looksLikeOwnArea(Map<String, dynamic> raw) {
    final category = '${raw['category'] ?? raw['class'] ?? ''}'.toLowerCase();
    final type = '${raw['type'] ?? ''}'.toLowerCase();
    final osmType = '${raw['osm_type'] ?? ''}'.toLowerCase();
    const areaCategories = {
      'boundary',
      'leisure',
      'landuse',
      'natural',
      'place',
    };
    if (category == 'boundary' || type == 'administrative') return true;
    if (areaCategories.contains(category) &&
        (osmType == 'relation' || osmType == 'way')) {
      return type != 'city' && type != 'town' && type != 'village';
    }
    return false;
  }

  List<ContourPoint> _ringFromGeoJson(Object? raw) {
    if (raw is! Map) return const [];
    final type = '${raw['type'] ?? ''}';
    final coords = raw['coordinates'];
    if (type == 'Polygon') return _outerRing(coords);
    if (type == 'MultiPolygon' && coords is List) {
      var best = <ContourPoint>[];
      for (final polygon in coords) {
        final ring = _outerRing(polygon);
        if (ring.length > best.length) best = ring;
      }
      return best;
    }
    return const [];
  }

  List<ContourPoint> _outerRing(Object? polygonCoords) {
    if (polygonCoords is! List || polygonCoords.isEmpty) return const [];
    final outer = polygonCoords.first;
    if (outer is! List) return const [];
    final ring = <ContourPoint>[];
    for (final point in outer) {
      if (point is! List || point.length < 2) continue;
      final lon = point[0];
      final lat = point[1];
      if (lat is! num || lon is! num) continue;
      ring.add(
        ContourPoint(latitude: lat.toDouble(), longitude: lon.toDouble()),
      );
    }
    return ring;
  }
}
