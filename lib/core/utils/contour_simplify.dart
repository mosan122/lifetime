import '../../domain/entities/milestone_contour.dart';

/// Deja el anillo cerrado y, si hace falta, lo muestrea hasta [maxPoints].
List<ContourPoint> simplifyContourRing(
  List<ContourPoint> ring, {
  int maxPoints = 80,
}) {
  if (ring.isEmpty) return const [];
  final closed = _closed(ring);
  if (closed.length <= maxPoints) return closed;

  final open = closed.sublist(0, closed.length - 1);
  final keep = maxPoints - 1;
  if (keep < 2 || open.isEmpty) return closed;
  final sampled = <ContourPoint>[];
  for (var i = 0; i < keep; i++) {
    final index = ((i * (open.length - 1)) / (keep - 1)).round();
    sampled.add(open[index.clamp(0, open.length - 1)]);
  }
  return _closed(sampled);
}

List<ContourPoint> _closed(List<ContourPoint> ring) {
  if (ring.isEmpty) return const [];
  final first = ring.first;
  final last = ring.last;
  if (first.latitude == last.latitude && first.longitude == last.longitude) {
    return List<ContourPoint>.from(ring);
  }
  return [...ring, first];
}
