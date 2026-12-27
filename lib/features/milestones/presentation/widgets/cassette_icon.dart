import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// Icono de cassette dibujado a mano. No usa el micrófono del sistema.
class CassetteIcon extends StatelessWidget {
  const CassetteIcon({
    super.key,
    this.size = 28,
    this.color = AppTheme.ink,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size * 0.72),
      painter: _CassettePainter(color),
    );
  }
}

class _CassettePainter extends CustomPainter {
  _CassettePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.height * 0.08
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        stroke.strokeWidth,
        stroke.strokeWidth,
        size.width - stroke.strokeWidth * 2,
        size.height - stroke.strokeWidth * 2,
      ),
      Radius.circular(size.height * 0.12),
    );
    canvas.drawRRect(body, stroke);

    final window = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height * 0.46),
        width: size.width * 0.62,
        height: size.height * 0.38,
      ),
      Radius.circular(size.height * 0.08),
    );
    canvas.drawRRect(window, stroke);

    final reelR = size.height * 0.11;
    canvas.drawCircle(Offset(size.width * 0.36, size.height * 0.46), reelR, fill);
    canvas.drawCircle(Offset(size.width * 0.64, size.height * 0.46), reelR, fill);

    final slot = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.78),
      width: size.width * 0.28,
      height: size.height * 0.08,
    );
    canvas.drawRect(slot, fill);
  }

  @override
  bool shouldRepaint(covariant _CassettePainter oldDelegate) =>
      oldDelegate.color != color;
}

String formatVoiceDuration(int? durationMs) {
  final total = ((durationMs ?? 0) / 1000).round().clamp(0, 359999);
  final m = total ~/ 60;
  final s = total % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}
