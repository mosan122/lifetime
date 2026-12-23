import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/constants/milestone_categories.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/map_location_helpers.dart'
    show locationInlineLabel;
import '../../../../core/utils/milestone_display_helpers.dart';
import '../../../../domain/entities/media_item.dart';
import '../../../../domain/entities/milestone.dart';
import '../../../../injection_container.dart';
import '../../../auth/presentation/bloc/auth_cubit.dart';
import '../../data/datasources/isar_category_datasource.dart';
import '../bloc/milestone_timeline_cubit.dart';
import '../pages/milestone_detail_page.dart';
import 'drive_thumbnail.dart';
import 'local_media_thumb.dart';
import 'milestone_sync_badge.dart';
import 'cassette_icon.dart';
import 'timeline_people_circles.dart';

/// Entrada de timeline: antetítulo, título, foto, relato, personas y lugar.
class TimelineMilestoneCard extends StatelessWidget {
  const TimelineMilestoneCard({
    super.key,
    required this.milestone,
    required this.peopleDataRevision,
  });

  final Milestone milestone;
  final int peopleDataRevision;

  @override
  Widget build(BuildContext context) {
    final authState = context.read<AuthCubit>().state;
    final accessToken =
        authState is AuthAuthenticated ? authState.user.accessToken : null;
    final canUseDrive = accessToken != null && accessToken.trim().isNotEmpty;
    final omitFaceForLinkedUserId =
        authState is AuthAuthenticated ? authState.user.id : null;

    final Widget? media;
    if (milestone.mediaItems.isNotEmpty) {
      media = _LocalCover(milestone: milestone);
    } else if (milestone.driveFileId != null && canUseDrive) {
      media = _DriveCover(
        milestone: milestone,
        accessToken: accessToken,
      );
    } else {
      media = null;
    }

    return InkWell(
      onTap: () => _openDetail(context, accessToken),
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppTheme.spaceLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Kicker(milestone: milestone),
            const SizedBox(height: AppTheme.spaceXs),
            if (milestone.title.trim().isNotEmpty)
              Text(
                milestone.title.trim(),
                style: AppTheme.milestoneTitle,
              ),
            if (media != null) ...[
              const SizedBox(height: AppTheme.spaceSm),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppTheme.radius),
                child: media,
              ),
            ],
            if ((milestone.description ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: AppTheme.spaceSm),
              Text(
                milestone.description!.trim(),
                style: AppTheme.story,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            if ((milestone.voiceNotePath ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: AppTheme.spaceSm),
              Row(
                children: [
                  const CassetteIcon(size: 20),
                  const SizedBox(width: AppTheme.spaceSm),
                  Text(
                    formatVoiceDuration(milestone.voiceNoteDurationMs),
                    style: AppTheme.uiSecondary,
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppTheme.spaceSm),
            Row(
              children: [
                if (milestone.participantIds.isNotEmpty)
                  TimelinePeopleCircles(
                    participantIds: milestone.participantIds,
                    peopleDataRevision: peopleDataRevision,
                    omitFaceForLinkedUserId: omitFaceForLinkedUserId,
                  ),
                if (milestone.locationName != null &&
                    milestone.locationName!.trim().isNotEmpty) ...[
                  if (milestone.participantIds.isNotEmpty)
                    const SizedBox(width: AppTheme.spaceSm),
                  Flexible(
                    child: Text(
                      locationInlineLabel(milestone),
                      style: AppTheme.uiSecondary,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                const Spacer(),
                MilestoneSyncBadge(milestone: milestone),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openDetail(BuildContext context, String? accessToken) async {
    final cubit = context.read<MilestoneTimelineCubit>();
    final result = await Navigator.push<Object?>(
      context,
      MaterialPageRoute(
        builder: (_) => MilestoneDetailPage(
          milestone: milestone,
          accessToken: accessToken,
          onLocalMilestoneChanged: cubit.loadTimeline,
        ),
      ),
    );
    if (result != null) {
      cubit.loadTimeline();
    }
  }
}

class _Kicker extends StatelessWidget {
  const _Kicker({required this.milestone});

  final Milestone milestone;

  @override
  Widget build(BuildContext context) {
    final date =
        formatTimelineKickerDate(milestone.eventDate, milestone.datePrecision);
    return FutureBuilder<String>(
      future: _categoryName(milestone.categoryId),
      builder: (context, snap) {
        final category = (snap.data ?? '').trim();
        final text = category.isEmpty
            ? date.toUpperCase()
            : '${date.toUpperCase()} · ${category.toUpperCase()}';
        return Text(text, style: AppTheme.kicker);
      },
    );
  }

  Future<String> _categoryName(String? categoryId) async {
    final id = (categoryId ?? '').trim();
    if (id.isEmpty || id.toLowerCase() == 'otros') return '';
    try {
      final ds = sl<IsarCategoryDataSource>();
      await ds.ensureSeeded();
      final db = await ds.fetchByCategoryId(id);
      if (db != null && db.name.trim().isNotEmpty) return db.name.trim();
    } catch (_) {}
    return milestoneCategoryById(id).name;
  }
}

class _LocalCover extends StatelessWidget {
  const _LocalCover({required this.milestone});

  final Milestone milestone;

  @override
  Widget build(BuildContext context) {
    final coverIdx = milestoneClampedGalleryCoverIndex(milestone);
    final cover = milestone.mediaItems[coverIdx];
    final isVideo = cover.mediaType == MediaType.video;
    return _CoverFrame(
      sync: MilestoneSyncBadgeOverlay(milestone: milestone),
      image: Hero(
        tag: MilestoneDetailPage.heroTag(milestone.id),
        child: LocalMediaThumb(
          item: cover,
          fit: BoxFit.cover,
          placeholderIconColor: Colors.white38,
        ),
      ),
      overlay: isVideo
          ? const Center(
              child: Icon(
                Icons.play_circle_fill,
                size: 64,
                color: Colors.white70,
              ),
            )
          : null,
    );
  }
}

class _DriveCover extends StatelessWidget {
  const _DriveCover({required this.milestone, required this.accessToken});

  final Milestone milestone;
  final String accessToken;

  @override
  Widget build(BuildContext context) {
    return _CoverFrame(
      sync: MilestoneSyncBadgeOverlay(milestone: milestone),
      image: Hero(
        tag: MilestoneDetailPage.heroTag(milestone.id),
        child: DriveThumbnail(
          fileId: milestone.driveFileId!,
          accessToken: accessToken,
        ),
      ),
    );
  }
}

class _CoverFrame extends StatelessWidget {
  const _CoverFrame({
    required this.image,
    required this.sync,
    this.overlay,
  });

  final Widget image;
  final Widget sync;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Stack(
        fit: StackFit.expand,
        children: [
          image,
          if (overlay != null) overlay!,
          Positioned(
            left: AppTheme.spaceSm,
            top: AppTheme.spaceSm,
            child: sync,
          ),
        ],
      ),
    );
  }
}
