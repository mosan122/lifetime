import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/theme/app_theme.dart';
import 'package:lifetime/features/profile/presentation/pages/data_leaving_device_page.dart';

void main() {
  testWidgets('la pantalla de datos muestra el texto completo', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const DataLeavingDevicePage(),
      ),
    );

    expect(find.text(kDataLeavingDeviceTitle), findsOneWidget);
    expect(find.text(kDataLeavingDeviceBody), findsOneWidget);
  });

  test('el texto dice que el contorno envía coordenadas a OpenStreetMap', () {
    expect(kDataLeavingDeviceBody, contains('guardar un hito con lugar'));
    expect(kDataLeavingDeviceBody, contains('abrir un hito antiguo'));
    expect(kDataLeavingDeviceBody, contains('OpenStreetMap'));
  });
}
