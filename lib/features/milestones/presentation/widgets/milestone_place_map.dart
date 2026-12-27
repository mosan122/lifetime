import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../../../core/services/osm_identity.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../domain/entities/milestone_contour.dart';

/// Recorte del lugar: teselas sepia, contorno y chincheta. Sin teselas, papel.
class MilestonePlaceMap extends StatefulWidget {
  const MilestonePlaceMap({
    super.key,
    required this.latitude,
    required this.longitude,
    required this.contour,
    this.showTiles = true,
    this.tileProvider,
  });

  final double latitude;
  final double longitude;
  final MilestoneContour contour;
  final bool showTiles;
  final TileProvider? tileProvider;

  @override
  State<MilestonePlaceMap> createState() => _MilestonePlaceMapState();
}

class _MilestonePlaceMapState extends State<MilestonePlaceMap> {
  var _tilesFailed = false;
  var _tileReady = false;
  Timer? _fallbackTimer;

  bool get _paper => !widget.showTiles || _tilesFailed;

  @override
  void didUpdateWidget(covariant MilestonePlaceMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.latitude != widget.latitude ||
        oldWidget.longitude != widget.longitude ||
        oldWidget.contour != widget.contour ||
        oldWidget.showTiles != widget.showTiles) {
      _fallbackTimer?.cancel();
      _fallbackTimer = null;
      _tilesFailed = false;
      _tileReady = false;
    }
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    super.dispose();
  }

  void _noteTileReady() {
    if (_tileReady) return;
    _tileReady = true;
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
  }

  void _noteTileError() {
    if (_tileReady || _tilesFailed || !mounted) return;
    _fallbackTimer ??= Timer(const Duration(milliseconds: 800), () {
      if (!mounted || _tileReady) return;
      setState(() => _tilesFailed = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 188,
          width: double.infinity,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppTheme.paper,
              border: Border.all(
                color: AppTheme.ink.withValues(alpha: 0.35),
              ),
            ),
            child: _paper ? _paperCrop() : _tileCrop(),
          ),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Text(
            '© OpenStreetMap',
            style: TextStyle(fontSize: 11, color: Colors.black54),
          ),
        ),
      ],
    );
  }

  Widget _paperCrop() {
    return CustomPaint(
      painter: _PlacePaperPainter(
        ring: widget.contour.ring,
        latitude: widget.latitude,
        longitude: widget.longitude,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final pin = _projectPin(
            Size(constraints.maxWidth, constraints.maxHeight),
          );
          return Stack(
            children: [
              if (pin != null)
                Positioned(
                  left: pin.dx - 14,
                  top: pin.dy - 28,
                  child: const Icon(
                    Icons.location_on,
                    color: AppTheme.ink,
                    size: 28,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _tileCrop() {
    final points = <LatLng>[
      for (final point in widget.contour.ring)
        LatLng(point.latitude, point.longitude),
      LatLng(widget.latitude, widget.longitude),
    ];
    return IgnorePointer(
      child: FlutterMap(
        key: ValueKey((widget.latitude, widget.longitude, widget.contour)),
        options: MapOptions(
          initialCenter: LatLng(widget.latitude, widget.longitude),
          initialCameraFit: CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(points),
            padding: const EdgeInsets.fromLTRB(16, 40, 16, 16),
          ),
          interactionOptions: const InteractionOptions(
            flags: InteractiveFlag.none,
          ),
          backgroundColor: AppTheme.paper,
        ),
        children: [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.mosansoft.lifetime',
            panBuffer: 0,
            tileProvider: widget.tileProvider ??
                NetworkTileProvider(
                  headers: lifetimeOsmTileHeaders(),
                ),
            tileBuilder: (context, tileWidget, tile) {
              if (tile.readyToDisplay && !tile.loadError) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _noteTileReady();
                });
              }
              return ColorFiltered(
                colorFilter: _sepiaFilter,
                child: tileWidget,
              );
            },
            errorTileCallback: (tile, error, stackTrace) {
              _noteTileError();
            },
          ),
          PolygonLayer(
            polygons: [
              Polygon(
                points: [
                  for (final point in widget.contour.ring)
                    LatLng(point.latitude, point.longitude),
                ],
                color: AppTheme.ink.withValues(alpha: 0.08),
                borderColor: AppTheme.ink,
                borderStrokeWidth: 1.4,
              ),
            ],
          ),
          MarkerLayer(
            markers: [
              Marker(
                point: LatLng(widget.latitude, widget.longitude),
                width: 32,
                height: 32,
                alignment: Alignment.topCenter,
                child: const Icon(
                  Icons.location_on,
                  color: AppTheme.ink,
                  size: 32,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Offset? _projectPin(Size size) {
    return _PlacePaperPainter.project(
      ring: widget.contour.ring,
      latitude: widget.latitude,
      longitude: widget.longitude,
      size: size,
    );
  }
}

const _sepiaFilter = ColorFilter.matrix(<double>[
  0.393, 0.769, 0.189, 0, 0,
  0.349, 0.686, 0.168, 0, 0,
  0.272, 0.534, 0.131, 0, 0,
  0, 0, 0, 1, 0,
]);

class _PlacePaperPainter extends CustomPainter {
  const _PlacePaperPainter({
    required this.ring,
    required this.latitude,
    required this.longitude,
  });

  final List<ContourPoint> ring;
  final double latitude;
  final double longitude;

  static Offset? project({
    required List<ContourPoint> ring,
    required double latitude,
    required double longitude,
    required Size size,
  }) {
    final frame = _frame(ring, latitude, longitude, size);
    if (frame == null) return null;
    return frame.project(latitude, longitude);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final frame = _frame(ring, latitude, longitude, size);
    if (frame == null || ring.length < 3) return;
    final path = Path()
      ..moveTo(
        frame.project(ring.first.latitude, ring.first.longitude).dx,
        frame.project(ring.first.latitude, ring.first.longitude).dy,
      );
    for (var i = 1; i < ring.length; i++) {
      final offset = frame.project(ring[i].latitude, ring[i].longitude);
      path.lineTo(offset.dx, offset.dy);
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..color = AppTheme.ink.withValues(alpha: 0.08)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = AppTheme.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _PlacePaperPainter oldDelegate) =>
      oldDelegate.ring != ring ||
      oldDelegate.latitude != latitude ||
      oldDelegate.longitude != longitude;
}

class _PaperFrame {
  const _PaperFrame({
    required this.minLon,
    required this.maxLat,
    required this.scale,
    required this.dx,
    required this.dy,
  });

  final double minLon;
  final double maxLat;
  final double scale;
  final double dx;
  final double dy;

  Offset project(double latitude, double longitude) {
    return Offset(
      dx + (longitude - minLon) * scale,
      dy + (maxLat - latitude) * scale,
    );
  }
}

_PaperFrame? _frame(
  List<ContourPoint> ring,
  double latitude,
  double longitude,
  Size size,
) {
  if (ring.length < 3 || size.isEmpty) return null;
  var minLat = latitude;
  var maxLat = latitude;
  var minLon = longitude;
  var maxLon = longitude;
  for (final point in ring) {
    if (point.latitude < minLat) minLat = point.latitude;
    if (point.latitude > maxLat) maxLat = point.latitude;
    if (point.longitude < minLon) minLon = point.longitude;
    if (point.longitude > maxLon) maxLon = point.longitude;
  }
  final latSpan = (maxLat - minLat).abs() < 1e-9 ? 1e-9 : maxLat - minLat;
  final lonSpan = (maxLon - minLon).abs() < 1e-9 ? 1e-9 : maxLon - minLon;
  const padX = 16.0;
  const padTop = 36.0;
  const padBottom = 16.0;
  final drawW = (size.width - padX * 2).clamp(1.0, size.width);
  final drawH = (size.height - padTop - padBottom).clamp(1.0, size.height);
  final scale =
      drawW / lonSpan < drawH / latSpan ? drawW / lonSpan : drawH / latSpan;
  final usedW = lonSpan * scale;
  final usedH = latSpan * scale;
  return _PaperFrame(
    minLon: minLon,
    maxLat: maxLat,
    scale: scale,
    dx: (size.width - usedW) / 2,
    dy: padTop + (size.height - padTop - padBottom - usedH) / 2,
  );
}
