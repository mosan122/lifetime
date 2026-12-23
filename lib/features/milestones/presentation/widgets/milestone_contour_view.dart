import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../domain/entities/milestone_contour.dart';

/// Silueta del contorno guardado. Sin teselas y sin red.
class MilestoneContourView extends StatelessWidget {
  const MilestoneContourView({
    super.key,
    required this.contour,
  });

  final MilestoneContour contour;

  @override
  Widget build(BuildContext context) {
    if (!contour.hasRing) return const SizedBox.shrink();
    return CustomPaint(
      painter: _ContourPainter(contour.ring),
      child: const SizedBox.expand(),
    );
  }
}

class _ContourPainter extends CustomPainter {
  const _ContourPainter(this.ring);

  final List<ContourPoint> ring;

  @override
  void paint(Canvas canvas, Size size) {
    if (ring.length < 3 || size.isEmpty) return;
    var minLat = ring.first.latitude;
    var maxLat = ring.first.latitude;
    var minLon = ring.first.longitude;
    var maxLon = ring.first.longitude;
    for (final point in ring) {
      if (point.latitude < minLat) minLat = point.latitude;
      if (point.latitude > maxLat) maxLat = point.latitude;
      if (point.longitude < minLon) minLon = point.longitude;
      if (point.longitude > maxLon) maxLon = point.longitude;
    }
    final latSpan = (maxLat - minLat).abs() < 1e-9 ? 1e-9 : maxLat - minLat;
    final lonSpan = (maxLon - minLon).abs() < 1e-9 ? 1e-9 : maxLon - minLon;
    const pad = 8.0;
    final drawW = (size.width - pad * 2).clamp(1.0, size.width);
    final drawH = (size.height - pad * 2).clamp(1.0, size.height);
    final scale = drawW / lonSpan < drawH / latSpan
        ? drawW / lonSpan
        : drawH / latSpan;
    final usedW = lonSpan * scale;
    final usedH = latSpan * scale;
    final dx = (size.width - usedW) / 2;
    final dy = (size.height - usedH) / 2;

    Offset project(ContourPoint point) {
      final x = dx + (point.longitude - minLon) * scale;
      final y = dy + (maxLat - point.latitude) * scale;
      return Offset(x, y);
    }

    final path = Path()..moveTo(project(ring.first).dx, project(ring.first).dy);
    for (var i = 1; i < ring.length; i++) {
      final offset = project(ring[i]);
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
  bool shouldRepaint(covariant _ContourPainter oldDelegate) =>
      oldDelegate.ring != ring;
}
