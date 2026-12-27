# Hoja del hito: orden, personas y mapa sepia

Fecha: 2026-12-23
Rama: `rediseno-tinta-papel`

## Intención

La hoja del hito se lee como una página de diario: primero el título y con quién fue, luego el relato y el lugar. Marcar protagonistas tiene que verse, y el municipio tiene que reconocerse en un recorte de mapa.

## Qué queda decidido

### Orden de la hoja

La misma hoja se abre al guardar y al entrar desde la bitácora.

```
Título del hito                 12 julio
Personas
Relato
Mapa sepia con contorno y chincheta
Fotos y vídeos
Notas de voz
Tipo y etiquetas
```

- El título va a la izquierda y la fecha a la derecha, en la misma línea.
- Las personas van debajo del título, en círculos con nombre.
- El relato va después de las personas.
- El mapa va después del relato.
- Fotos y vídeos, notas de voz, tipo y etiquetas van debajo, en ese orden.
- Si falta una pieza, el resto sube. No se deja un hueco.
- **Editar** y **Compartir** siguen arriba. **Eliminar** sigue dentro de editar, con «¿Seguro? Esta acción no se puede deshacer.»
- Se conservan el visor de fotos y vídeos a pantalla completa, la categoría y las etiquetas.

### Personas

- Al crear un hito, el usuario ya no se añade solo, ni como participante ni como protagonista. Puede añadirse a mano.
- Los hitos ya guardados no se modifican: si el usuario ya figura, sigue figurando.
- En el formulario, la **X** para quitar a una persona se queda.
- La estrella de protagonista sale del formulario.
- Una pulsación larga sobre la persona marca o quita protagonista.
- El protagonista lleva un aro visible en el formulario y en la hoja. Sin ese aro no se distingue.
- En la hoja, tocar la persona sigue abriendo su ficha. La pulsación larga para marcar protagonista es del formulario, al crear o editar.

### Mapa

- El lugar de la hoja es un recorte de mapa en tono sepia, no interactivo.
- Encima: el contorno del municipio, o de la zona si el sitio elegido ya es un área, y una chincheta en el punto.
- Debajo, la dirección. Tocarla sigue abriendo el mapa del punto.
- El contorno simplificado se guarda con el hito.
- Al elegir o cambiar el lugar, el contorno se pide y se guarda con el hito. Si al guardar aún no ha llegado, la hoja lo pide una vez al abrirse y lo guarda.
- Sin red, si el contorno ya está guardado, se dibuja el contorno y la chincheta sobre el papel, sin teselas. Si no hay contorno, solo la dirección.
- Sin coordenadas, no hay mapa.
- Las teselas siguen siendo de OpenStreetMap, con la atribución visible y el mismo User-Agent.
- La petición del contorno sigue el límite de una por segundo.

## Modelo

Sin cambio de esquema. Personas, protagonistas, coordenadas y contorno ya existen. Los hitos antiguos se abren con el orden nuevo.

No se tocan flags de Supabase/Drive, Gradle ni `android/local.properties`.

## Enfoques considerados

1. **Solo reordenar y dejar la silueta:** descartado. El municipio no se reconoce sin el mapa.
2. **Rehacer la hoja desde cero:** descartado. El visor, las voces, compartir y editar ya funcionan.
3. **Retocar la hoja y el formulario actuales:** elegido. Cambia el orden, las personas y el recorte del lugar.

## Fuera de alcance

- Cambiar el timeline, salvo que el protagonista o la portada ya se muestren allí.
- Añadir o quitar personas desde la hoja de lectura.
- Mapa interactivo dentro de la hoja.
- Renombrar la fila **Dónde**.

## Criterio de hecho

- La hoja muestra título y fecha en la misma línea, y debajo personas, relato, mapa, fotos, voces, tipo y etiquetas.
- Un hito nuevo no incluye al usuario si no se ha añadido.
- En el formulario no hay estrella; la X quita; la pulsación larga marca protagonista y el aro se ve en el formulario y en la hoja.
- Con red, la hoja muestra el recorte sepia, el contorno y la chincheta.
- Sin red, un hito con contorno guardado muestra contorno y chincheta.
- Un lugar recién elegido acaba con contorno guardado, o la hoja lo completa al abrirse si hubo red.
- `flutter analyze --no-pub` en los archivos tocados, y tests del orden de la hoja, de no añadir al usuario solo, de la pulsación larga y del mapa con contorno.

## Decisiones del constructor

Estas no cambian lo acordado:

- El tono sepia se aplica como filtro sobre las teselas.
- El aro del protagonista usa el color de tinta de la app, no la estrella ámbar.
- La altura del recorte queda en torno a la de la silueta actual.
- Si las teselas no cargan, se usa el mismo dibujo que sin red.
