import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/features/profile/presentation/pages/intro_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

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

  testWidgets('si el vídeo no inicia, continúa sola', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: IntroGate(
          openVideo: () async => throw StateError('vídeo no disponible'),
          child: const Text('bitácora'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.text('bitácora'), findsOneWidget);
    expect(find.text('Saltar'), findsNothing);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(kIntroSeenKey), isTrue);
  });

  testWidgets('con reducir movimiento muestra el último fotograma y Saltar',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: IntroGate(
            openVideo: () async {
              opened = true;
              return VideoPlayerController.asset(kIntroAsset);
            },
            child: const Text('bitácora'),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(opened, isFalse);
    expect(find.text('Saltar'), findsOneWidget);
    expect(
      find.image(const AssetImage(kIntroStillAsset)),
      findsOneWidget,
    );
    await tester.tap(find.text('Saltar'));
    await tester.pump();
    await tester.pump();
    expect(find.text('bitácora'), findsOneWidget);
  });
}
