import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/utils/milestone_display_helpers.dart';

void main() {
  test('antetítulo del timeline usa día y mes en español', () {
    expect(formatTimelineDayMonth(DateTime(2026, 7, 12)), '12 julio');
    expect(formatEventDate(DateTime(2026, 7, 12)), '12 / 07 / 2026');
  });
}
