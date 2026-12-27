import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/utils/milestone_display_helpers.dart';

void main() {
  test('antetítulo del timeline usa día y mes en español', () {
    expect(formatTimelineDayMonth(DateTime(2026, 7, 12)), '12 julio');
    expect(formatEventDate(DateTime(2026, 7, 12)), '12 / 07 / 2026');
  });

  test('una fecha de solo año se muestra como Hacia y se guarda el 1 de enero', () {
    expect(formatApproximateYear(DateTime(2012, 1, 1)), 'Hacia 2012');
    expect(
      formatTimelineKickerDate(DateTime(2012, 1, 1), 'year'),
      'Hacia 2012',
    );
    expect(
      formatMilestoneDateLabel(DateTime(2012, 6, 3), 'year'),
      'Hacia 2012',
    );
    expect(normalizeDatePrecision(null), 'day');
    expect(dateForPrecision(DateTime(2012, 6, 3), 'year'), DateTime(2012, 1, 1));
  });
}
