import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../injection_container.dart';
import '../../../milestones/presentation/bloc/map_cubit.dart';
import '../../../milestones/presentation/bloc/milestone_timeline_cubit.dart';
import '../../../milestones/presentation/pages/map_tab_page.dart';
import '../../../milestones/presentation/pages/timeline_page.dart';
import '../../../settings/presentation/bloc/people_cubit.dart';
import '../../../settings/presentation/pages/manage_people_page.dart';
import '../../../settings/presentation/pages/settings_page.dart';

/// Shell principal con [NavigationBar] de 4 destinos.
class MainShellPage extends StatefulWidget {
  const MainShellPage({super.key});

  @override
  State<MainShellPage> createState() => _MainShellPageState();
}

class _MainShellPageState extends State<MainShellPage> {
  int _index = 0;

  late final MilestoneTimelineCubit _timelineCubit;
  late final MapCubit _mapCubit;
  late final PeopleCubit _peopleCubit;

  @override
  void initState() {
    super.initState();
    _timelineCubit = sl<MilestoneTimelineCubit>()..loadTimeline();
    _mapCubit = sl<MapCubit>()..loadMap();
    _peopleCubit = sl<PeopleCubit>()..bootstrap();
  }

  @override
  void dispose() {
    _timelineCubit.close();
    _mapCubit.close();
    _peopleCubit.close();
    super.dispose();
  }

  void _onDestinationSelected(int index) {
    setState(() => _index = index);
    switch (index) {
      case 0:
        _timelineCubit.refreshTimeline();
      case 1:
        _mapCubit.refreshMap();
      case 2:
        _peopleCubit.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<MilestoneTimelineCubit>.value(value: _timelineCubit),
        BlocProvider<MapCubit>.value(value: _mapCubit),
        BlocProvider<PeopleCubit>.value(value: _peopleCubit),
      ],
      child: Scaffold(
        body: IndexedStack(
          index: _index,
          children: const [
            TimelinePage(provideCubit: false),
            MapTabPage(),
            ManagePeoplePage(),
            SettingsPage(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _onDestinationSelected,
          backgroundColor: AppTheme.cream,
          indicatorColor: AppTheme.navy.withValues(alpha: 0.14),
          surfaceTintColor: Colors.transparent,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.auto_stories_outlined),
              selectedIcon: Icon(Icons.auto_stories),
              label: 'Timeline',
            ),
            NavigationDestination(
              icon: Icon(Icons.map_outlined),
              selectedIcon: Icon(Icons.map),
              label: 'Mapa',
            ),
            NavigationDestination(
              icon: Icon(Icons.groups_outlined),
              selectedIcon: Icon(Icons.groups),
              label: 'Personas',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Ajustes',
            ),
          ],
        ),
      ),
    );
  }
}
