import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/models/milestone_location_data.dart';
import 'package:lifetime/core/theme/app_theme.dart';
import 'package:lifetime/features/milestones/presentation/widgets/milestone_place_preview_sheet.dart';

void main() {
  testWidgets('la vista del lugar muestra Editar y Guardar en Mis sitios',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () {
                  showMilestonePlacePreviewSheet(
                    context: context,
                    place: const MilestoneLocationData(
                      name: 'Cabrales',
                      latitude: 43.3,
                      longitude: -4.8,
                    ),
                    canSaveToMySites: true,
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
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Cabrales'), findsOneWidget);
    expect(find.text('Editar'), findsOneWidget);
    expect(find.text('Guardar en Mis sitios'), findsOneWidget);
  });

  test('los textos de Task 4 dicen Mis sitios y no Mis lugares', () {
    const paths = [
      'lib/features/milestones/presentation/pages/add_milestone_page.dart',
      'lib/features/milestones/presentation/widgets/milestone_place_preview_sheet.dart',
      'lib/features/settings/presentation/pages/manage_locations_page.dart',
      'lib/features/settings/presentation/pages/settings_page.dart',
    ];
    for (final path in paths) {
      final text = File(path).readAsStringSync();
      expect(text.toLowerCase(), isNot(contains('mis lugares')), reason: path);
    }
    final settings =
        File('lib/features/settings/presentation/pages/settings_page.dart')
            .readAsStringSync();
    expect(settings, contains('Mis sitios'));
    expect(settings, contains('Tus sitios guardados'));
    expect(settings, isNot(contains('lugares favoritos')));
    final manage = File(
      'lib/features/settings/presentation/pages/manage_locations_page.dart',
    ).readAsStringSync();
    expect(manage, contains('Borrar sitio'));
    expect(manage, contains('Mapa de sitios'));
    expect(manage, contains('Editar sitio'));
  });

  testWidgets('en una pantalla baja se puede llegar a Editar y Quitar',
      (tester) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () {
                  showMilestonePlacePreviewSheet(
                    context: context,
                    place: const MilestoneLocationData(
                      name: 'Cabrales',
                      latitude: 43.3,
                      longitude: -4.8,
                    ),
                    canSaveToMySites: true,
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
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.text('Quitar'));
    expect(find.text('Editar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
