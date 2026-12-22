import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/lifetime_logo.dart';

const double kTimelineTrailWidth = 36;

/// Estela vertical ligeramente curva del timeline.
class TimelineTrailPainter extends CustomPainter {
  const TimelineTrailPainter({
    required this.drawTop,
    required this.drawBottom,
    this.curve = 6,
  });

  final bool drawTop;
  final bool drawBottom;
  final double curve;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppTheme.trail
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    final cx = size.width / 2;
    final midY = size.height / 2;
    final path = Path();
    if (drawTop) {
      path.moveTo(cx, 0);
      path.quadraticBezierTo(cx + curve, midY / 2, cx, midY);
    } else {
      path.moveTo(cx, midY);
    }
    if (drawBottom) {
      path.quadraticBezierTo(cx - curve, midY + midY / 2, cx, size.height);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant TimelineTrailPainter oldDelegate) =>
      oldDelegate.drawTop != drawTop ||
      oldDelegate.drawBottom != drawBottom ||
      oldDelegate.curve != curve;
}

class TimelineYearMarker extends StatelessWidget {
  const TimelineYearMarker({
    super.key,
    required this.year,
    this.drawTop = true,
    this.drawBottom = true,
  });

  final int year;
  final bool drawTop;
  final bool drawBottom;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          SizedBox(
            width: kTimelineTrailWidth,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: const Size(kTimelineTrailWidth, 44),
                  painter: TimelineTrailPainter(
                    drawTop: drawTop,
                    drawBottom: drawBottom,
                  ),
                ),
                const LifeTimeLogo(size: 22, color: AppTheme.trail),
              ],
            ),
          ),
          const SizedBox(width: AppTheme.spaceSm),
          Text(
            '$year',
            style: AppTheme.milestoneTitle.copyWith(fontSize: 22, height: 28 / 22),
          ),
        ],
      ),
    );
  }
}

class TimelineMilestoneRail extends StatelessWidget {
  const TimelineMilestoneRail({
    super.key,
    required this.child,
    this.drawTop = true,
    this.drawBottom = true,
  });

  final Widget child;
  final bool drawTop;
  final bool drawBottom;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: kTimelineTrailWidth,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: TimelineTrailPainter(
                      drawTop: drawTop,
                      drawBottom: drawBottom,
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppTheme.trail,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox(width: 8, height: 8),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppTheme.spaceSm),
          Expanded(child: child),
        ],
      ),
    );
  }
}
