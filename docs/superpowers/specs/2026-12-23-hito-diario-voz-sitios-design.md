# Hito como diario, varias voces y Mis sitios

Fecha: 2026-12-23
Rama: `rediseno-tinta-papel`

## Intención

Quien escribe un hito tiene que ver que está grabando, poder dejar varias notas de voz, elegir y corregir el lugar sin un guardado prematuro, y leer el hito como una hoja de diario. La misma hoja se abre al guardar y al entrar desde la bitácora.

## Qué queda decidido

### Grabación

- Al pulsar **Grabar** se abre una hoja modal discreta: «Grabando», el tiempo y un botón **Detener**.
- La hoja no se cierra tocando fuera.
- **Detener** termina la toma y la añade a la lista del formulario.
- Si se interrumpe la grabación sin cancelar el hito (por ejemplo al pasar a segundo plano), se para y esa toma queda en la lista del formulario.
- **Cancelar** el hito a mitad de una toma: se para y se tira esa toma junto con el borrador entero.
- Se pueden grabar varias notas, como las fotos y los vídeos. Cada una se escucha y se borra por separado.
- El permiso de micrófono se pide en el primer uso. Sin transcripción ni servicios externos.
- Los hitos que ya tienen `voiceNotePath` siguen mostrando esa nota como la primera de la lista.

### Lugar

- El primer toque en **Dónde**, sin sitio elegido, abre el buscador. Debajo: **Seleccionar en el mapa** y **Usar ubicación actual**.
- **Guardar en Mis sitios** no aparece en ese buscador vacío.
- Cuando el hito ya tiene lugar, pulsar la fila muestra el punto en el mapa y la dirección, con **Editar**.
- **Editar** abre el buscador con la dirección actual en el campo, más la opción de buscar en el mapa.
- Cuando ya hay un lugar elegido, aparece **Guardar en Mis sitios**.
- El listado guardado se llama **Mis sitios** en el formulario, en los avisos y en Ajustes. La fila del hito sigue diciendo **Dónde**.
- La búsqueda a Nominatim sigue siendo al pulsar **Buscar**, máximo una petición por segundo, con el User-Agent propio.

### Hoja del hito

- Tras **Guardar** o **Actualizar** se abre la hoja del hito, no se vuelve directo a la bitácora.
- La misma hoja se abre al tocar un hito en la bitácora.
- Orden: fecha arriba, título, relato, fotos y vídeos, grabaciones, personas en círculos con nombre, mapa enmarcado con el contorno y la dirección.
- Arriba: **Editar**. **Compartir** se queda en la hoja.
- Dentro de editar: **Eliminar**, con la confirmación actual («¿Seguro? Esta acción no se puede deshacer.»).
- El mapa de la hoja es un recorte del contorno, no un mapa interactivo de teselas con un pin como vista principal.
- Contorno: el del municipio del punto. Si el sitio elegido ya es una zona con forma propia (concejo, parque, límite administrativo), se usa ese contorno.
- El contorno simplificado se guarda con el hito para abrir la hoja sin red.
- Sin coordenadas, o si no hay contorno, solo la dirección.
- El título sigue siendo obligatorio para guardar.
- La hoja conserva las funciones actuales que no cambian de sitio: visor de fotos y vídeos a pantalla completa, categoría, etiquetas y marca de protagonista. Decisión del constructor, alineada con el brief de conservar funciones.
- Al abrir un hito antiguo con coordenadas y sin contorno guardado, se pide el contorno una vez y se guarda. Si no hay red, se muestra la dirección hasta una apertura posterior con red. Decisión del constructor.
- **Guardar en Mis sitios** aparece en la vista del lugar ya elegido, junto al mapa del punto. No aparece en el buscador inicial. Decisión del constructor, a partir de «cuando se seleccione una ubicación».

## Modelo

Cambio aditivo en Isar. Los hitos existentes se abren igual.

- Lista embebida de notas de voz: ruta local y duración en milisegundos. Los campos actuales `voiceNotePath` y `voiceNoteDurationMs` se siguen leyendo; al guardar un hito viejo, esa nota pasa a la lista.
- Contorno: polígono simplificado (anillo de coordenadas) y, si hace falta, el nombre de la zona dibujada.
- Los archivos de voz viven en la carpeta de medios del hito, con nombre propio por toma. Borrar el hito borra esa carpeta, como ahora.
- Exportación JSON y ZIP incluyen todas las voces y el contorno. La importación de copias antiguas con una sola `voice_note_path` sigue funcionando.
- No se tocan flags de Supabase/Drive, Gradle ni `android/local.properties`.

## Red

Pedir el contorno es una consulta más a Nominatim, con el mismo límite de una por segundo y el mismo User-Agent. Se hace al elegir o cambiar el lugar. En hitos antiguos sin contorno, se pide una vez al abrir la hoja y se guarda. Si falla, el hito se guarda igual y la hoja muestra la dirección.

## Enfoques considerados

1. **Por fases:** grabación y voces, luego lugar y nombre, luego la hoja. Más fácil de probar por partes.
2. **Todo junto:** un solo cambio con las tres piezas. Elegido por Fernando. Se prueba en el teléfono al terminar.
3. **Pedir el contorno al abrir la hoja, sin guardarlo:** descartado. La hoja tiene que verse sin red.

## Fuera de alcance

- Transcripción de voz.
- Mapa interactivo como vista principal de la hoja.
- Cambiar el esquema de personas, categorías o sincronización en la nube.
- Renombrar la fila **Dónde**.

## Criterio de hecho

- Grabar muestra la hoja con **Detener**. Si la grabación se interrumpe sin cancelar el hito, la toma queda en el borrador. **Cancelar** a mitad de toma la tira.
- Un hito puede tener varias notas; un hito viejo con una nota la sigue reproduciendo.
- El buscador inicial no ofrece guardar en Mis sitios; con lugar elegido, la fila abre el mapa del punto y **Editar** vuelve al buscador.
- Ajustes y los textos de favoritos dicen **Mis sitios**.
- Guardar abre la hoja de diario; desde la bitácora se abre la misma hoja; eliminar está dentro de editar, con confirmación.
- Con contorno guardado, la hoja dibuja la silueta sin red.
- `flutter analyze --no-pub` en los archivos tocados y tests de voces múltiples, lectura de la nota antigua, nombre Mis sitios y dibujo del contorno guardado.

## Decisiones del constructor

Estas no cambian lo acordado:

- Nombres de widgets y archivos nuevos.
- Simplificar el polígono a un número acotado de puntos para Isar y el dibujo.
- Zoom de Nominatim para pedir el municipio, mientras el resultado sea el límite municipal o la zona elegida.
- Tras guardar, la hoja sustituye al formulario; al volver, la bitácora se recarga.
