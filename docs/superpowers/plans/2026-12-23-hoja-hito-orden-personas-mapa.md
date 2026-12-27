# Hoja del hito: orden, personas y mapa sepia Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Leer el hito con título y fecha en la misma línea, personas bajo el título, relato, mapa sepia, fotos, voces, tipo y etiquetas; marcar protagonistas con pulsación larga; y dejar de añadir al usuario solo al crear.

**Architecture:** Sin cambio de esquema. `MilestoneDiaryBody` reordena la hoja. `MilestoneParticipantsSection` quita la estrella y marca protagonista con pulsación larga y un aro de tinta. El recorte del lugar es un widget nuevo, `MilestonePlaceMap`, que pinta teselas sepia, el contorno guardado y la chincheta; sin teselas dibuja contorno y chincheta sobre el papel. El contorno se sigue pidiendo al elegir el lugar y, si falta, una vez al abrir la hoja.

**Tech Stack:** Flutter, flutter_map 8.3.0, Nominatim/`http`, `flutter_test`. Flutter: `/home/fernandoadmin/development/flutter/bin/flutter`.

**Spec:** `docs/superpowers/specs/2026-12-23-hoja-hito-orden-personas-mapa-design.md`

## Global Constraints

- Rama `rediseno-tinta-papel`. No tocar flags de Supabase/Drive, Gradle ni `android/local.properties`.
- Sin cambio de esquema Isar. Los hitos existentes se abren con el orden nuevo.
- Título obligatorio. La fila del hito sigue diciendo **Dónde**.
- Nominatim: máximo 1 petición/s; User-Agent `kLifeTimeOsmUserAgent`.
- Copy de borrado: «¿Seguro? Esta acción no se puede deshacer.»
- Verificar con `flutter analyze --no-pub` en los archivos tocados.
- No hacer commit salvo que Fernando lo pida.

## Review Focus

- **Guardar antes de que llegue el contorno:** el hito se guarda igual y la hoja lo pide al abrirse. El test actual `guardar no espera a un contorno que no responde` sigue pasando. Test de hoja en Task 3.
- **Sin red y con contorno guardado:** papel, contorno y chincheta, sin teselas. Test en Task 4.
- **Coordenadas sin contorno:** solo la dirección, sin mapa vacío. Test en Task 4.
- **Toque corto en la hoja:** abre la ficha y no cambia protagonistas. Test en Task 2.
- **Hito ya guardado que incluye al usuario:** la hoja lo sigue mostrando. Test en Task 2.

---

## File Map

| Acción | Ruta |
|---|---|
| Crear | `lib/features/milestones/presentation/widgets/milestone_place_map.dart` |
| Crear | `test/features/milestones/presentation/widgets/milestone_place_map_test.dart` |
| Crear | `test/features/milestones/presentation/widgets/milestone_participants_section_test.dart` |
| Modificar | `lib/features/milestones/presentation/pages/milestone_detail_page.dart` |
| Modificar | `lib/features/milestones/presentation/widgets/milestone_form_sections.dart` |
| Modificar | `lib/features/milestones/presentation/pages/add_milestone_page.dart` |
| Modificar | `lib/core/services/place_autocomplete_service.dart` |
| Modificar | `test/features/milestones/presentation/pages/milestone_detail_page_test.dart` |
| Modificar | `test/features/milestones/presentation/pages/milestone_diary_navigation_test.dart` |
| Modificar | `test/core/services/place_contour_fetch_test.dart` |

---

### Task 1: Orden de la hoja

**Files:**
- Modify: `lib/features/milestones/presentation/pages/milestone_detail_page.dart`
- Modify: `test/features/milestones/presentation/pages/milestone_detail_page_test.dart`

**Interfaces:**
- Consumes: `MilestoneDiaryBody`, `formatMilestoneDateLabel`, `formatTimelineDayMonth`
- Produces: la hoja pinta, en este orden vertical, título, personas, relato, bloque de lugar, fotos, voces, tipo y etiquetas. La fecha va en la misma fila que el título, a la derecha.

- [ ] **Step 1: Write the failing test**

En `milestone_detail_page_test.dart`, sustituir `la hoja muestra fecha, título, relato y voz en ese orden` por `la hoja pone la fecha a la derecha del título y el relato antes de la voz`:

```dart
testWidgets('la hoja pone la fecha a la derecha del título y el relato antes de la voz',
    (tester) async {
  final milestone = Milestone(
    id: 'diary-1',
    userId: 'u1',
    title: 'Cena en casa',
    description: 'Fue una noche larga.',
    eventDate: DateTime(2026, 4, 26),
    createdAt: DateTime(2026, 4, 26),
    locationName: 'Cabrales',
    voiceNotes: const [
      MilestoneVoiceNote(path: '/tmp/diary.m4a', durationMs: 2000),
    ],
  );
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: MilestoneDiaryBody(milestone: milestone)),
    ),
  );

  final title = tester.getTopLeft(find.text('Cena en casa'));
  final date = tester.getTopLeft(find.text('26 abril'));
  final story = tester.getTopLeft(find.text('Fue una noche larga.'));
  final place = tester.getTopLeft(find.text('Cabrales'));
  final voice = tester.getTopLeft(find.byTooltip('Escuchar'));
  expect(date.dy, title.dy);
  expect(date.dx, greaterThan(title.dx));
  expect(title.dy, lessThan(story.dy));
  expect(story.dy, lessThan(place.dy));
  expect(place.dy, lessThan(voice.dy));
});
```

La fecha de día en la hoja pasa a `26 abril` (`formatTimelineDayMonth`). La precisión `year` sigue mostrando `Hacia 2026`.

- [ ] **Step 2: Run test to verify it fails**

Run: `/home/fernandoadmin/development/flutter/bin/flutter test --no-pub test/features/milestones/presentation/pages/milestone_detail_page_test.dart --name "la hoja pone la fecha"`

Expected: FAIL. Hoy la fecha está encima del título y el texto es `26 / 04 / 2026`.

- [ ] **Step 3: Reorder `MilestoneDiaryBody`**

En `milestone_detail_page.dart`:

- Fila: título a la izquierda (`AppTheme.milestoneTitle`), fecha a la derecha. Día: `formatTimelineDayMonth`. Año: `formatMilestoneDateLabel`.
- Debajo: personas, si hay `participantIds`.
- Después: relato.
- Después: bloque de lugar (silueta actual y dirección; Task 4 cambia la silueta por el mapa).
- Después: fotos y vídeos, o la miniatura de Drive.
- Después: voces.
- Al final: `MilestoneCategoryChip` y etiquetas.
- Si falta una pieza, no dejar hueco.
- El badge de sincronización, si hay `AuthCubit`, queda en la fila del título, no entre el título y las personas.
- **Editar**, **Compartir** y el visor no cambian.

- [ ] **Step 4: Run test to verify it passes**

Run: `/home/fernandoadmin/development/flutter/bin/flutter test --no-pub test/features/milestones/presentation/pages/milestone_detail_page_test.dart`

Expected: PASS. Actualizar `sin coordenadas muestra la dirección y no el contorno` y `el contorno del diario cita a OpenStreetMap` solo si el nuevo orden les cambia un finder. La cita OSM sigue visible mientras exista el bloque de lugar.

---

### Task 2: Personas, sin alta automática y protagonista por pulsación larga

**Files:**
- Modify: `lib/features/milestones/presentation/widgets/milestone_form_sections.dart`
- Modify: `lib/features/milestones/presentation/pages/add_milestone_page.dart`
- Modify: `lib/features/milestones/presentation/pages/milestone_detail_page.dart`
- Create: `test/features/milestones/presentation/widgets/milestone_participants_section_test.dart`
- Modify: `test/features/milestones/presentation/pages/milestone_diary_navigation_test.dart`
- Modify: `test/features/milestones/presentation/pages/milestone_detail_page_test.dart`

**Interfaces:**
- Consumes: `MilestoneParticipantsSection`, `PersonCircleAvatar`, `_bootstrapSelfFromProfile`
- Produces:
  - `MilestoneParticipantsSection` sin `Icons.star`. La **X** sigue llamando `onRemove`. `onLongPress` sobre la persona llama `onToggleProtagonist`.
  - Protagonista: `PersonCircleAvatar` con `borderWidth: 2` y `borderColor: AppTheme.ink`.
  - Crear un hito ya no llama a `_bootstrapSelfFromProfile`.

- [ ] **Step 1: Write the failing tests**

`milestone_participants_section_test.dart`:

```dart
testWidgets('no hay estrella, la X quita y la pulsación larga marca protagonista',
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
  final avatar = tester.widget<PersonCircleAvatar>(find.byType(PersonCircleAvatar));
  expect(avatar.borderWidth, 2);
  expect(avatar.borderColor, AppTheme.ink);
});
```

En `milestone_diary_navigation_test.dart`, con `getRootUser` devolviendo una persona `isMe` llamada `Fernando`:

```dart
testWidgets('crear un hito no añade al usuario solo', (tester) async {
  await tester.pumpWidget(_app(const AddMilestonePage(), auth));
  await tester.pumpAndSettle();
  expect(find.text('Fernando'), findsNothing);
});
```

El `setUp` actual deja `getRootUser` en null. Este test registra su propio mock que sí devuelve a Fernando.

En `milestone_detail_page_test.dart`, registrar `IsarPersonDataSource` y `PeopleFacesRevisionNotifier` como hace el test de navegación, con `fetchByIds` devolviendo a Fernando:

```dart
testWidgets('la hoja muestra a las personas entre el título y el relato',
    (tester) async {
  // milestone title 'Cena en casa', description 'Fue una noche larga.',
  // participantIds ['me'], protagonistIds ['me']
  // fetchByIds returns PersonCollection id me, name Fernando
  final titleY = tester.getTopLeft(find.text('Cena en casa')).dy;
  final personY = tester.getTopLeft(find.text('Fernando')).dy;
  final storyY = tester.getTopLeft(find.text('Fue una noche larga.')).dy;
  expect(titleY, lessThan(personY));
  expect(personY, lessThan(storyY));
  final avatar = tester.widget<PersonCircleAvatar>(find.byType(PersonCircleAvatar));
  expect(avatar.borderColor, AppTheme.ink);
});

testWidgets('un toque en la persona de la hoja no cambia protagonistas',
    (tester) async {
  // mismo montaje; tap en Fernando
  // no hay callback de protagonista en la hoja: el hito de entrada no se muta
  expect(milestone.protagonistIds, ['me']);
});
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `/home/fernandoadmin/development/flutter/bin/flutter test --no-pub test/features/milestones/presentation/widgets/milestone_participants_section_test.dart test/features/milestones/presentation/pages/milestone_diary_navigation_test.dart --name "crear un hito no añade"`

Expected: FAIL. La estrella sigue en el formulario y el alta añade al usuario raíz.

- [ ] **Step 3: Implement**

- Quitar de `_ParticipantChip` el botón `Icons.star`.
- Envolver la persona en `GestureDetector(onLongPress: enabled ? onToggleProtagonist : null)`.
- Si `isProtagonist`, pasar a `PersonAvatarBadge` / `PersonCircleAvatar` el aro `borderWidth: 2`, `borderColor: AppTheme.ink`. Si `PersonAvatarBadge` no acepta borde, añadir `borderWidth` y `borderColor` opcionales y reenviarlos.
- La **X** se queda.
- En `_CreateMilestoneView.initState`, quitar la llamada a `_bootstrapSelfFromProfile`. No borrar personas de hitos ya guardados. Editar no añade al usuario si no estaba.
- En `_PeopleFacesRow` de la hoja, el protagonista usa el mismo aro de tinta. El toque sigue abriendo `showPersonDetailSheet`. Sin pulsación larga en la hoja.

- [ ] **Step 4: Run tests to verify they pass**

Run: `/home/fernandoadmin/development/flutter/bin/flutter test --no-pub test/features/milestones/presentation/widgets/milestone_participants_section_test.dart test/features/milestones/presentation/pages/milestone_detail_page_test.dart test/features/milestones/presentation/pages/milestone_diary_navigation_test.dart`

Expected: PASS.

---

### Task 3: El contorno llega y se guarda

**Files:**
- Modify: `lib/core/services/place_autocomplete_service.dart`
- Modify: `lib/features/milestones/presentation/pages/add_milestone_page.dart`
- Modify: `lib/features/milestones/presentation/pages/milestone_detail_page.dart`
- Modify: `test/core/services/place_contour_fetch_test.dart`
- Modify: `test/features/milestones/presentation/pages/milestone_diary_navigation_test.dart`

**Interfaces:**
- Consumes: `PlaceAutocompleteService.fetchContour`, `reverse`, `milestoneNeedsContourFetch`
- Produces:
  - `reverse` copia `osmType` y `osmId` cuando Nominatim los trae.
  - `fetchContour` espera hasta 20 segundos el conjunto de peticiones, sin bloquear el guardado.
  - Un timeout o un fallo de red devuelve null y no guarda un contorno vacío.
  - La hoja, si `milestoneNeedsContourFetch` es true, pide el contorno y llama `updateMilestoneContour`.

- [ ] **Step 1: Write the failing tests**

En `place_contour_fetch_test.dart`:

```dart
test('reverse copia el tipo y el id OSM', () async {
  final client = MockClient((request) async {
    return http.Response(
      jsonEncode({
        'display_name': 'Cabrales, Asturias, España',
        'osm_type': 'relation',
        'osm_id': 123,
        'address': {'municipality': 'Cabrales', 'country': 'España'},
      }),
      200,
      headers: {'content-type': 'application/json'},
    );
  });
  // El servicio usa Nominatim para reverse y cae a HTTP si falla.
  // Forzar el camino HTTP haciendo que el cliente Nominatim no aplique:
  // el test llama a reverse y espera osmType == 'relation' y osmId == 123.
});
```

Si `reverse` del paquete no usa el `httpClient` inyectado, el test cubre `_reverseViaHttp` provocando el fallback: respuesta HTML en el primer intento no está bajo control del mock. En ese caso, extraer el parseo a una función visible para el test, `milestoneLocationFromNominatimJson(Map<String, dynamic> json, {required double fallbackLat, required double fallbackLon})`, y afirmar sobre esa función:

```dart
final place = milestoneLocationFromNominatimJson(
  {
    'display_name': 'Cabrales, Asturias, España',
    'osm_type': 'relation',
    'osm_id': 123,
  },
  fallbackLat: 43.3,
  fallbackLon: -4.8,
);
expect(place!.osmType, 'relation');
expect(place.osmId, 123);
```

`_placeToLocation` y `_jsonToLocation` pasan a usar esa función o a copiar los mismos campos. `search` ya copia `p.osmType` y `p.osmId`.

En `milestone_diary_navigation_test.dart`:

```dart
testWidgets('al abrir un hito con punto y sin contorno, la hoja lo guarda',
    (tester) async {
  // repo con milestone latitude 43.3, longitude -4.8, contour null
  // PlaceAutocompleteService no se inyecta en MilestoneDetailPage hoy.
  // El test afirma el predicado y el repositorio en memoria:
});
```

`MilestoneDetailPage` construye `PlaceAutocompleteService()` dentro de `_backfillContour`. Para el test, añadir el parámetro opcional `PlaceAutocompleteService? placeService` a `MilestoneDetailPage` y a `_DetailScaffold`, igual que `AddMilestonePage.placeService`. El mock devuelve un polígono de Cabrales. Tras `pumpAndSettle`:

```dart
expect(repo.items.single.contour, isNotNull);
expect(repo.items.single.contour!.hasRing, isTrue);
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `/home/fernandoadmin/development/flutter/bin/flutter test --no-pub test/core/services/place_contour_fetch_test.dart test/features/milestones/presentation/pages/milestone_diary_navigation_test.dart --name "al abrir un hito con punto"`

Expected: FAIL. `reverse` no copia el id OSM y la hoja no acepta `placeService`.

- [ ] **Step 3: Implement**

- Copiar `osm_type` y `osm_id` en el reverse, también en el fallback HTTP. `osm_id` puede venir como int o como string numérico.
- Subir el timeout de `fetchContour` de 8 a 20 segundos. El guardado sigue sin esperar: si `_readyContour` es null, se guarda sin contorno.
- En edición, al reconstruir `_pickedPlace` desde el hito, no hace falta inventar ids OSM. El reverse por coordenadas sigue pidiendo el municipio en zoom 10.
- `MilestoneDetailPage` usa `widget.placeService ?? PlaceAutocompleteService()`.
- Un fetch null no escribe contorno. Un fetch con anillo vacío y nombre `''` sí se guarda, para no repetir la petición.
- No cambiar el límite de una petición por segundo.

- [ ] **Step 4: Run tests to verify they pass**

Run: `/home/fernandoadmin/development/flutter/bin/flutter test --no-pub test/core/services/place_contour_fetch_test.dart test/features/milestones/presentation/pages/milestone_diary_navigation_test.dart`

Expected: PASS, incluido `guardar no espera a un contorno que no responde`.

---

### Task 4: Mapa sepia con contorno y chincheta

**Files:**
- Create: `lib/features/milestones/presentation/widgets/milestone_place_map.dart`
- Create: `test/features/milestones/presentation/widgets/milestone_place_map_test.dart`
- Modify: `lib/features/milestones/presentation/pages/milestone_detail_page.dart`
- Modify: `test/features/milestones/presentation/pages/milestone_detail_page_test.dart`

**Interfaces:**
- Consumes: `MilestoneContour`, `lifetimeOsmTileHeaders()`, `OsmAttribution` o el texto `© OpenStreetMap`
- Produces:

```dart
class MilestonePlaceMap extends StatelessWidget {
  const MilestonePlaceMap({
    super.key,
    required this.latitude,
    required this.longitude,
    required this.contour,
    this.showTiles = true,
  });

  final double latitude;
  final double longitude;
  final MilestoneContour contour;
  final bool showTiles;
}
```

Altura 188. No interactivo. Con teselas: `FlutterMap` encuadrado al anillo, filtro sepia, polígono del contorno, chincheta en el punto, atribución `© OpenStreetMap`. Sin teselas, o si `showTiles` es false: papel, el mismo anillo y la chincheta, sin `FlutterMap`.

- [ ] **Step 1: Write the failing tests**

```dart
testWidgets('sin teselas dibuja contorno y chincheta sobre el papel',
    (tester) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MilestonePlaceMap(
          latitude: 43.3,
          longitude: -4.8,
          showTiles: false,
          contour: const MilestoneContour(
            name: 'Cabrales',
            ring: [
              ContourPoint(latitude: 43.30, longitude: -4.82),
              ContourPoint(latitude: 43.32, longitude: -4.80),
              ContourPoint(latitude: 43.29, longitude: -4.78),
            ],
          ),
        ),
      ),
    ),
  );
  expect(find.byType(FlutterMap), findsNothing);
  expect(find.byIcon(Icons.location_on), findsOneWidget);
  expect(find.byType(CustomPaint), findsWidgets);
});

testWidgets('con teselas el recorte lleva mapa, chincheta y cita OSM',
    (tester) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MilestonePlaceMap(
          latitude: 43.3,
          longitude: -4.8,
          contour: const MilestoneContour(
            name: 'Cabrales',
            ring: [
              ContourPoint(latitude: 43.30, longitude: -4.82),
              ContourPoint(latitude: 43.32, longitude: -4.80),
              ContourPoint(latitude: 43.29, longitude: -4.78),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  expect(find.byType(FlutterMap), findsOneWidget);
  expect(find.byIcon(Icons.location_on), findsOneWidget);
  expect(find.text('© OpenStreetMap'), findsOneWidget);
  expect(tester.takeException(), isNull);
});
```

En `milestone_detail_page_test.dart`:

```dart
testWidgets('con contorno la hoja muestra el mapa del lugar', (tester) async {
  // milestone con coordenadas y anillo de 3 puntos
  expect(find.byType(MilestonePlaceMap), findsOneWidget);
  expect(find.text('© OpenStreetMap'), findsOneWidget);
});

testWidgets('con coordenadas y sin contorno solo muestra la dirección',
    (tester) async {
  // latitude/longitude y contour null o anillo vacío
  expect(find.byType(MilestonePlaceMap), findsNothing);
  expect(find.text('Cabrales'), findsOneWidget);
});
```

Sustituir `el contorno del diario cita a OpenStreetMap` por el primero de estos dos, para no dejar dos tests del mismo hecho.

- [ ] **Step 2: Run tests to verify they fail**

Run: `/home/fernandoadmin/development/flutter/bin/flutter test --no-pub test/features/milestones/presentation/widgets/milestone_place_map_test.dart`

Expected: FAIL. `MilestonePlaceMap` no existe.

- [ ] **Step 3: Implement `MilestonePlaceMap` and use it in the diary**

- Encuadre: `CameraFit.bounds` sobre el anillo, padding 16. El zoom fijo 15 no sirve: el municipio quedaría fuera.
- Teselas: `https://tile.openstreetmap.org/{z}/{x}/{y}.png`, `lifetimeOsmTileHeaders()`, `userAgentPackageName: 'com.mosansoft.lifetime'`.
- Sepia: `ColorFiltered` con matriz que lleva el mapa a tonos de `AppTheme.sepia`. El filtro cubre solo las teselas, no la chincheta.
- Contorno: `PolygonLayer` con borde `AppTheme.ink` y relleno al 8 %.
- Chincheta: `Icons.location_on`, color `AppTheme.ink`.
- `InteractiveFlag.none`.
- `MilestoneDiaryBody` muestra `MilestonePlaceMap` solo si hay coordenadas y `contour.hasRing`. Debajo, la dirección. El toque de la dirección sigue abriendo `showLocationMapModal`.
- En tests de la hoja, `MilestoneDiaryBody` puede dejar `showTiles` en true. El test de papel usa `MilestonePlaceMap(showTiles: false)` directamente.
- `MilestoneContourView` puede seguir existiendo para el dibujo sin teselas. Si el mapa nuevo ya pinta ese caso, la hoja deja de usar `MilestoneContourView`.

- [ ] **Step 4: Run tests and analyze**

Run: `/home/fernandoadmin/development/flutter/bin/flutter test --no-pub test/features/milestones/presentation/widgets/milestone_place_map_test.dart test/features/milestones/presentation/pages/milestone_detail_page_test.dart test/features/milestones/presentation/widgets/milestone_contour_view_test.dart`

Expected: PASS.

Run: `/home/fernandoadmin/development/flutter/bin/flutter analyze --no-pub lib/features/milestones/presentation/pages/milestone_detail_page.dart lib/features/milestones/presentation/pages/add_milestone_page.dart lib/features/milestones/presentation/widgets/milestone_form_sections.dart lib/features/milestones/presentation/widgets/milestone_place_map.dart lib/core/services/place_autocomplete_service.dart`

Expected: sin errores nuevos. Los `info` de deprecación que ya existían no bloquean.

- [ ] **Step 5: Full suite**

Run: `/home/fernandoadmin/development/flutter/bin/flutter test --no-pub`

Expected: PASS.
