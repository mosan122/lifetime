import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/features/profile/presentation/pages/intro_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('si la intro ya se vio, entra directo', (tester) async {
    SharedPreferences.setMockInitialValues({kIntroSeenKey: true});
    await tester.pumpWidget(
      const MaterialApp(
        home: IntroGate(child: Text('bitácora')),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('bitácora'), findsOneWidget);
    expect(find.text('Saltar'), findsNothing);
  });

  testWidgets('el primer arranque muestra Saltar y luego la app', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(
        home: IntroGate(child: Text('bitácora')),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Saltar'), findsOneWidget);
    await tester.tap(find.text('Saltar'));
    await tester.pump();
    await tester.pump();
    expect(find.text('bitácora'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(kIntroSeenKey), isTrue);
  });

  testWidgets('con reducir movimiento sigue pudiendo saltar', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: IntroGate(child: Text('bitácora')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Saltar'), findsOneWidget);
  });
}
