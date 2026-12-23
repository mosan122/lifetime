import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/notifiers/people_faces_revision_notifier.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../injection_container.dart';
import '../../../../domain/entities/milestone.dart';
import '../bloc/milestone_timeline_cubit.dart';
import '../widgets/error_retry_view.dart';
import '../widgets/timeline_active_filters_bar.dart';
import '../widgets/timeline_filter_sheet.dart';
import '../widgets/complete_story_card.dart';
import '../widgets/timeline_milestone_card.dart';
import '../widgets/timeline_sync_status_indicator.dart';
import '../widgets/timeline_trail.dart';
import 'add_milestone_page.dart';

class TimelinePage extends StatelessWidget {
  const TimelinePage({super.key, this.provideCubit = true});

  /// Si es `false`, reutiliza el [MilestoneTimelineCubit] del ancestro (shell).
  final bool provideCubit;

  @override
  Widget build(BuildContext context) {
    const view = _AuthenticatedTimelineView();
    if (!provideCubit) return view;
    return BlocProvider(
      create: (_) => sl<MilestoneTimelineCubit>()..loadTimeline(),
      child: view,
    );
  }
}

class _AuthenticatedTimelineView extends StatelessWidget {
  const _AuthenticatedTimelineView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Bitácora'),
        actions: [
          BlocBuilder<MilestoneTimelineCubit, MilestoneTimelineState>(
            buildWhen: (prev, next) =>
                prev is MilestoneTimelineLoaded || next is MilestoneTimelineLoaded,
            builder: (context, state) {
              final active =
                  state is MilestoneTimelineLoaded && state.filters.isActive;
              return IconButton(
                icon: Badge(
                  isLabelVisible: active,
                  smallSize: 8,
                  child: const Icon(Icons.filter_list),
                ),
                tooltip: 'Filtrar timeline',
                onPressed: state is! MilestoneTimelineLoaded
                    ? null
                    : () async {
                        final cubit = context.read<MilestoneTimelineCubit>();
                        final result = await showTimelineFilterSheet(
                          context: context,
                          allMilestones: state.allMilestones,
                          initial: state.filters,
                        );
                        if (result != null && context.mounted) {
                          cubit.setFilters(result);
                        }
                      },
              );
            },
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TimelineSyncMediaProgressBar(),
          BlocBuilder<MilestoneTimelineCubit, MilestoneTimelineState>(
            buildWhen: (prev, next) =>
                prev is MilestoneTimelineLoaded || next is MilestoneTimelineLoaded,
            builder: (context, state) {
              if (state is! MilestoneTimelineLoaded || !state.filters.isActive) {
                return const SizedBox.shrink();
              }
              final cubit = context.read<MilestoneTimelineCubit>();
              return TimelineActiveFiltersBar(
                allMilestones: state.allMilestones,
                filters: state.filters,
                onChanged: cubit.setFilters,
              );
            },
          ),
          Expanded(
            child: BlocBuilder<MilestoneTimelineCubit, MilestoneTimelineState>(
              builder: (context, state) {
                if (state is MilestoneTimelineLoading) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (state is MilestoneTimelineLoaded) {
                  if (state.allMilestones.isEmpty) {
                    return Column(
                      children: [
                        CompleteStoryBanner(
                          onMilestonesChanged: () => context
                              .read<MilestoneTimelineCubit>()
                              .loadTimeline(),
                        ),
                        const Expanded(child: _EmptyTimeline()),
                      ],
                    );
                  }
                  if (state.milestones.isEmpty) {
                    return _EmptyFilteredTimeline(
                      onClear: () =>
                          context.read<MilestoneTimelineCubit>().clearFilters(),
                      onEditFilters: () async {
                        final cubit = context.read<MilestoneTimelineCubit>();
                        final result = await showTimelineFilterSheet(
                          context: context,
                          allMilestones: state.allMilestones,
                          initial: state.filters,
                        );
                        if (result != null && context.mounted) {
                          cubit.setFilters(result);
                        }
                      },
                    );
                  }
                  return _MilestoneList(milestones: state.milestones);
                }
                if (state is MilestoneTimelineError) {
                  return ErrorRetryView(
                    title: 'No se pudo cargar la bitácora',
                    message: state.message,
                    onRetry: () =>
                        context.read<MilestoneTimelineCubit>().loadTimeline(),
                  );
                }
                return const SizedBox.shrink();
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'timeline_add_milestone',
        tooltip: 'Nuevo hito',
        onPressed: () async {
          final cubit = context.read<MilestoneTimelineCubit>();
          final didCreate = await Navigator.push<Object?>(
            context,
            MaterialPageRoute(
              builder: (_) => AddMilestonePage(
                onLocalMilestoneChanged: cubit.loadTimeline,
              ),
            ),
          );
          if (didCreate != null) {
            cubit.loadTimeline();
          }
        },
        child: const Icon(Icons.add),
      ),
    );
  }
}

// ── List (agrupado por año, un solo sticky) ─────────────────────────────────

/// Conserva el orden del timeline (eventDate descendente) y agrupa por año.
List<(int year, List<Milestone> items)> _groupMilestonesByYear(
    List<Milestone> milestones) {
  final map = <int, List<Milestone>>{};
  for (final m in milestones) {
    final y = m.eventDate.year;
    map.putIfAbsent(y, () => []).add(m);
  }
  final years = map.keys.toList()..sort((a, b) => b.compareTo(a));
  return [for (final y in years) (y, map[y]!)];
}

class _TimelineYearHeader extends StatelessWidget {
  const _TimelineYearHeader({required this.year, required this.theme});

  final int year;
  final ThemeData theme;

  static const double height = 44;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.cream.withValues(alpha: 0.94),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceMd),
        child: TimelineYearMarker(year: year),
      ),
    );
  }
}

class _MilestoneList extends StatefulWidget {
  final List<Milestone> milestones;
  const _MilestoneList({required this.milestones});

  @override
  State<_MilestoneList> createState() => _MilestoneListState();
}

/// El año sticky solo se pinta cuando el marcador de la lista ya salió por arriba.
bool timelineShowsStickyYear(double? inListYearDy) =>
    inListYearDy != null && inListYearDy < 0;

class _MilestoneListState extends State<_MilestoneList> {
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _yearAnchorKeys = {};
  int? _stickyYear;
  bool _showStickyYear = false;

  GlobalKey _keyForYear(int year) =>
      _yearAnchorKeys.putIfAbsent(year, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_updateStickyYear);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updateStickyYear();
    });
  }

  @override
  void didUpdateWidget(covariant _MilestoneList oldWidget) {
    super.didUpdateWidget(oldWidget);
    final validYears = _groupMilestonesByYear(widget.milestones)
        .map((e) => e.$1)
        .toSet();
    _yearAnchorKeys.removeWhere((y, _) => !validYears.contains(y));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updateStickyYear();
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_updateStickyYear);
    _scrollController.dispose();
    super.dispose();
  }

  double? _yearSectionDy(int year) {
    final ctx = _yearAnchorKeys[year]?.currentContext;
    if (ctx == null) return null;
    final render = ctx.findRenderObject();
    final box = render is RenderBox ? render : null;
    if (box == null || !box.hasSize) return null;
    final viewportCtx = _scrollController.position.context.storageContext;
    final viewportBox = viewportCtx.findRenderObject() as RenderBox?;
    if (viewportBox == null || !viewportBox.hasSize) return null;
    return box.localToGlobal(Offset.zero, ancestor: viewportBox).dy;
  }

  void _updateStickyYear() {
    if (!mounted || !_scrollController.hasClients) return;
    final grouped = _groupMilestonesByYear(widget.milestones);
    if (grouped.isEmpty) return;

    // Año cuya cabecera está más cerca del borde superior (sin contar las ya
    // muy arriba del viewport).
    var activeYear = grouped.first.$1;
    var bestDy = double.negativeInfinity;

    for (final (year, _) in grouped) {
      final dy = _yearSectionDy(year);
      if (dy == null) continue;
      if (dy <= _TimelineYearHeader.height && dy > bestDy) {
        bestDy = dy;
        activeYear = year;
      }
    }

    final showSticky = timelineShowsStickyYear(_yearSectionDy(activeYear));
    if (_stickyYear != activeYear || _showStickyYear != showSticky) {
      setState(() {
        _stickyYear = activeYear;
        _showStickyYear = showSticky;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final grouped = _groupMilestonesByYear(widget.milestones);
    final stickyYear = _stickyYear ?? grouped.first.$1;

    return ListenableBuilder(
      listenable: sl<PeopleFacesRevisionNotifier>(),
      builder: (context, _) {
        final peopleDataRevision = sl<PeopleFacesRevisionNotifier>().value;
        return Stack(
          fit: StackFit.expand,
          children: [
            CustomScrollView(
              controller: _scrollController,
              slivers: [
                SliverToBoxAdapter(
                  child: CompleteStoryBanner(
                    onMilestonesChanged: () =>
                        context.read<MilestoneTimelineCubit>().loadTimeline(),
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 20)),
                for (final (year, items) in grouped) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      key: _keyForYear(year),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTheme.spaceMd,
                      ),
                      child: TimelineYearMarker(year: year),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.spaceMd,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final m = items[index];
                          return TimelineMilestoneRail(
                            drawBottom: true,
                            child: TimelineMilestoneCard(
                              milestone: m,
                              peopleDataRevision: peopleDataRevision,
                            ),
                          );
                        },
                        childCount: items.length,
                      ),
                    ),
                  ),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 8)),
              ],
            ),
            if (_showStickyYear)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _TimelineYearHeader(year: stickyYear, theme: theme),
              ),
          ],
        );
      },
    );
  }
}

// ── Empty & Error ─────────────────────────────────────────────────────────────

class _EmptyTimeline extends StatelessWidget {
  const _EmptyTimeline();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.menu_book_outlined,
                size: 64, color: AppTheme.navy.withValues(alpha: 0.3)),
            const SizedBox(height: 16),
            Text('Tu bitácora está vacía',
                style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'Pulsa + para registrar tu primer hito.',
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyFilteredTimeline extends StatelessWidget {
  const _EmptyFilteredTimeline({
    required this.onClear,
    required this.onEditFilters,
  });

  final VoidCallback onClear;
  final VoidCallback onEditFilters;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.filter_list_off,
                size: 56, color: AppTheme.navy.withValues(alpha: 0.35)),
            const SizedBox(height: 16),
            Text(
              'Ningún hito con estos filtros',
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Prueba a quitar algún filtro o ajusta la selección.',
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: onEditFilters,
                  child: const Text('Cambiar filtros'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.navy,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: onClear,
                  child: const Text('Quitar filtros'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
