import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:video_thumbnail_next/video_thumbnail_next.dart';

import '../../../../core/models/milestone_location_data.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../domain/entities/media_item.dart';
import '../../data/models/local/person_collection.dart';
import 'person_avatar_badge.dart';

/// Borrador de foto o vídeo aún no persistido.
class MilestoneMediaDraft {
  const MilestoneMediaDraft({required this.file, required this.type});

  final File file;
  final MediaType type;
}

int _previewDecodePx(BuildContext context) {
  final dpr = MediaQuery.devicePixelRatioOf(context);
  return (184 * dpr).round().clamp(256, 960);
}

/// Fotos y vídeos del formulario. En edición muestra el pin de portada.
class MilestoneMediaSection extends StatelessWidget {
  const MilestoneMediaSection({
    super.key,
    required this.drafts,
    required this.isSubmitting,
    required this.onPickImages,
    required this.onPickVideo,
    required this.onRemoveDraft,
    this.existing = const [],
    this.onRemoveExisting,
    this.galleryCoverIndex,
    this.onSetGalleryCover,
    this.importImagesTotal,
    this.importImagesDone = 0,
  });

  final List<MediaItem> existing;
  final List<MilestoneMediaDraft> drafts;
  final bool isSubmitting;
  final int? importImagesTotal;
  final int importImagesDone;
  final VoidCallback onPickImages;
  final VoidCallback onPickVideo;
  final void Function(int index) onRemoveDraft;
  final void Function(int index)? onRemoveExisting;
  final int? galleryCoverIndex;
  final ValueChanged<int>? onSetGalleryCover;

  bool get _editing => galleryCoverIndex != null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final importing = importImagesTotal != null;
    final busy = isSubmitting || importing;
    final hasItems = existing.isNotEmpty || drafts.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'FOTOS Y VÍDEOS',
          style: AppTheme.kicker,
        ),
        const SizedBox(height: AppTheme.spaceSm),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy ? null : onPickImages,
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: const Text('Fotos'),
              ),
            ),
            const SizedBox(width: AppTheme.spaceMd),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy ? null : onPickVideo,
                icon: const Icon(Icons.videocam_outlined, size: 18),
                label: const Text('Vídeo'),
              ),
            ),
          ],
        ),
        if (importing && importImagesTotal! > 0) ...[
          const SizedBox(height: AppTheme.spaceSm),
          Text(
            'Preparando vistas previas '
            '(${importImagesDone.clamp(0, importImagesTotal!)}/$importImagesTotal)…',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppTheme.navy.withValues(alpha: 0.75),
            ),
          ),
          const SizedBox(height: AppTheme.spaceXs),
          LinearProgressIndicator(
            value: importImagesDone / importImagesTotal!,
            minHeight: 4,
            borderRadius: BorderRadius.circular(2),
            color: AppTheme.navy,
            backgroundColor: AppTheme.navy.withValues(alpha: 0.12),
          ),
        ],
        if (!hasItems) ...[
          const SizedBox(height: AppTheme.spaceSm),
          Text(
            'Puedes añadir varias fotos y vídeos (opcional).',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppTheme.navy.withValues(alpha: 0.7),
            ),
          ),
        ] else ...[
          if (_editing) ...[
            const SizedBox(height: AppTheme.spaceSm),
            Text(
              'El pin indica la imagen del timeline.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppTheme.navy.withValues(alpha: 0.65),
              ),
            ),
          ],
          const SizedBox(height: AppTheme.spaceSm),
          SizedBox(
            height: 92,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < existing.length; i++) ...[
                    if (i > 0) const SizedBox(width: AppTheme.spaceSm),
                    _ExistingMediaTile(
                      item: existing[i],
                      enabled: !busy,
                      onRemove: () => onRemoveExisting?.call(i),
                      isGalleryCover: i == galleryCoverIndex,
                      onPickAsGalleryCover: onSetGalleryCover == null
                          ? null
                          : () => onSetGalleryCover!(i),
                    ),
                  ],
                  for (var i = 0; i < drafts.length; i++) ...[
                    if (i > 0 || existing.isNotEmpty)
                      const SizedBox(width: AppTheme.spaceSm),
                    _DraftMediaTile(
                      file: drafts[i].file,
                      type: drafts[i].type,
                      enabled: !busy,
                      onRemove: () => onRemoveDraft(i),
                      isGalleryCover: _editing &&
                          existing.length + i == galleryCoverIndex,
                      onPickAsGalleryCover: onSetGalleryCover == null
                          ? null
                          : () => onSetGalleryCover!(existing.length + i),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class MilestoneParticipantsSection extends StatelessWidget {
  const MilestoneParticipantsSection({
    super.key,
    required this.participants,
    required this.protagonistIds,
    required this.enabled,
    required this.onAdd,
    required this.onAssignPhoto,
    required this.onToggleProtagonist,
    required this.onRemove,
    this.showAddButton = true,
  });

  final List<PersonCollection> participants;
  final Set<String> protagonistIds;
  final bool enabled;
  final Future<void> Function()? onAdd;
  final ValueChanged<PersonCollection> onAssignPhoto;
  final ValueChanged<PersonCollection> onToggleProtagonist;
  final ValueChanged<PersonCollection> onRemove;
  final bool showAddButton;

  @override
  Widget build(BuildContext context) {
    if (participants.isEmpty && !showAddButton) {
      return const SizedBox.shrink();
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: participants.isEmpty
              ? const SizedBox.shrink()
              : Wrap(
                  spacing: AppTheme.spaceSm,
                  runSpacing: AppTheme.spaceSm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final p in participants)
                      _ParticipantChip(
                        person: p,
                        isProtagonist: protagonistIds.contains(p.id),
                        enabled: enabled,
                        onAssignPhoto: () => onAssignPhoto(p),
                        onToggleProtagonist: () => onToggleProtagonist(p),
                        onRemove: () => onRemove(p),
                      ),
                  ],
                ),
        ),
        if (showAddButton)
          IconButton(
            onPressed: enabled ? () => onAdd?.call() : null,
            icon: const Icon(Icons.person_add_outlined),
            color: AppTheme.navy,
            tooltip: 'Añadir persona',
          ),
      ],
    );
  }
}

class _ParticipantChip extends StatelessWidget {
  const _ParticipantChip({
    required this.person,
    required this.isProtagonist,
    required this.enabled,
    required this.onAssignPhoto,
    required this.onToggleProtagonist,
    required this.onRemove,
  });

  final PersonCollection person;
  final bool isProtagonist;
  final bool enabled;
  final VoidCallback onAssignPhoto;
  final VoidCallback onToggleProtagonist;
  final VoidCallback onRemove;

  static const double _avatarSize = 44;
  static const double _badgeSize = 20;
  static const double _nameWidth = 80;
  static const double _sidePad = 10;
  static const double _topPad = 20;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _nameWidth + (_sidePad * 2),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(_sidePad, _topPad, _sidePad, 0),
            child: PersonAvatarBadge(
              faceImagePath: person.faceImagePath,
              personName: person.name,
              onAssignPhoto: enabled ? onAssignPhoto : () {},
              size: _avatarSize,
              nameWidth: _nameWidth,
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            child: Material(
              color: isProtagonist ? Colors.amber : Colors.black26,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: enabled ? onToggleProtagonist : null,
                child: SizedBox(
                  width: _badgeSize,
                  height: _badgeSize,
                  child: Icon(
                    Icons.star,
                    size: 14,
                    color: isProtagonist ? Colors.white : Colors.white70,
                  ),
                ),
              ),
            ),
          ),
          if (enabled)
            Positioned(
              top: 0,
              right: 0,
              child: Material(
                color: Colors.black54,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onRemove,
                  child: const SizedBox(
                    width: _badgeSize,
                    height: _badgeSize,
                    child: Icon(Icons.close, size: 14, color: Colors.white),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class MilestoneLocationSection extends StatelessWidget {
  const MilestoneLocationSection({
    super.key,
    required this.value,
    required this.enabled,
    required this.locating,
    required this.onPick,
    required this.onClear,
    required this.onUseCurrent,
  });

  final MilestoneLocationData? value;
  final bool enabled;
  final bool locating;
  final Future<void> Function() onPick;
  final VoidCallback onClear;
  final Future<void> Function() onUseCurrent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final v = value;
    final hasValue = v != null && v.name.trim().isNotEmpty;
    final city = hasValue ? (v.city ?? '').trim() : '';
    final subtitle = city.isEmpty ? null : city;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: enabled ? () => onPick() : null,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTheme.spaceMd,
              vertical: AppTheme.spaceSm,
            ),
            decoration: BoxDecoration(
              color: AppTheme.navy.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              border: Border.all(
                color: AppTheme.navy.withValues(alpha: 0.12),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.location_on_outlined,
                    size: 18,
                    color: AppTheme.navy.withValues(
                      alpha: enabled ? 0.85 : 0.35,
                    ),
                  ),
                ),
                const SizedBox(width: AppTheme.spaceSm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hasValue ? v.name : 'Ubicación (opcional)',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppTheme.navy.withValues(
                            alpha: hasValue ? 0.95 : 0.55,
                          ),
                          height: 1.15,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppTheme.navy.withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (hasValue)
                  IconButton(
                    onPressed: enabled ? onClear : null,
                    icon: const Icon(Icons.close, size: 20),
                    tooltip: 'Quitar ubicación',
                    color: AppTheme.navy.withValues(
                      alpha: enabled ? 0.7 : 0.3,
                    ),
                  ),
              ],
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: (!enabled || locating) ? null : () => onUseCurrent(),
            icon: locating
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppTheme.navy,
                    ),
                  )
                : const Icon(Icons.my_location, size: 18),
            label: const Text('Usar ubicación actual'),
          ),
        ),
      ],
    );
  }
}

class _ExistingMediaTile extends StatelessWidget {
  const _ExistingMediaTile({
    required this.item,
    required this.enabled,
    required this.onRemove,
    this.isGalleryCover = false,
    this.onPickAsGalleryCover,
  });

  final MediaItem item;
  final bool enabled;
  final VoidCallback onRemove;
  final bool isGalleryCover;
  final VoidCallback? onPickAsGalleryCover;

  Future<Uint8List?> _videoThumbBytes() {
    return VideoThumbnail.thumbnailData(
      video: item.localPath,
      imageFormat: ImageFormat.JPEG,
      quality: 45,
      maxWidth: 200,
      maxHeight: 200,
    );
  }

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(AppTheme.radiusSm);
    final file = File(item.localPath);
    final decodePx = _previewDecodePx(context);
    final theme = Theme.of(context);

    final Widget content;
    if (item.mediaType == MediaType.image) {
      content = file.existsSync()
          ? Image.file(
              file,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.low,
              cacheWidth: decodePx,
              cacheHeight: decodePx,
            )
          : const ColoredBox(
              color: AppTheme.card,
              child: Center(
                child: Icon(Icons.broken_image_outlined, color: AppTheme.navy),
              ),
            );
    } else {
      content = FutureBuilder<Uint8List?>(
        future: _videoThumbBytes(),
        builder: (context, snap) => _videoThumb(snap, decodePx),
      );
    }

    return _MediaTileFrame(
      enabled: enabled,
      isGalleryCover: isGalleryCover,
      onRemove: onRemove,
      onPickAsGalleryCover: onPickAsGalleryCover,
      coverLabelStyle: theme.textTheme.labelSmall,
      borderRadius: borderRadius,
      child: content,
    );
  }
}

class _DraftMediaTile extends StatelessWidget {
  const _DraftMediaTile({
    required this.file,
    required this.type,
    required this.enabled,
    required this.onRemove,
    this.isGalleryCover = false,
    this.onPickAsGalleryCover,
  });

  final File file;
  final MediaType type;
  final bool enabled;
  final VoidCallback onRemove;
  final bool isGalleryCover;
  final VoidCallback? onPickAsGalleryCover;

  Future<Uint8List?> _videoThumbBytes() {
    return VideoThumbnail.thumbnailData(
      video: file.path,
      imageFormat: ImageFormat.JPEG,
      quality: 45,
      maxWidth: 200,
      maxHeight: 200,
    );
  }

  @override
  Widget build(BuildContext context) {
    final decodePx = _previewDecodePx(context);
    final theme = Theme.of(context);
    final child = type == MediaType.image
        ? Image.file(
            file,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.low,
            cacheWidth: decodePx,
            cacheHeight: decodePx,
          )
        : FutureBuilder<Uint8List?>(
            future: _videoThumbBytes(),
            builder: (context, snap) => _videoThumb(snap, decodePx),
          );
    return _MediaTileFrame(
      enabled: enabled,
      isGalleryCover: isGalleryCover,
      onRemove: onRemove,
      onPickAsGalleryCover: onPickAsGalleryCover,
      coverLabelStyle: theme.textTheme.labelSmall,
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      child: child,
    );
  }
}

Widget _videoThumb(AsyncSnapshot<Uint8List?> snap, int decodePx) {
  final bytes = snap.data;
  if (bytes == null && snap.connectionState != ConnectionState.done) {
    return const Center(
      child: SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    );
  }
  if (bytes == null) {
    return const ColoredBox(
      color: AppTheme.card,
      child: Center(
        child: Icon(Icons.videocam_outlined, color: AppTheme.navy),
      ),
    );
  }
  return Stack(
    fit: StackFit.expand,
    children: [
      Image.memory(
        bytes,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.low,
        cacheWidth: decodePx,
        cacheHeight: decodePx,
      ),
      Align(
        alignment: Alignment.center,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          ),
          child: const Icon(Icons.play_arrow, color: Colors.white, size: 18),
        ),
      ),
    ],
  );
}

class _MediaTileFrame extends StatelessWidget {
  const _MediaTileFrame({
    required this.child,
    required this.borderRadius,
    required this.enabled,
    required this.isGalleryCover,
    required this.onRemove,
    required this.coverLabelStyle,
    this.onPickAsGalleryCover,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final bool enabled;
  final bool isGalleryCover;
  final VoidCallback onRemove;
  final VoidCallback? onPickAsGalleryCover;
  final TextStyle? coverLabelStyle;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: borderRadius,
          child: Container(
            width: 92,
            height: 92,
            decoration: BoxDecoration(
              color: AppTheme.card,
              borderRadius: borderRadius,
              border: Border.all(color: Theme.of(context).colorScheme.outline),
            ),
            child: child,
          ),
        ),
        if (isGalleryCover)
          Positioned(
            left: 4,
            bottom: 4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppTheme.navy.withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: Text(
                  'Timeline',
                  style: coverLabelStyle?.copyWith(
                    color: AppTheme.cream,
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        if (onPickAsGalleryCover != null && enabled)
          Positioned(
            bottom: 4,
            right: 4,
            child: Material(
              color: Colors.black54,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onPickAsGalleryCover,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    isGalleryCover ? Icons.push_pin : Icons.push_pin_outlined,
                    size: 16,
                    color: isGalleryCover ? AppTheme.cream : Colors.white,
                  ),
                ),
              ),
            ),
          ),
        if (enabled)
          Positioned(
            top: 6,
            right: 6,
            child: Material(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: onRemove,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.close, color: Colors.white, size: 16),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
