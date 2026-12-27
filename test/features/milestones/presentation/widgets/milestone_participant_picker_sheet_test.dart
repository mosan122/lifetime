import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/theme/app_theme.dart';
import 'package:lifetime/features/milestones/data/datasources/isar_person_datasource.dart';
import 'package:lifetime/features/milestones/data/models/local/person_collection.dart';
import 'package:lifetime/features/milestones/presentation/widgets/milestone_participant_picker_sheet.dart';
import 'package:mocktail/mocktail.dart';

class _MockPersonDs extends Mock implements IsarPersonDataSource {}

PersonCollection _person(String id, String name) {
  return PersonCollection()
    ..id = id
    ..name = name;
}

void main() {
  testWidgets('cuadrícula, Nueva y Listo devuelven la selección',
      (tester) async {
    final ds = _MockPersonDs();
    when(() => ds.fetchAll()).thenAnswer(
      (_) async => [_person('n', 'Nico'), _person('a', 'Ana')],
    );

    List<PersonCollection>? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () async {
                  result = await showMilestoneParticipantPickerSheet(
                    context: context,
                    selected: const [],
                    personDs: ds,
                  );
                },
                child: const Text('abrir'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    expect(find.text('¿Con quién?'), findsOneWidget);
    expect(find.text('Nueva'), findsOneWidget);
    expect(find.text('Listo'), findsOneWidget);
    expect(find.text('Nico'), findsOneWidget);
    expect(find.text('Ana'), findsOneWidget);

    await tester.tap(find.text('Nico'));
    await tester.pump();
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.map((p) => p.id), ['n']);
  });
}
