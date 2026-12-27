import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/theme/app_theme.dart';
import 'package:lifetime/features/profile/presentation/pages/data_leaving_device_page.dart';
import 'package:lifetime/features/profile/presentation/pages/local_onboarding_view.dart';
import 'package:lifetime/features/profile/presentation/widgets/profile_timeline_hint.dart';
import 'package:lifetime/features/milestones/data/models/local/person_collection.dart';

void main() {
  testWidgets('onboarding paso 1 y paso 2', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const LocalOnboardingView(),
      ),
    );

    expect(find.text('Tu vida, escrita por ti'), findsOneWidget);
    expect(find.text('Continuar'), findsOneWidget);
    expect(find.text(kOnboardingPrivacyNote), findsOneWidget);
    expect(find.text(kDataLeavingDeviceTitle), findsOneWidget);
    expect(find.text('Fecha de nacimiento'), findsNothing);
    expect(find.text('Añadir foto'), findsNothing);

    await tester.tap(find.text(kDataLeavingDeviceTitle));
    await tester.pumpAndSettle();
    expect(find.text(kDataLeavingDeviceBody), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();

    expect(find.text('¿Cómo te llamas?'), findsOneWidget);
    expect(find.text('Como quieras que te llamemos.'), findsOneWidget);
    expect(find.text('Nombre o mote'), findsOneWidget);
    expect(find.text('Empezar mi bitácora'), findsOneWidget);

    await tester.tap(find.text('Empezar mi bitácora'));
    await tester.pump();
    expect(find.text('Escribe tu nombre para continuar.'), findsOneWidget);
  });

  test('aviso de perfil si falta fecha o foto', () {
    final empty = PersonCollection()
      ..id = 'me'
      ..name = 'Fernando';
    expect(profileNeedsTimelineHint(empty), isTrue);

    empty.birthDate = DateTime(1990, 1, 1);
    expect(profileNeedsTimelineHint(empty), isTrue);

    empty.faceImagePath = '/tmp/face.jpg';
    expect(profileNeedsTimelineHint(empty), isFalse);
  });
}
