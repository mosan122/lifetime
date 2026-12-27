import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// Atribución visible exigida por la política de teselas de OpenStreetMap.
class OsmAttribution extends StatelessWidget {
  const OsmAttribution({super.key});

  @override
  Widget build(BuildContext context) {
    return const SimpleAttributionWidget(
      source: Text('OpenStreetMap contributors'),
      alignment: Alignment.bottomLeft,
    );
  }
}
