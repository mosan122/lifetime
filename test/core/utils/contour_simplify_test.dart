import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/utils/contour_simplify.dart';
import 'package:lifetime/domain/entities/milestone_contour.dart';

void main() {
  test('simplifyContourRing deja como máximo 80 puntos y cierra el anillo', () {
    final ring = [
      for (var i = 0; i < 200; i++)
        ContourPoint(latitude: i.toDouble(), longitude: i.toDouble()),
    ];
    final out = simplifyContourRing(ring, maxPoints: 80);
    expect(out.length, lessThanOrEqualTo(80));
    expect(out.first.latitude, out.last.latitude);
    expect(out.first.longitude, out.last.longitude);
  });
}
