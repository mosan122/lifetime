import 'dart:async';
import 'dart:io';

import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/notifiers/people_faces_revision_notifier.dart';
import '../../../../core/services/place_autocomplete_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/milestone_display_helpers.dart';
import '../../../../domain/entities/media_item.dart';
import '../../../../domain/entities/milestone.dart';
import '../../../../domain/entities/milestone_contour.dart';
import '../../../../domain/entities/milestone_voice_note.dart';
import '../../../../domain/repositories/milestone_repository.dart';
import '../../../../injection_container.dart';
import '../../../auth/presentation/bloc/auth_cubit.dart';
import '../../data/datasources/isar_category_datasource.dart';
import '../../data/datasources/isar_person_datasource.dart';
import '../widgets/drive_thumbnail.dart';
import '../widgets/local_media_thumb.dart';
import '../widgets/person_avatar_badge.dart';
import '../widgets/app_bar_cloud_sync_indicator.dart';
import '../widgets/milestone_sync_badge.dart';
import '../widgets/location_map_modal.dart';
import '../widgets/milestone_category_chip.dart';
import '../widgets/milestone_place_map.dart';
import '../widgets/milestone_voice_section.dart';
import '../../../settings/presentation/widgets/person_detail_sheet.dart';
import 'add_milestone_page.dart';
import '../../data/models/local/person_collection.dart';

/// Un hito con punto y sin anillo pide el contorno al abrir la hoja.
bool milestoneNeedsContourFetch(Milestone milestone) {
  if (milestone.latitude == null || milestone.longitude == null) return false;
  return milestone.contour == null;
}

/// Un fetch fallido deja el contorno como estaba: la hoja se muestra igual.
MilestoneContour? contourAfterFetchFailure(MilestoneContour? fetched) => fetched;

bool _hasAuthCubit(BuildContext context) {
  try {
    context.read<AuthCubit>();
    return true;
  } catch (_) {
    return false;
  }
}

/// Galería en el cuerpo (tras Personas): hasta 30 celdas; la última puede ser +X.
const int _kBodyGalleryMaxCells = 30;
const int _kBodyGalleryCrossAxisCount = 3;

int milestoneClampedGalleryCoverIndex(Milestone m) {
  final n = m.mediaItems.length;
  if (n <= 0) return 0;
  return m.galleryCoverIndex.clamp(0, n - 1);
}

Future<void> _openMilestoneMediaGallery(
  BuildContext context, {
  required String milestoneId,
  required List<MediaItem> items,
  required int initialIndex,
  required int galleryCoverIndex,
}) async {
  if (items.isEmpty) return;
  final i = initialIndex.clamp(0, items.length - 1);
  final cover = galleryCoverIndex.clamp(0, items.length - 1);
  await showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.92),
    builder: (dialogCtx) => _MediaGalleryDialog(
      milestoneId: milestoneId,
      items: items,
      initialIndex: i,
      coverIndex: cover,
    ),
  );
}

class MilestoneDetailPage extends StatelessWidget {
  final Milestone milestone;
  final String? accessToken;
  final VoidCallback? onLocalMilestoneChanged;
  /// Tras guardar o editar, el cierre devuelve este valor para recargar la bitácora.
  final Object? popResult;
  final PlaceAutocompleteService? placeService;

  const MilestoneDetailPage({
    super.key,
    required this.milestone,
    this.accessToken,
    this.onLocalMilestoneChanged,
    this.popResult,
    this.placeService,
  });

  /// Stable Hero tag shared between source card and this page.
  static String heroTag(String milestoneId) => 'milestone-image-$milestoneId';

  /// Hero para el índice [index]; coincide con [heroTag] cuando es la portada del timeline.
  static String heroMediaTag(
    String milestoneId,
    int index,
    int galleryCoverIndex,
  ) =>
      index == galleryCoverIndex
          ? heroTag(milestoneId)
          : 'milestone-image-$milestoneId-$index';

  /// Plain-text share summary. Static so it can be unit-tested without
  /// constructing the widget.
  static String formatForSharing(Milestone milestone) {
    final d = milestone.eventDate;
    final date = milestone.datePrecision.trim().toLowerCase() == 'year'
        ? 'Hacia ${d.year}'
        : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

    final buf = StringBuffer()
      ..writeln('📖 ${milestone.title}')
      ..writeln('📅 $date');

    if (milestone.locationName != null) {
      buf.writeln('📍 ${milestone.locationName}');
    }
    buf.writeln();

    if (milestone.description != null && milestone.description!.isNotEmpty) {
      buf
        ..writeln(milestone.description!)
        ..writeln();
    }

    buf.write('— Guardado en LifeTime');
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    return _DetailScaffold(
      initialMilestone: milestone,
      accessToken: accessToken,
      onLocalMilestoneChanged: onLocalMilestoneChanged,
      popResult: popResult,
      placeService: placeService,
    );
  }
}

// ── Scaffold with delete listener ────────────────────────────────────────────

class _DetailScaffold extends StatefulWidget {
  final Milestone initialMilestone;
  final String? accessToken;
  final VoidCallback? onLocalMilestoneChanged;
  final Object? popResult;
  final PlaceAutocompleteService? placeService;

  const _DetailScaffold({
    required this.initialMilestone,
    this.accessToken,
    this.onLocalMilestoneChanged,
    this.popResult,
    this.placeService,
  });

  @override
  State<_DetailScaffold> createState() => _DetailScaffoldState();
}

class _DetailScaffoldState extends State<_DetailScaffold> {
  late Milestone _milestone;
  var _dirty = false;

  Object? get _closeResult => _dirty ? true : widget.popResult;

  @override
  void initState() {
    super.initState();
    _milestone = widget.initialMilestone;
    unawaited(_reloadThenBackfill());
  }

  Future<void> _reloadThenBackfill() async {
    try {
      if (sl.isRegistered<MilestoneRepository>()) {
        final result =
            await sl<MilestoneRepository>().getMilestoneById(_milestone.id);
        if (!mounted) return;
        result.fold((_) {}, (fresh) {
          setState(() => _milestone = fresh);
        });
      }
    } catch (_) {}
    await _backfillContour();
  }

  Future<void> _backfillContour() async {
    if (!milestoneNeedsContourFetch(_milestone)) return;
    final lat = _milestone.latitude;
    final lon = _milestone.longitude;
    if (lat == null || lon == null) return;
    MilestoneContour? fetched;
    try {
      fetched = await (widget.placeService ?? PlaceAutocompleteService())
          .fetchContour(
        latitude: lat,
        longitude: lon,
      );
    } catch (_) {
      fetched = null;
    }
    final contour = contourAfterFetchFailure(fetched);
    if (contour == null || !mounted) return;
    if (_milestone.latitude != lat || _milestone.longitude != lon) return;
    try {
      if (!sl.isRegistered<MilestoneRepository>()) return;
      final latest =
          await sl<MilestoneRepository>().getMilestoneById(_milestone.id);
      if (!mounted) return;
      final moved = latest.fold(
        (_) => true,
        (fresh) => fresh.latitude != lat || fresh.longitude != lon,
      );
      if (moved) return;
      final result = await sl<MilestoneRepository>().updateMilestoneContour(
        id: _milestone.id,
        contour: contour,
      );
      if (!mounted) return;
      result.fold((_) {}, (updated) {
        setState(() {
          _milestone = updated;
          _dirty = true;
        });
        widget.onLocalMilestoneChanged?.call();
      });
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant _DetailScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialMilestone.id != widget.initialMilestone.id) {
      _milestone = widget.initialMilestone;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.paper,
      appBar: AppBar(
        backgroundColor: AppTheme.paper,
        foregroundColor: AppTheme.ink,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Volver',
          onPressed: () => Navigator.pop(context, _closeResult),
        ),
        actions: [
          const AppBarCloudSyncIndicator(iconColor: AppTheme.ink),
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Editar',
            onPressed: () async {
              final result = await Navigator.push<Object?>(
                context,
                MaterialPageRoute(
                  builder: (_) => AddMilestonePage(
                    initial: _milestone,
                    accessToken: widget.accessToken,
                  ),
                ),
              );
              if (!context.mounted) return;
              if (result == 'deleted') {
                widget.onLocalMilestoneChanged?.call();
                Navigator.pop(context, 'deleted');
                return;
              }
              if (result is Milestone) {
                setState(() {
                  _milestone = result;
                  _dirty = true;
                });
                widget.onLocalMilestoneChanged?.call();
                unawaited(_reloadThenBackfill());
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: 'Compartir',
            onPressed: () => SharePlus.instance.share(
              ShareParams(
                text: MilestoneDetailPage.formatForSharing(_milestone),
                subject: _milestone.title,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        children: [
          MilestoneDiaryBody(
            milestone: _milestone,
            accessToken: widget.accessToken,
          ),
        ],
      ),
    );
  }
}

/// Hoja de diario: fecha, título, relato, medios, voces, personas y zona.
class MilestoneDiaryBody extends StatelessWidget {
  const MilestoneDiaryBody({
    super.key,
    required this.milestone,
    this.accessToken,
  });

  final Milestone milestone;
  final String? accessToken;

  @override
  Widget build(BuildContext context) {
    final formatted = milestone.datePrecision.trim().toLowerCase() == 'year'
        ? formatMilestoneDateLabel(
            milestone.eventDate,
            milestone.datePrecision,
          )
        : formatTimelineDayMonth(milestone.eventDate);
    final title = milestone.title.trim();
    final voices = resolveMilestoneVoiceNotes(
      voiceNotes: milestone.voiceNotes,
      voiceNotePath: milestone.voiceNotePath,
      voiceNoteDurationMs: milestone.voiceNoteDurationMs,
    );
    final location = (milestone.locationName ?? '').trim();
    final contour = milestone.contour;
    final lat = milestone.latitude;
    final lon = milestone.longitude;
    final showMap = lat != null &&
        lon != null &&
        contour != null &&
        contour.hasRing;
    final hasDrive = milestone.mediaItems.isEmpty &&
        milestone.driveFileId != null &&
        accessToken != null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 12, 28, 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: title.isEmpty
                    ? const SizedBox.shrink()
                    : Text(title, style: AppTheme.milestoneTitle),
              ),
              const SizedBox(width: 12),
              Text(formatted, style: AppTheme.uiSecondary),
              if (_hasAuthCubit(context)) ...[
                const SizedBox(width: 6),
                MilestoneSyncBadge(milestone: milestone),
              ],
            ],
          ),
          if (milestone.participantIds.isNotEmpty) ...[
            const SizedBox(height: 16),
            _PeopleFacesRow(
              participantIds: milestone.participantIds,
              protagonistIds: milestone.protagonistIds,
            ),
          ],
          if ((milestone.description ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 20),
            _Narrative(description: milestone.description),
          ],
          if (showMap || location.isNotEmpty) ...[
            const SizedBox(height: 24),
            if (showMap)
              MilestonePlaceMap(
                key: ValueKey(contour),
                latitude: lat,
                longitude: lon,
                contour: contour,
              ),
            if (location.isNotEmpty) ...[
              if (showMap) const SizedBox(height: 8),
              _MilestoneLocationRow(milestone: milestone),
            ],
          ],
          if (milestone.mediaItems.isNotEmpty) ...[
            const SizedBox(height: 24),
            _DiaryMediaGallery(milestone: milestone),
          ] else if (hasDrive) ...[
            const SizedBox(height: 24),
            AspectRatio(
              aspectRatio: 4 / 3,
              child: DriveThumbnail(
                fileId: milestone.driveFileId!,
                accessToken: accessToken!,
              ),
            ),
          ],
          if (voices.isNotEmpty) ...[
            const SizedBox(height: 20),
            for (final note in voices) ...[
              MilestoneVoicePlayback(
                path: note.path,
                durationMs: note.durationMs,
              ),
              const SizedBox(height: 8),
            ],
          ],
          if (sl.isRegistered<IsarCategoryDataSource>() ||
              milestone.tags.isNotEmpty) ...[
            const SizedBox(height: 20),
            if (sl.isRegistered<IsarCategoryDataSource>())
              MilestoneCategoryChip(categoryId: milestone.categoryId),
            if (milestone.tags.isNotEmpty) ...[
              if (sl.isRegistered<IsarCategoryDataSource>())
                const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children:
                    milestone.tags.map((t) => _Chip(label: '#$t')).toList(),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

// ── Location (tap → map modal) ───────────────────────────────────────────────

class _MilestoneLocationRow extends StatelessWidget {
  const _MilestoneLocationRow({required this.milestone});

  final Milestone milestone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lat = milestone.latitude;
    final lon = milestone.longitude;
    final hasCoords = lat != null && lon != null;
    final name = (milestone.locationName ?? '').trim();
    final parts = <String>[
      if ((milestone.locationCity ?? '').trim().isNotEmpty)
        milestone.locationCity!.trim(),
      if ((milestone.locationCountry ?? '').trim().isNotEmpty)
        milestone.locationCountry!.trim(),
    ];
    final subtitle = parts.join(', ');

    final child = Row(
      children: [
        Icon(
          Icons.place_outlined,
          size: 14,
          color: hasCoords ? AppTheme.navy : theme.textTheme.bodySmall?.color,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: hasCoords ? AppTheme.navy : null,
                  fontWeight: hasCoords ? FontWeight.w600 : null,
                  decoration: hasCoords ? TextDecoration.underline : null,
                  decorationColor: AppTheme.navy.withValues(alpha: 0.45),
                ),
                overflow: TextOverflow.ellipsis,
              ),
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: Colors.black54,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
        if (hasCoords)
          Icon(
            Icons.map_outlined,
            size: 16,
            color: AppTheme.navy.withValues(alpha: 0.55),
          ),
      ],
    );

    if (!hasCoords) return child;

    final latitude = lat;
    final longitude = lon;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => showLocationMapModal(
          context,
          latitude: latitude,
          longitude: longitude,
          title: name,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: child,
        ),
      ),
    );
  }
}

// ── Narrative with editorial drop cap ────────────────────────────────────────

class _Narrative extends StatelessWidget {
  final String? description;
  const _Narrative({required this.description});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final text = description ?? '';
    if (text.isEmpty) return const SizedBox.shrink();

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: text[0],
            style: theme.textTheme.displaySmall?.copyWith(
              color: AppTheme.navy,
              fontWeight: FontWeight.w700,
              height: 1.0,
            ),
          ),
          ..._highlightedSpans(
            theme: theme,
            text: text.substring(1),
          ),
        ],
      ),
    );
  }

  static List<InlineSpan> _highlightedSpans({
    required ThemeData theme,
    required String text,
  }) {
    final base = theme.textTheme.bodyLarge?.copyWith(height: 1.85);
    final accent = base?.copyWith(
      color: AppTheme.navy,
      fontWeight: FontWeight.w700,
    );

    final exp = RegExp(r'(@[A-Za-z0-9_]+|#[A-Za-z0-9_]+)');
    final matches = exp.allMatches(text).toList();
    if (matches.isEmpty) {
      return [
        TextSpan(text: text, style: base),
      ];
    }

    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final m in matches) {
      if (m.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, m.start), style: base));
      }
      spans.add(TextSpan(text: text.substring(m.start, m.end), style: accent));
      cursor = m.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor), style: base));
    }
    return spans;
  }
}

class _PeopleFacesRow extends StatelessWidget {
  final List<String> participantIds;
  final List<String> protagonistIds;
  const _PeopleFacesRow({
    required this.participantIds,
    required this.protagonistIds,
  });

  @override
  Widget build(BuildContext context) {
    final ds = sl<IsarPersonDataSource>();
    return ListenableBuilder(
      listenable: sl<PeopleFacesRevisionNotifier>(),
      builder: (context, _) {
        final revision = sl<PeopleFacesRevisionNotifier>().value;
        return FutureBuilder<List<PersonCollection>>(
          key: ValueKey<int>(revision),
          future: ds.fetchByIds(participantIds),
          builder: (context, snapshot) {
            final people = snapshot.data ?? const <PersonCollection>[];
            if (people.isEmpty) return const SizedBox.shrink();

            final byId = {for (final p in people) p.id: p};
            final proSet = protagonistIds.toSet();
            final ordered = participantIds
                .map((id) => byId[id])
                .whereType<PersonCollection>()
                .toList()
              ..sort((a, b) {
                final ap = proSet.contains(a.id) ? 1 : 0;
                final bp = proSet.contains(b.id) ? 1 : 0;
                return bp.compareTo(ap);
              });

            return Wrap(
              spacing: 10,
              runSpacing: 8,
              children: ordered.map((p) {
                final isProtagonist = proSet.contains(p.id);
                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => showPersonDetailSheet(
                      context,
                      person: p,
                      allowEdit: false,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PersonCircleAvatar(
                            key: ValueKey<String>(
                              '${p.id}|$isProtagonist|'
                              '${faceImageWidgetCacheKey(p.faceImagePath)}',
                            ),
                            faceImagePath: p.faceImagePath,
                            diameter: 40,
                            borderWidth: isProtagonist ? 2.0 : 0,
                            borderColor: isProtagonist ? AppTheme.ink : null,
                            semanticLabel: p.name,
                          ),
                          const SizedBox(height: 4),
                          SizedBox(
                            width: 64,
                            child: Text(
                              p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: AppTheme.navy,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            );
          },
        );
      },
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  const _Chip({required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.navy.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label, style: theme.textTheme.bodySmall),
    );
  }
}

class _DiaryMediaGallery extends StatelessWidget {
  final Milestone milestone;

  const _DiaryMediaGallery({required this.milestone});

  @override
  Widget build(BuildContext context) {
    final items = milestone.mediaItems;
    final milestoneId = milestone.id;
    final coverIdx = milestoneClampedGalleryCoverIndex(milestone);
    final indices = <int>[for (var i = 0; i < items.length; i++) i];
    if (indices.isEmpty) return const SizedBox.shrink();
    final hasOverflow = indices.length > _kBodyGalleryMaxCells;
    final itemCount = hasOverflow ? _kBodyGalleryMaxCells : indices.length;
    final extraShown =
        hasOverflow ? indices.length - (_kBodyGalleryMaxCells - 1) : 0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.35),
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: GridView.builder(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: _kBodyGalleryCrossAxisCount,
              crossAxisSpacing: 6,
              mainAxisSpacing: 6,
              childAspectRatio: 1,
            ),
            itemCount: itemCount,
            itemBuilder: (context, i) {
              if (hasOverflow && i == itemCount - 1) {
                return _OverflowMediaGridTile(
                  extraCount: extraShown,
                  onTap: () => _openMilestoneMediaGallery(
                    context,
                    milestoneId: milestoneId,
                    items: items,
                    initialIndex: indices[_kBodyGalleryMaxCells - 1],
                    galleryCoverIndex: coverIdx,
                  ),
                );
              }
              return _MediaGridTile(
                milestoneId: milestoneId,
                items: items,
                index: indices[i],
                galleryCoverIndex: coverIdx,
              );
            },
          ),
        ),
      ),
    );
  }
}

class _MediaGridTile extends StatelessWidget {
  final String milestoneId;
  final List<MediaItem> items;
  final int index;
  final int galleryCoverIndex;

  const _MediaGridTile({
    required this.milestoneId,
    required this.items,
    required this.index,
    required this.galleryCoverIndex,
  });

  @override
  Widget build(BuildContext context) {
    final item = items[index];
    final heroTag = MilestoneDetailPage.heroMediaTag(
      milestoneId,
      index,
      galleryCoverIndex,
    );
    final isVideo = item.mediaType == MediaType.video;

    final preview = ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: Hero(
              tag: heroTag,
              child: LocalMediaThumb(item: item),
            ),
          ),
          if (isVideo)
            Center(
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.play_arrow,
                  color: Colors.white,
                  size: 32,
                ),
              ),
            ),
        ],
      ),
    );

    return Material(
      color: Colors.black,
      child: InkWell(
        onTap: () => _openMilestoneMediaGallery(
          context,
          milestoneId: milestoneId,
          items: items,
          initialIndex: index,
          galleryCoverIndex: galleryCoverIndex,
        ),
        child: preview,
      ),
    );
  }
}

class _OverflowMediaGridTile extends StatelessWidget {
  final int extraCount;
  final VoidCallback onTap;

  const _OverflowMediaGridTile({
    required this.extraCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.grey.shade800,
      child: InkWell(
        onTap: onTap,
        child: Semantics(
          button: true,
          label: 'Ver $extraCount elementos más en galería',
          child: Center(
            child: Text(
              '+$extraCount',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                height: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MediaGalleryDialog extends StatelessWidget {
  final String milestoneId;
  final List<MediaItem> items;
  final int initialIndex;
  final int coverIndex;

  const _MediaGalleryDialog({
    required this.milestoneId,
    required this.items,
    required this.initialIndex,
    required this.coverIndex,
  });

  @override
  Widget build(BuildContext context) {
    final controller = PageController(initialPage: initialIndex);

    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          PhotoViewGallery.builder(
            pageController: controller,
            itemCount: items.length,
            backgroundDecoration: const BoxDecoration(color: Colors.black),
            builder: (context, i) {
              final it = items[i];
              final heroTag =
                  MilestoneDetailPage.heroMediaTag(milestoneId, i, coverIndex);

              if (it.mediaType == MediaType.video) {
                return PhotoViewGalleryPageOptions.customChild(
                  heroAttributes: PhotoViewHeroAttributes(tag: heroTag),
                  child: _VideoGalleryPage(
                    item: it,
                    onPlay: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => _VideoPlayerPage(videoPath: it.localPath),
                      ),
                    ),
                  ),
                );
              }

              return PhotoViewGalleryPageOptions(
                imageProvider: FileImage(File(it.localPath)),
                heroAttributes: PhotoViewHeroAttributes(tag: heroTag),
                minScale: PhotoViewComputedScale.contained,
                maxScale: PhotoViewComputedScale.covered * 3,
              );
            },
          ),
          Positioned(
            top: 14,
            left: 12,
            child: SafeArea(
              child: IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close, color: Colors.white),
                tooltip: 'Cerrar',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VideoGalleryPage extends StatelessWidget {
  final MediaItem item;
  final VoidCallback onPlay;

  const _VideoGalleryPage({
    required this.item,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: Colors.black,
          child: LocalMediaThumb(
            item: item,
            fit: BoxFit.contain,
            placeholderIconColor: Colors.white38,
          ),
        ),
        Center(
          child: IconButton(
            onPressed: onPlay,
            iconSize: 76,
            color: Colors.white70,
            icon: const Icon(Icons.play_circle_fill),
            tooltip: 'Reproducir',
          ),
        ),
      ],
    );
  }
}

// ── Video player ──────────────────────────────────────────────────────────────

class _VideoPlayerPage extends StatefulWidget {
  final String videoPath;
  const _VideoPlayerPage({required this.videoPath});

  @override
  State<_VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<_VideoPlayerPage> {
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  Object? _initError;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final controller = VideoPlayerController.file(File(widget.videoPath));
      await controller.initialize();
      final chewie = ChewieController(
        videoPlayerController: controller,
        autoPlay: true,
        looping: false,
        allowPlaybackSpeedChanging: true,
        allowFullScreen: true,
        materialProgressColors: ChewieProgressColors(
          playedColor: AppTheme.navy,
          handleColor: AppTheme.navy,
          bufferedColor: Colors.white24,
          backgroundColor: Colors.white10,
        ),
      );

      if (!mounted) {
        await controller.dispose();
        chewie.dispose();
        return;
      }

      setState(() {
        _videoController = controller;
        _chewieController = chewie;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _initError = e);
    }
  }

  @override
  void dispose() {
    _chewieController?.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chewie = _chewieController;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Vídeo'),
      ),
      body: Center(
        child: _initError != null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No se pudo reproducir el vídeo.\n\n$_initError',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
              )
            : chewie == null
                ? const CircularProgressIndicator(color: Colors.white70)
                : Chewie(controller: chewie),
      ),
    );
  }
}
