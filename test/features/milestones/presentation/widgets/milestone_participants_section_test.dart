import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/theme/app_theme.dart';
import 'package:lifetime/features/milestones/data/models/local/person_collection.dart';
import 'package:lifetime/features/milestones/presentation/widgets/milestone_form_sections.dart';
import 'package:lifetime/features/milestones/presentation/widgets/person_avatar_badge.dart';

void main() {
  testWidgets(
      'no hay estrella, la X quita y la pulsación larga marca protagonista',
      (tester) async {
    final person = PersonCollection()
      ..id = 'p1'
      ..name = 'Ana';
    var removed = false;
    var toggled = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MilestoneParticipantsSection(
            participants: [person],
            protagonistIds: const {},
            enabled: true,
            showAddButton: false,
            onAdd: () async {},
            onAssignPhoto: (_) {},
            onToggleProtagonist: (_) => toggled = true,
            onRemove: (_) => removed = true,
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.star), findsNothing);
    expect(find.byIcon(Icons.close), findsOneWidget);
    await tester.longPress(find.text('Ana'));
    expect(toggled, isTrue);
    await tester.tap(find.byIcon(Icons.close));
    expect(removed, isTrue);
  });

  testWidgets('el protagonista lleva aro de tinta', (tester) async {
    final person = PersonCollection()
      ..id = 'p1'
      ..name = 'Ana';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MilestoneParticipantsSection(
            participants: [person],
            protagonistIds: const {'p1'},
            enabled: true,
            showAddButton: false,
            onAdd: () async {},
            onAssignPhoto: (_) {},
            onToggleProtagonist: (_) {},
            onRemove: (_) {},
          ),
        ),
      ),
    );
    final avatar =
        tester.widget<PersonCircleAvatar>(find.byType(PersonCircleAvatar));
    expect(avatar.borderWidth, 2);
    expect(avatar.borderColor, AppTheme.ink);
  });
}
