# Hito como diario, varias voces y Mis sitios Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Grabar varias notas de voz con aviso claro, corregir el flujo de lugar, llamar Mis sitios a los favoritos y leer el hito como una hoja de diario con el contorno de la zona.

**Architecture:** Cambio aditivo en Isar y en `Milestone`. La lista `voiceNotes` es la fuente de verdad; `voiceNotePath` y `voiceNoteDurationMs` siguen siendo el espejo de la primera nota. El contorno se pide a Nominatim al elegir el lugar, o una vez al abrir un hito antiguo, y se guarda simplificado. La UI de grabación, lugar y hoja vive en widgets nuevos; el formulario y el detalle solo los componen.

**Tech Stack:** Flutter, Isar 3, `record`, `video_player`, Nominatim/`http`, `flutter_test`. Flutter: `/home/fernandoadmin/development/flutter/bin/flutter`. Codegen: `dart run build_runner build --delete-conflicting-outputs`.

**Spec:** `docs/superpowers/specs/2026-12-23-hito-diario-voz-sitios-design.md`

## Global Constraints

- Rama `rediseno-tinta-papel`. No tocar flags de Supabase/Drive, Gradle ni `android/local.properties`.
- Isar solo con campos aditivos. Los hitos existentes se abren igual.
- Título obligatorio para guardar. La fila del hito sigue diciendo **Dónde**.
- Nominatim: solo al pulsar **Buscar** o al pedir contorno; máximo 1 petición/s; User-Agent `kLifeTimeOsmUserAgent`.
- Textos de favoritos: **Mis sitios**. Ajustes: título **Mis sitios**.
- **Cancelar** a mitad de toma: parar y tirar la toma con el borrador. Si la grabación se interrumpe sin cancelar el hito, la toma queda en el borrador.
- Verificar con `flutter analyze --no-pub` en los archivos tocados. No hacer commit salvo que Fernando lo pida.
- Copy exacto de borrado: «¿Seguro? Esta acción no se puede deshacer.»

## Review Focus

- **Cancelar mientras graba:** la toma en curso no queda en disco ni en el borrador. Test en Task 3.
- **Hito antiguo solo con `voiceNotePath`:** la hoja reproduce esa nota como primera. Test en Task 1 y Task 2.
- **Lugar sin coordenadas:** la hoja muestra la dirección y no dibuja contorno ni pide Nominatim. Test en Task 5.
- **Fallo al pedir el contorno:** el hito se guarda igual. Test en Task 5.
- **JSON/ZIP antiguo con una sola `voice_note_path`:** importa y la nota se oye. Test en Task 2.

---

## File Map

| Acción | Ruta |
|---|---|
| Crear | `lib/domain/entities/milestone_voice_note.dart` |
| Crear | `lib/domain/entities/milestone_contour.dart` |
| Crear | `lib/core/utils/contour_simplify.dart` |
| Crear | `lib/features/milestones/data/models/local/voice_note_embed.dart` |
| Crear | `lib/features/milestones/presentation/widgets/milestone_contour_view.dart` |
| Crear | `lib/features/milestones/presentation/widgets/milestone_place_preview_sheet.dart` |
| Crear | `test/domain/entities/milestone_voice_notes_test.dart` |
| Crear | `test/core/utils/contour_simplify_test.dart` |
| Crear | `test/features/milestones/presentation/widgets/milestone_contour_view_test.dart` |
| Crear | `test/features/milestones/presentation/widgets/milestone_place_preview_sheet_test.dart` |
| Modificar | `lib/domain/entities/milestone.dart` |
| Modificar | `lib/features/milestones/data/models/local/milestone_collection.dart` y `.g.dart` |
| Modificar | `lib/domain/repositories/milestone_repository.dart` |
| Modificar | `lib/data/repositories/milestone_repository_impl.dart` |
| Modificar | use cases, cubits, `milestone_model.dart`, `bitacora_backup_json.dart`, `bitacora_zip_paths.dart`, `bitacora_db_snapshot.dart` |
| Modificar | `lib/core/services/place_autocomplete_service.dart` |
| Modificar | `lib/features/milestones/presentation/widgets/milestone_voice_section.dart` |
| Modificar | `lib/features/milestones/presentation/pages/add_milestone_page.dart` |
| Modificar | `lib/features/milestones/presentation/pages/milestone_detail_page.dart` |
| Modificar | `lib/features/settings/presentation/pages/manage_locations_page.dart` |
| Modificar | `lib/features/settings/presentation/pages/settings_page.dart` |
| Modificar | tests de voz, detalle y backup |

---

### Task 1: Modelo de varias voces y contorno

**Files:**
- Create: `lib/domain/entities/milestone_voice_note.dart`
- Create: `lib/domain/entities/milestone_contour.dart`
- Create: `lib/features/milestones/data/models/local/voice_note_embed.dart`
- Create: `test/domain/entities/milestone_voice_notes_test.dart`
- Modify: `lib/domain/entities/milestone.dart`
- Modify: `lib/features/milestones/data/models/local/milestone_collection.dart`

**Interfaces:**
- Produces:
  - `class MilestoneVoiceNote { final String path; final int? durationMs; }`
  - `class ContourPoint { final double latitude; final double longitude; }`
  - `class MilestoneContour { final String? name; final List<ContourPoint> ring; }`
  - `Milestone.voiceNotes` → `List<MilestoneVoiceNote>`
  - `Milestone.contour` → `MilestoneContour?`
  - `Milestone.voiceNotePath` y `voiceNoteDurationMs` siguen existiendo y, si `voiceNotes` no está vacío, reflejan la primera nota
  - `List<MilestoneVoiceNote> resolveMilestoneVoiceNotes({required List<MilestoneVoiceNote> voiceNotes, String? voiceNotePath, int? voiceNoteDurationMs})`
  - `MilestoneCollection.voiceNotes` → `List<VoiceNoteEmbed>`
  - `MilestoneCollection.contourLatitudes` / `contourLongitudes` → `List<double>`
  - `MilestoneCollection.contourName` → `String?`

- [ ] **Step 1: Write the failing test**

```dart
test('un hito antiguo con una sola ruta se lee como la primera nota', () {
  final notes = resolveMilestoneVoiceNotes(
    voiceNotes: const [],
    voiceNotePath: '/tmp/voice.m4a',
    voiceNoteDurationMs: 24000,
  );
  expect(notes, hasLength(1));
  expect(notes.single.path, '/tmp/voice.m4a');
  expect(notes.single.durationMs, 24000);
});

test('la lista nueva gana sobre la ruta antigua', () {
  final notes = resolveMilestoneVoiceNotes(
    voiceNotes: const [
      MilestoneVoiceNote(path: '/tmp/a.m4a', durationMs: 1000),
      MilestoneVoiceNote(path: '/tmp/b.m4a', durationMs: 2000),
    ],
    voiceNotePath: '/tmp/old.m4a',
    voiceNoteDurationMs: 9,
  );
  expect(notes.map((n) => n.path), ['/tmp/a.m4a', '/tmp/b.m4a']);
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `/home/fernandoadmin/development/flutter/bin/flutter test --no-pub test/domain/entities/milestone_voice_notes_test.dart`
Expected: FAIL, `resolveMilestoneVoiceNotes` no definido

- [ ] **Step 3: Implement the entities, embed, collection fields and `toDomain`/`fromMilestone`**

`resolveMilestoneVoiceNotes` vive en `milestone_voice_note.dart`. Si `voiceNotes` tiene alguna ruta no vacía, devolver esa lista filtrada. Si no, y `voiceNotePath` no está vacío, devolver una nota. Si no, lista vacía.

En `MilestoneCollection`, añadir al final: `List<VoiceNoteEmbed> voiceNotes`, `List<double> contourLatitudes`, `List<double> contourLongitudes`, `String? contourName`. `toDomain` usa `resolveMilestoneVoiceNotes`. `preserveLocalOnlyFrom` copia también la lista y el contorno.

Regenerar Isar.

- [ ] **Step 4: Run test to verify it passes**

Run: `/home/fernandoadmin/development/flutter/bin/flutter test --no-pub test/domain/entities/milestone_voice_notes_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

Solo si Fernando lo pide.

---

### Task 2: Persistencia, borrado y copias

**Files:**
- Modify: `lib/domain/repositories/milestone_repository.dart`
- Modify: `lib/data/repositories/milestone_repository_impl.dart`
- Modify: `lib/features/milestones/domain/usecases/create_milestone_usecase.dart`
- Modify: `lib/features/milestones/domain/usecases/update_milestone_usecase.dart`
- Modify: `lib/features/milestones/presentation/bloc/create_milestone_cubit.dart`
- Modify: `lib/features/milestones/presentation/bloc/edit_milestone_cubit.dart`
- Modify: `lib/data/models/milestone_model.dart`
- Modify: `lib/core/utils/bitacora_backup_json.dart`
- Modify: `lib/core/services/bitacora_zip_paths.dart`
- Modify: `lib/core/services/bitacora_db_snapshot.dart`
- Modify: `lib/features/milestones/domain/usecases/export_bitacora_usecase.dart`
- Modify: `lib/features/milestones/domain/usecases/import_bitacora_zip_usecase.dart`
- Test: `test/features/milestones/presentation/widgets/milestone_voice_section_test.dart`
- Test: `test/features/milestones/domain/usecases/bitacora_zip_roundtrip_test.dart`

**Interfaces:**
- Consumes: `MilestoneVoiceNote`, `MilestoneContour`, `resolveMilestoneVoiceNotes`
- Produces:
  - `createMilestone(..., List<MilestoneVoiceNote> voiceNotes = const [], MilestoneContour? contour)`
  - `updateMilestone(..., List<MilestoneVoiceNote>? voiceNotes, MilestoneContour? contour, bool clearContour = false)`
  - JSON: `voice_notes: [{path, duration_ms}]` además de `voice_note_path` de la primera nota
  - JSON: `contour_name`, `contour_latitudes`, `contour_longitudes`
  - ZIP: cada voz con nombre `voice_note_<n><ext>`

- [ ] **Step 1: Write the failing tests**

En el test de backup de voz, un hito con dos notas debe codificar `voice_notes` con dos rutas y, al decodificar, devolver las dos. Un JSON antiguo con solo `voice_note_path` debe devolver `voiceNotes` de longitud 1.

En el round-trip ZIP, si el hito de prueba puede llevar dos voces, los dos hashes deben coincidir. Si el fixture actual solo tiene una, añadir la segunda al hito de prueba.

- [ ] **Step 2: Run tests to verify they fail**

Run: `/home/fernandoadmin/development/flutter/bin/flutter test --no-pub test/features/milestones/presentation/widgets/milestone_voice_section_test.dart test/features/milestones/domain/usecases/bitacora_zip_roundtrip_test.dart`
Expected: FAIL en la aserción de dos notas o de hashes

- [ ] **Step 3: Persist each voice file in the milestone media folder**

Al crear o actualizar, copiar cada ruta temporal a la carpeta del hito con nombre `voice_note_<uuid>.m4a`. Guardar la lista. Espejar la primera nota en `voiceNotePath` y `voiceNoteDurationMs`. Al actualizar, borrar del disco las voces que ya no están en la lista. `deleteMilestone` sigue borrando la carpeta del hito.

Import JSON: si viene `voice_notes`, usarla; si no, usar `voice_note_path`.

- [ ] **Step 4: Run tests to verify they pass**

Run: el mismo comando del Step 2
Expected: PASS

- [ ] **Step 5: Commit**

Solo si Fernando lo pide.

---

### Task 3: Hoja de grabación y lista de notas

**Files:**
- Modify: `lib/features/milestones/presentation/widgets/milestone_voice_section.dart`
- Modify: `lib/features/milestones/presentation/pages/add_milestone_page.dart`
- Modify: `test/features/milestones/presentation/widgets/milestone_voice_section_test.dart`

**Interfaces:**
- Consumes: `MilestoneVoiceNote`
- Produces:
  - `MilestoneVoiceSection({required bool enabled, required List<MilestoneVoiceNote> notes, required ValueChanged<List<MilestoneVoiceNote>> onChanged, required VoidCallback onCancelRecording})`  
    El formulario actual pasa una nota; hay que cambiar create y edit a lista.
  - `Future<void> stopAndKeep()` para interrupción sin cancelar
  - `Future<void> stopAndDiscard()` para **Cancelar** el hito
  - Modal: texto `Grabando`, duración, botón `Detener`. `barrierDismissible: false`

- [ ] **Step 1: Write the failing widget test**

```dart
testWidgets('Grabar abre la hoja con Detener', (tester) async {
  await tester.pumpWidget(/* MilestoneVoiceSection con notes vacías */);
  await tester.tap(find.text('Grabar'));
  await tester.pump();
  expect(find.text('Grabando'), findsOneWidget);
  expect(find.text('Detener'), findsOneWidget);
});
```

El test no tiene que grabar audio real si el recorder se puede sustituir. Si no, extraer `VoiceRecorder` y en el test usar un fake que al `stop` devuelve una ruta temporal existente.

Añadir test: `stopAndDiscard` no llama `onChanged` con una nota nueva.

- [ ] **Step 2: Run test to verify it fails**

Run: `/home/fernandoadmin/development/flutter/bin/flutter test --no-pub test/features/milestones/presentation/widgets/milestone_voice_section_test.dart`
Expected: FAIL, no aparece `Grabando` / `Detener`

- [ ] **Step 3: Implement the modal and the list**

Al pulsar **Grabar**, pedir permiso y abrir la hoja. **Detener** añade la toma y cierra la hoja. Cada nota de la lista: escuchar, duración, borrar. **Grabar** sigue visible para otra toma.

En `add_milestone_page.dart`, **Cancelar** llama `stopAndDiscard` antes de `Navigator.pop`. `WidgetsBindingObserver`: si la app pasa a `paused` o `inactive` mientras graba y el hito no se está cancelando, `stopAndKeep`.

- [ ] **Step 4: Run test to verify it passes**

Run: el mismo comando del Step 2
Expected: PASS

- [ ] **Step 5: Commit**

Solo si Fernando lo pide.

---

### Task 4: Flujo de Dónde y Mis sitios

**Files:**
- Create: `lib/features/milestones/presentation/widgets/milestone_place_preview_sheet.dart`
- Create: `test/features/milestones/presentation/widgets/milestone_place_preview_sheet_test.dart`
- Modify: `lib/features/milestones/presentation/pages/add_milestone_page.dart`
- Modify: `lib/features/settings/presentation/pages/manage_locations_page.dart`
- Modify: `lib/features/settings/presentation/pages/settings_page.dart`

**Interfaces:**
- Produces:
  - `Future<PlacePreviewAction?> showMilestonePlacePreviewSheet({required BuildContext context, required MilestoneLocationData place, required bool canSaveToMySites})`
  - `enum PlacePreviewAction { edit, saveToMySites, clear }`
  - Buscador: sin el botón `Guardar en Mis lugares` / `Guardar en Mis sitios`
  - Copy: `Mis sitios`, `Guardar en Mis sitios`, `MIS SITIOS GUARDADOS`

- [ ] **Step 1: Write the failing tests**

```dart
testWidgets('la vista del lugar muestra Editar y Guardar en Mis sitios', (tester) async {
  await tester.pumpWidget(/* sheet con place Cabrales y canSaveToMySites true */);
  expect(find.text('Editar'), findsOneWidget);
  expect(find.text('Guardar en Mis sitios'), findsOneWidget);
});
```

Test de copy en Ajustes o en un test de strings del picker: no debe quedar `Mis lugares` en los archivos de Task 4.

- [ ] **Step 2: Run test to verify it fails**

Run: `/home/fernandoadmin/development/flutter/bin/flutter test --no-pub test/features/milestones/presentation/widgets/milestone_place_preview_sheet_test.dart`
Expected: FAIL, sheet no definido

- [ ] **Step 3: Wire the form**

Si `_pickedPlace == null`, `_openPlaceSheet` abre el buscador actual, con la dirección inicial vacía, sin guardar en Mis sitios. Siguen **Seleccionar en el mapa** y **Usar ubicación actual**.

Si ya hay lugar, abre `showMilestonePlacePreviewSheet` con el punto en el mapa (`LocationMapModal` o el mismo `FlutterMap` de solo lectura) y la dirección. **Editar** abre el buscador con `initialQuery` igual al nombre actual. **Guardar en Mis sitios** reutiliza el diálogo de nombre amigable y el upsert actuales.

Renombrar textos en `manage_locations_page.dart` y `settings_page.dart`: título **Mis sitios**, subtítulo `Tus sitios guardados`.

- [ ] **Step 4: Run test to verify it passes**

Run: el test del Step 2 y `flutter analyze --no-pub` sobre los archivos de esta tarea
Expected: PASS; analyze sin errores nuevos

- [ ] **Step 5: Commit**

Solo si Fernando lo pide.

---

### Task 5: Contorno Nominatim y dibujo

**Files:**
- Create: `lib/core/utils/contour_simplify.dart`
- Create: `lib/features/milestones/presentation/widgets/milestone_contour_view.dart`
- Create: `test/core/utils/contour_simplify_test.dart`
- Create: `test/features/milestones/presentation/widgets/milestone_contour_view_test.dart`
- Modify: `lib/core/services/place_autocomplete_service.dart`

**Interfaces:**
- Produces:
  - `List<ContourPoint> simplifyContourRing(List<ContourPoint> ring, {int maxPoints = 80})`
  - `Future<MilestoneContour?> PlaceAutocompleteService.fetchContour({required double latitude, required double longitude})`
  - `MilestoneContourView({required MilestoneContour contour})`

Nominatim: `GET /reverse` con `format=jsonv2`, `polygon_geojson=1`, `zoom=10`, `addressdetails=1`. Si el GeoJSON es Polygon o MultiPolygon, usar el anillo exterior más largo. Si el sitio es un área con forma propia, el mismo reverse a zoom más alto solo cuando `osm_type`/`category` indique límite o área; si no, quedarse con el municipio de zoom 10. Respetar `NominatimRateLimit`.

- [ ] **Step 1: Write the failing tests**

```dart
test('simplifyContourRing deja como máximo 80 puntos y cierra el anillo', () {
  final ring = [
    for (var i = 0; i < 200; i++)
      ContourPoint(latitude: i.toDouble(), longitude: i.toDouble()),
  ];
  final out = simplifyContourRing(ring, maxPoints: 80);
  expect(out.length, lessThanOrEqualTo(80));
  expect(out.first.latitude, out.last.latitude);
  expect(out.first.longitude, out.last.longitude);
});
```

```dart
testWidgets('sin anillo no pinta el contorno', (tester) async {
  await tester.pumpWidget(const MaterialApp(
    home: MilestoneContourView(
      contour: MilestoneContour(name: 'Cabrales', ring: []),
    ),
  ));
  expect(find.byType(CustomPaint), findsNothing);
});
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `/home/fernandoadmin/development/flutter/bin/flutter test --no-pub test/core/utils/contour_simplify_test.dart test/features/milestones/presentation/widgets/milestone_contour_view_test.dart`
Expected: FAIL, funciones no definidas

- [ ] **Step 3: Implement simplify, fetch and paint**

`simplifyContourRing`: si hay menos o igual que `maxPoints`, devolver el anillo cerrado. Si hay más, muestrear de forma uniforme y cerrar.

`MilestoneContourView`: `CustomPaint` que escala el anillo al recuadro, trazo `AppTheme.ink`, sin teselas.

`fetchContour` devuelve null si la respuesta no trae polígono o falla la red. No lanza.

- [ ] **Step 4: Run tests to verify they pass**

Run: el mismo comando del Step 2
Expected: PASS

- [ ] **Step 5: Commit**

Solo si Fernando lo pide.

---

### Task 6: Hoja de diario, navegación y borrado en editar

**Files:**
- Modify: `lib/features/milestones/presentation/pages/milestone_detail_page.dart`
- Modify: `lib/features/milestones/presentation/pages/add_milestone_page.dart`
- Modify: `lib/features/milestones/presentation/pages/timeline_page.dart`
- Modify: `lib/features/milestones/presentation/widgets/timeline_milestone_card.dart`
- Modify: `test/features/milestones/presentation/pages/milestone_detail_page_test.dart`

**Interfaces:**
- Consumes: `Milestone.voiceNotes`, `Milestone.contour`, `MilestoneContourView`, `MilestoneVoicePlayback`
- Produces: detalle en orden fecha, título, relato, fotos y vídeos, grabaciones, personas con nombre, contorno y dirección
- Tras create/edit success: `Navigator.pushReplacement` a `MilestoneDetailPage` con el hito guardado. El `pop` posterior devuelve `true` para que la bitácora recargue
- En edición: botón **Eliminar** que reutiliza el diálogo actual. En la hoja, **Editar** y **Compartir**; quitar el botón de borrar de la cabecera del detalle

- [ ] **Step 1: Write the failing tests**

Ampliar `milestone_detail_page_test.dart` o añadir un widget test que monte el cuerpo con un hito con fecha, título, relato y una voz. Esperar ese orden de textos. Esperar que no haya tooltip `Borrar` en la hoja. El test de `formatForSharing` se queda.

Si montar `MilestoneDetailPage` exige GetIt, probar un widget `MilestoneDiaryBody` extraído del detalle, con los mismos textos.

- [ ] **Step 2: Run test to verify it fails**

Run: `/home/fernandoadmin/development/flutter/bin/flutter test --no-pub test/features/milestones/presentation/pages/milestone_detail_page_test.dart`
Expected: FAIL en el orden o en la ausencia de Borrar

- [ ] **Step 3: Rebuild the detail body and save navigation**

Mantener visor a pantalla completa, categoría, etiquetas y protagonistas. Varias `MilestoneVoicePlayback`, una por nota. Si `contour.ring` tiene al menos 3 puntos, `MilestoneContourView`; si no, solo la dirección.

Al abrir un hito con lat/lon y sin contorno, llamar `fetchContour`, y si hay anillo, persistirlo con `updateMilestone` sin cambiar el resto. Si falla, no bloquear la hoja.

En editar, **Eliminar** usa `DeleteMilestoneCubit` y el diálogo actual. Tras borrar, salir hasta la bitácora.

- [ ] **Step 4: Run tests and analyze**

Run:
`/home/fernandoadmin/development/flutter/bin/flutter test --no-pub test/features/milestones/presentation/pages/milestone_detail_page_test.dart test/features/milestones/presentation/widgets/milestone_voice_section_test.dart test/domain/entities/milestone_voice_notes_test.dart test/core/utils/contour_simplify_test.dart`
`/home/fernandoadmin/development/flutter/bin/flutter analyze --no-pub` sobre los archivos tocados en todo el plan

Expected: tests PASS. Analyze sin errores nuevos; los `info` de `material.dart` pueden seguir.

- [ ] **Step 5: Commit**

Solo si Fernando lo pide.

---

## Self-review

- Grabación, varias voces, nota antigua, Dónde, Mis sitios, hoja, contorno, export/import y borrado en editar tienen tarea.
- Review Focus tiene test en las tareas 1, 2, 3 y 5.
- Nombres estables: `voiceNotes`, `MilestoneContour`, `fetchContour`, `simplifyContourRing`, `stopAndKeep`, `stopAndDiscard`.
