import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/theme/app_theme.dart';
import 'package:lifetime/features/milestones/presentation/widgets/milestone_form_row.dart';

void main() {
  test('formatea la fecha de la fila Cuándo', () {
    expect(formatMilestoneFormDate(DateTime(2026, 7, 12)), '12 julio 2026');
    expect(
      formatMilestoneFormDate(DateTime(2012, 1, 1), precision: 'year'),
      'Hacia 2012',
    );
  });

  test('copy de lugar usa el texto tal cual', () {
    expect(placeUseAsIsLabel(''), 'Usar el texto tal cual');
    expect(placeUseAsIsLabel('Cabr'), 'Usar “Cabr” tal cual');
  });

  testWidgets('la fila muestra etiqueta, valor y responde al toque',
      (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: MilestoneFormRow(
            label: 'Dónde',
            value: 'Cabrales',
            onTap: () => tapped = true,
          ),
        ),
      ),
    );

    expect(find.text('Dónde'), findsOneWidget);
    expect(find.text('Cabrales'), findsOneWidget);
    await tester.tap(find.text('Dónde'));
    expect(tapped, isTrue);
  });
}
