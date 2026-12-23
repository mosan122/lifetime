import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../injection_container.dart';
import '../../../settings/presentation/widgets/person_detail_sheet.dart';
import '../../data/datasources/isar_person_datasource.dart';
import '../../data/models/local/person_collection.dart';
import 'person_avatar_badge.dart';

/// Círculos de 32 px: foto o inicial, máximo 3 y «+N».
class TimelinePeopleCircles extends StatefulWidget {
  const TimelinePeopleCircles({
    super.key,
    required this.participantIds,
    this.peopleDataRevision = 0,
    this.omitFaceForLinkedUserId,
  });

  final List<String> participantIds;
  final int peopleDataRevision;
  final String? omitFaceForLinkedUserId;

  @override
  State<TimelinePeopleCircles> createState() => _TimelinePeopleCirclesState();
}

class _TimelinePeopleCirclesState extends State<TimelinePeopleCircles> {
  late Future<List<PersonCollection>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didUpdateWidget(covariant TimelinePeopleCircles oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(widget.participantIds, oldWidget.participantIds) ||
        widget.peopleDataRevision != oldWidget.peopleDataRevision ||
        widget.omitFaceForLinkedUserId != oldWidget.omitFaceForLinkedUserId) {
      setState(() {
        _future = _load();
      });
    }
  }

  Future<List<PersonCollection>> _load() async {
    if (widget.participantIds.isEmpty) return const [];
    final loaded =
        await sl<IsarPersonDataSource>().fetchByIds(widget.participantIds);
    final byId = {for (final p in loaded) p.id: p};
    final omit = widget.omitFaceForLinkedUserId?.trim();
    var ordered = widget.participantIds
        .map((id) => byId[id])
        .whereType<PersonCollection>()
        .toList();
    if (omit != null && omit.isNotEmpty) {
      ordered = ordered
          .where((p) => (p.linkedUserId ?? '').trim() != omit && p.id != omit)
          .toList();
    }
    return ordered;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.participantIds.isEmpty) return const SizedBox.shrink();

    return FutureBuilder<List<PersonCollection>>(
      future: _future,
      builder: (context, snapshot) {
        final people = snapshot.data ?? const <PersonCollection>[];
        if (people.isEmpty) return const SizedBox.shrink();

        final visible = people.take(3).toList(growable: false);
        final extra = people.length - visible.length;
        final names = people.map((p) => p.name.trim()).where((n) => n.isNotEmpty);

        return Semantics(
          button: true,
          label: names.join(', '),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final person in visible) ...[
                _PersonDot(person: person),
                const SizedBox(width: 6),
              ],
              if (extra > 0)
                GestureDetector(
                  onTap: () => showPersonDetailSheet(
                    context,
                    person: people[3],
                  ),
                  child: Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppTheme.paper,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppTheme.divider),
                    ),
                    child: Text(
                      '+$extra',
                      style: AppTheme.uiSecondary.copyWith(
                        fontSize: 11,
                        color: AppTheme.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _PersonDot extends StatelessWidget {
  const _PersonDot({required this.person});

  final PersonCollection person;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => showPersonDetailSheet(context, person: person),
      child: PersonCircleAvatar(
        key: ValueKey<String>(
          '${person.id}|${faceImageWidgetCacheKey(person.faceImagePath)}',
        ),
        faceImagePath: person.faceImagePath,
        diameter: 32,
        semanticLabel: person.name,
        fallbackInitial: person.name,
        borderWidth: 1,
        borderColor: AppTheme.cream,
      ),
    );
  }
}
