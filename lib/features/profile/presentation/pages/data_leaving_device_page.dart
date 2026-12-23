import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

const kDataLeavingDeviceTitle = 'Qué datos salen del móvil';

/// Detalle de lo que sale del dispositivo. El onboarding solo muestra el resumen.
const kDataLeavingDeviceBody =
    'Tu bitácora se guarda en este dispositivo. No hace falta cuenta. '
    'Al abrir el mapa, OpenStreetMap recibe la zona que estás viendo. '
    'La búsqueda de lugares envía a OpenStreetMap el texto cuando pulsas «Buscar», '
    'y al confirmar un punto en el mapa envía esas coordenadas. '
    'Si abres un lugar guardado que no tiene dirección, también se envían sus coordenadas. '
    'Al guardar un hito con lugar, y al abrir un hito antiguo con coordenadas y sin contorno, '
    'esas coordenadas se envían a OpenStreetMap para dibujar la zona. '
    'La ubicación del teléfono se usa si pulsas «Usar ubicación actual», '
    'si centras el mapa de hitos en tu posición, o si pulsas el botón de posición '
    'en el selector del mapa. En «Usar ubicación actual», las coordenadas pueden '
    'enviarse al servicio de ubicación del sistema para obtener el nombre del lugar. '
    'Drive y la sincronización en la nube están desactivados. '
    'En Android, la copia en la nube no incluye la bitácora. '
    'La transferencia a otro dispositivo incluye la base de datos y las fotos de personas. '
    'Las fotos, los vídeos y las voces de los hitos no entran en esa transferencia. '
    'En iPhone, la copia de iCloud del dispositivo incluye la bitácora.';

class DataLeavingDevicePage extends StatelessWidget {
  const DataLeavingDevicePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.cream,
      appBar: AppBar(title: const Text(kDataLeavingDeviceTitle)),
      body: const SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(28, 24, 28, 32),
        child: Text(
          kDataLeavingDeviceBody,
          style: AppTheme.ui,
        ),
      ),
    );
  }
}
