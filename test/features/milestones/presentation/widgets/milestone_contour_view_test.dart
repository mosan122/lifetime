import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/domain/entities/milestone_contour.dart';
import 'package:lifetime/features/milestones/presentation/widgets/milestone_contour_view.dart';

void main() {
  testWidgets('sin anillo no pinta el contorno', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: MilestoneContourView(
        contour: MilestoneContour(name: 'Cabrales', ring: []),
      ),
    ));
    expect(
      find.descendant(
        of: find.byType(MilestoneContourView),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );
  });

  testWidgets('un anillo guardado se dibuja', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: MilestoneContourView(
        contour: MilestoneContour(
          name: 'Cabrales',
          ring: [
            ContourPoint(latitude: 43.30, longitude: -4.82),
            ContourPoint(latitude: 43.32, longitude: -4.80),
            ContourPoint(latitude: 43.29, longitude: -4.78),
          ],
        ),
      ),
    ));
    expect(
      find.descendant(
        of: find.byType(MilestoneContourView),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
  });
}
