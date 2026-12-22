import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/map_location_helpers.dart'
    show locationInlineLabel;
import '../../../../core/utils/milestone_display_helpers.dart';
import '../../../../domain/entities/media_item.dart';
import '../../../../domain/entities/milestone.dart';
import '../../../../injection_container.dart';
import '../../../auth/presentation/bloc/auth_cubit.dart';
import '../../data/datasources/isar_person_datasource.dart';
import '../bloc/milestone_timeline_cubit.dart';
import '../pages/milestone_detail_page.dart';
import 'drive_thumbnail.dart';
import 'face_stack.dart';
import 'local_media_thumb.dart';
import 'milestone_category_chip.dart';
import 'milestone_sync_badge.dart';

/// Tarjeta de timeline. Misma cáscara ([Card] + [InkWell]) para medio local,
/// miniatura de Drive y hito solo texto.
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

    return _TimelineCardShell(
      onTap: () => _openDetail(context, accessToken),
      child: media == null
          ? _TextBody(
              milestone: milestone,
              peopleDataRevision: peopleDataRevision,
              omitFaceForLinkedUserId: omitFaceForLinkedUserId,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                media,
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppTheme.spaceMd,
                    AppTheme.spaceSm,
                    AppTheme.spaceMd,
                    AppTheme.spaceMd,
                  ),
                  child: _CardCopy(
                    milestone: milestone,
                    peopleDataRevision: peopleDataRevision,
                    omitFaceForLinkedUserId: omitFaceForLinkedUserId,
                  ),
                ),
              ],
            ),
    );
  }

  Future<void> _openDetail(BuildContext context, String? accessToken) async {
    final cubit = context.read<MilestoneTimelineCubit>();
    final result = await Navigator.push<String>(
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

class _TimelineCardShell extends StatelessWidget {
  const _TimelineCardShell({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppTheme.radiusSm)),
        side: BorderSide(color: AppTheme.divider),
      ),
      child: InkWell(
        onTap: onTap,
        child: child,
      ),
    );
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
      dateLabel: formatEventDate(milestone.eventDate),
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
      dateLabel: formatEventDate(milestone.eventDate),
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
    required this.dateLabel,
    required this.sync,
    this.overlay,
  });

  final Widget image;
  final String dateLabel;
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
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black54],
                stops: [0.4, 1.0],
              ),
            ),
          ),
          Positioned(
            left: AppTheme.spaceSm,
            top: AppTheme.spaceSm,
            child: sync,
          ),
          if (dateLabel.isNotEmpty)
            Positioned(
              right: AppTheme.spaceSm,
              bottom: AppTheme.spaceSm,
              child: _DatePill(text: dateLabel),
            ),
        ],
      ),
    );
  }
}

class _TextBody extends StatelessWidget {
  const _TextBody({
    required this.milestone,
    required this.peopleDataRevision,
    required this.omitFaceForLinkedUserId,
  });

  final Milestone milestone;
  final int peopleDataRevision;
  final String? omitFaceForLinkedUserId;

  @override
  Widget build(BuildContext context) {
    final description = (milestone.description ?? '').trim();
    return Padding(
      padding: const EdgeInsets.all(AppTheme.spaceMd),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 3,
            height: 56,
            decoration: BoxDecoration(
              color: AppTheme.navy,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: AppTheme.spaceMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _CardCopy(
                  milestone: milestone,
                  peopleDataRevision: peopleDataRevision,
                  omitFaceForLinkedUserId: omitFaceForLinkedUserId,
                  trailingDate: formatEventDate(milestone.eventDate),
                  description: description,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CardCopy extends StatelessWidget {
  const _CardCopy({
    required this.milestone,
    required this.peopleDataRevision,
    required this.omitFaceForLinkedUserId,
    this.trailingDate,
    this.description,
  });

  final Milestone milestone;
  final int peopleDataRevision;
  final String? omitFaceForLinkedUserId;
  final String? trailingDate;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = milestone.title.trim();
    final hasTitle = title.isNotEmpty;
    final hasFaces = milestone.participantIds.isNotEmpty;
    final body = (description ?? '').trim();
    final peopleLabelFallback = milestone.participants.isEmpty
        ? null
        : _peopleLabel(milestone.participants);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasTitle || hasFaces) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (hasTitle)
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (hasFaces) ...[
                if (hasTitle) const SizedBox(width: AppTheme.spaceSm),
                ParticipantFaceStack(
                  participantIds: milestone.participantIds,
                  protagonistIds: milestone.protagonistIds,
                  peopleDataRevision: peopleDataRevision,
                  omitFaceForLinkedUserId: omitFaceForLinkedUserId,
                ),
              ],
            ],
          ),
          const SizedBox(height: AppTheme.spaceSm),
        ],
        if (body.isNotEmpty) ...[
          Text(
            body,
            style: theme.textTheme.bodyMedium,
            maxLines: hasTitle ? 2 : 3,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: AppTheme.spaceSm),
        ],
        Row(
          children: [
            MilestoneCategoryChip(categoryId: milestone.categoryId),
            if (trailingDate != null) ...[
              const SizedBox(width: AppTheme.spaceSm),
              Text(trailingDate!, style: theme.textTheme.bodySmall),
              const SizedBox(width: AppTheme.spaceXs),
              MilestoneSyncBadge(milestone: milestone),
            ],
            if (milestone.locationName != null) ...[
              const SizedBox(width: AppTheme.spaceSm),
              Icon(
                Icons.place_outlined,
                size: 12,
                color: theme.textTheme.bodySmall?.color,
              ),
              const SizedBox(width: AppTheme.spaceXs),
              Flexible(
                child: Text(
                  locationInlineLabel(milestone),
                  style: theme.textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            if (!hasFaces)
              _PeopleMentionsInline(
                participantIds: milestone.participantIds,
                fallbackLabel: peopleLabelFallback,
              ),
          ],
        ),
      ],
    );
  }
}

class _DatePill extends StatelessWidget {
  const _DatePill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.spaceSm,
        vertical: AppTheme.spaceXs,
      ),
      decoration: BoxDecoration(
        color: Colors.black38,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Text(
        text,
        style: theme.textTheme.labelSmall?.copyWith(
          color: Colors.white.withValues(alpha: 0.92),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

String? _peopleLabel(List<String> people) {
  final cleaned =
      people.map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
  if (cleaned.isEmpty) return null;
  final first = cleaned.first;
  final extra = cleaned.length - 1;
  if (extra <= 0) return first;
  return '$first y $extra más';
}

class _PeopleMentionsInline extends StatelessWidget {
  const _PeopleMentionsInline({
    required this.participantIds,
    required this.fallbackLabel,
  });

  final List<String> participantIds;
  final String? fallbackLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<List<String>>(
      future: _loadPeopleNames(participantIds),
      builder: (context, snapshot) {
        final names = snapshot.data ?? const <String>[];
        final labelFromIds = names.isEmpty ? null : _peopleLabel(names);
        final text = labelFromIds ?? fallbackLabel;
        if (text == null || text.trim().isEmpty) {
          return const SizedBox.shrink();
        }
        return Expanded(
          child: Row(
            children: [
              const SizedBox(width: AppTheme.spaceSm),
              Icon(
                Icons.people_outline,
                size: 14,
                color: theme.textTheme.bodySmall?.color,
              ),
              const SizedBox(width: AppTheme.spaceXs),
              Expanded(
                child: Text(
                  text,
                  style: theme.textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

Future<List<String>> _loadPeopleNames(List<String> ids) async {
  if (ids.isEmpty) return const <String>[];
  final ds = sl<IsarPersonDataSource>();
  final people = await ds.fetchByIds(ids);
  final byId = {for (final p in people) p.id: p.name};
  return ids
      .map((id) => byId[id])
      .whereType<String>()
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
}
