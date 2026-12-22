import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../domain/entities/milestone.dart';
import '../bloc/map_cubit.dart';
import '../widgets/error_retry_view.dart';
import 'milestones_map_page.dart';

/// Pestaña Mapa: carga hitos con coordenadas y reutiliza [MilestonesMapPage].
class MapTabPage extends StatelessWidget {
  const MapTabPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MapCubit, MapState>(
      builder: (context, state) {
        if (state is MapLoading || state is MapInitial) {
          return const Scaffold(
            backgroundColor: AppTheme.cream,
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (state is MapError) {
          return Scaffold(
            backgroundColor: AppTheme.cream,
            appBar: AppBar(
              automaticallyImplyLeading: false,
              title: const Text('Mapa'),
            ),
            body: ErrorRetryView(
              title: 'No se pudo cargar el mapa',
              message: state.message,
              onRetry: () => context.read<MapCubit>().loadMap(),
            ),
          );
        }
        final located = state is MapLoaded
            ? state.locatedMilestones
            : const <Milestone>[];
        return MilestonesMapPage(milestonesWithCoords: located);
      },
    );
  }
}
