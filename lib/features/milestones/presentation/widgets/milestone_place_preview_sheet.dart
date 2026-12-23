import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/models/milestone_location_data.dart';
import '../../../../core/services/osm_identity.dart';
import '../../../../core/theme/app_theme.dart';
import 'osm_attribution.dart';

enum PlacePreviewAction { edit, saveToMySites, clear }

/// Vista del lugar ya elegido: punto en el mapa, Editar y guardar en Mis sitios.
Future<PlacePreviewAction?> showMilestonePlacePreviewSheet({
  required BuildContext context,
  required MilestoneLocationData place,
  required bool canSaveToMySites,
}) {
  return showModalBottomSheet<PlacePreviewAction>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.paper,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppTheme.radiusSheet),
      ),
    ),
    builder: (ctx) {
      final lat = place.latitude;
      final lon = place.longitude;
      final hasPoint = lat != null && lon != null;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.spaceMd,
            AppTheme.spaceMd,
            AppTheme.spaceMd,
            AppTheme.spaceLg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(place.name, style: AppTheme.milestoneTitle),
              if (hasPoint) ...[
                const SizedBox(height: AppTheme.spaceMd),
                SizedBox(
                  height: 220,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppTheme.radius),
                    child: FlutterMap(
                      options: MapOptions(
                        initialCenter: LatLng(lat, lon),
                        initialZoom: 15,
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.none,
                        ),
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.mosansoft.lifetime',
                          tileProvider: NetworkTileProvider(
                            headers: lifetimeOsmTileHeaders(),
                          ),
                        ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: LatLng(lat, lon),
                              width: 40,
                              height: 40,
                              child: const Icon(
                                Icons.location_on,
                                color: AppTheme.ink,
                                size: 36,
                              ),
                            ),
                          ],
                        ),
                        const OsmAttribution(),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppTheme.spaceMd),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, PlacePreviewAction.edit),
                child: const Text('Editar'),
              ),
              if (canSaveToMySites)
                TextButton(
                  onPressed: () =>
                      Navigator.pop(ctx, PlacePreviewAction.saveToMySites),
                  child: const Text('Guardar en Mis sitios'),
                ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, PlacePreviewAction.clear),
                child: const Text('Quitar'),
              ),
            ],
          ),
        ),
      );
    },
  );
}
