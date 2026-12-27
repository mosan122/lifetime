import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:lifetime/domain/entities/milestone_contour.dart';
import 'package:lifetime/features/milestones/presentation/widgets/milestone_place_map.dart';

class _ScriptedTiles extends TileProvider {
  _ScriptedTiles({this.failAll = false, this.failFirst = false});

  final bool failAll;
  final bool failFirst;
  var _seen = 0;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    _seen++;
    if (failAll || (failFirst && _seen == 1)) {
      return MemoryImage(Uint8List.fromList(const [0, 1, 2, 3]));
    }
    return MemoryImage(TileProvider.transparentImage);
  }
}

void main() {
  const contour = MilestoneContour(
    name: 'Cabrales',
    ring: [
      ContourPoint(latitude: 43.30, longitude: -4.82),
      ContourPoint(latitude: 43.32, longitude: -4.80),
      ContourPoint(latitude: 43.29, longitude: -4.78),
    ],
  );

  testWidgets('sin teselas dibuja contorno y chincheta sobre el papel',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MilestonePlaceMap(
            latitude: 43.3,
            longitude: -4.8,
            showTiles: false,
            contour: contour,
          ),
        ),
      ),
    );
    expect(find.byType(FlutterMap), findsNothing);
    expect(find.byIcon(Icons.location_on), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('con teselas el recorte lleva mapa, chincheta y cita OSM',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MilestonePlaceMap(
            latitude: 43.3,
            longitude: -4.8,
            contour: contour,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.byIcon(Icons.location_on), findsOneWidget);
    expect(find.text('© OpenStreetMap'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la punta de la chincheta cae en el punto', (tester) async {
    const point = LatLng(43.30, -4.80);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MilestonePlaceMap(
            latitude: 43.30,
            longitude: -4.80,
            contour: contour,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    final map = tester.getRect(find.byType(FlutterMap));
    final camera = MapCamera.of(tester.element(find.byType(MarkerLayer)));
    final expected = map.topLeft + camera.latLngToScreenOffset(point);
    final tip = tester.getRect(find.byIcon(Icons.location_on)).bottomCenter;
    expect((tip - expected).distance, lessThan(4));
  });

  testWidgets('al cambiar de lugar el mapa encuadra el punto nuevo',
      (tester) async {
    Widget host(double lat, double lon, MilestoneContour ring) {
      return MaterialApp(
        home: Scaffold(
          body: MilestonePlaceMap(
            latitude: lat,
            longitude: lon,
            contour: ring,
          ),
        ),
      );
    }

    await tester.pumpWidget(host(43.30, -4.80, contour));
    await tester.pump();
    await tester.pump();
    const madrid = MilestoneContour(
      name: 'Madrid',
      ring: [
        ContourPoint(latitude: 40.42, longitude: -3.71),
        ContourPoint(latitude: 40.41, longitude: -3.70),
        ContourPoint(latitude: 40.40, longitude: -3.72),
      ],
    );
    await tester.pumpWidget(host(40.4168, -3.7038, madrid));
    await tester.pump();
    await tester.pump();
    final camera = MapCamera.of(tester.element(find.byType(MarkerLayer)));
    expect(
      camera.visibleBounds.contains(const LatLng(40.4168, -3.7038)),
      isTrue,
    );
  });

  testWidgets('si falla una tesela y otra carga, el mapa se queda',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MilestonePlaceMap(
            latitude: 43.3,
            longitude: -4.8,
            contour: contour,
            tileProvider: _ScriptedTiles(failFirst: true),
          ),
        ),
      ),
    );
    await tester.pump();
    // MemoryImage no decodifica con el reloj falso.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('si no carga ninguna tesela, queda el papel con la chincheta',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MilestonePlaceMap(
            latitude: 43.3,
            longitude: -4.8,
            contour: contour,
            tileProvider: _ScriptedTiles(failAll: true),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(FlutterMap), findsNothing);
    expect(find.byIcon(Icons.location_on), findsOneWidget);
  });
}
