import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/person_display_helpers.dart';
import '../../data/datasources/isar_person_datasource.dart';
import '../../data/models/local/person_collection.dart';
import 'person_avatar_badge.dart';
import 'quick_create_person_sheet.dart';

/// Hoja «¿Con quién?»: cuadrícula, Nueva y Listo. Devuelve la selección o null si se cierra.
Future<List<PersonCollection>?> showMilestoneParticipantPickerSheet({
  required BuildContext context,
  required List<PersonCollection> selected,
  required IsarPersonDataSource personDs,
}) {
  return showModalBottomSheet<List<PersonCollection>>(
    context: context,
    backgroundColor: AppTheme.paper,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppTheme.radiusSheet),
      ),
    ),
    builder: (sheetContext) {
      final maxH = MediaQuery.sizeOf(sheetContext).height * 0.78;
      return SafeArea(
        child: SizedBox(
          height: maxH,
          child: _MilestonePeopleGridBody(
            initiallySelected: selected,
            personDs: personDs,
          ),
        ),
      );
    },
  );
}

class _MilestonePeopleGridBody extends StatefulWidget {
  final List<PersonCollection> initiallySelected;
  final IsarPersonDataSource personDs;

  const _MilestonePeopleGridBody({
    required this.initiallySelected,
    required this.personDs,
  });

  @override
  State<_MilestonePeopleGridBody> createState() =>
      _MilestonePeopleGridBodyState();
}

class _MilestonePeopleGridBodyState extends State<_MilestonePeopleGridBody> {
  List<PersonCollection>? _all;
  Object? _loadError;
  late final Set<String> _selectedIds;
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedIds = {for (final p in widget.initiallySelected) p.id};
    _searchCtrl.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final raw = await widget.personDs.fetchAll();
      raw.sort(comparePeopleRootFirst);
      if (!mounted) return;
      setState(() {
        _all = raw;
        _loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e);
    }
  }

  List<PersonCollection> get _filtered {
    final list = _all;
    if (list == null) return const [];
    final q = _searchCtrl.text;
    return list.where((p) => personMatchesQuery(p, q)).toList();
  }

  Future<void> _createNew() async {
    final created = await showQuickCreatePersonSheet(
      context: context,
      personDs: widget.personDs,
      useRootNavigator: true,
    );
    if (!mounted || created == null) return;
    _selectedIds.add(created.id);
    await _load();
  }

  void _toggle(PersonCollection p) {
    setState(() {
      if (_selectedIds.contains(p.id)) {
        _selectedIds.remove(p.id);
      } else {
        _selectedIds.add(p.id);
      }
    });
  }

  void _done() {
    final all = _all ?? const <PersonCollection>[];
    final byId = {for (final p in all) p.id: p};
    for (final p in widget.initiallySelected) {
      byId.putIfAbsent(p.id, () => p);
    }
    final picked = [
      for (final id in _selectedIds)
        if (byId[id] != null) byId[id]!,
    ];
    picked.sort(comparePeopleRootFirst);
    Navigator.pop(context, picked);
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchCtrl.text.trim();
    final filtered = _filtered;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 16, 8),
          child: Text(
            '¿Con quién?',
            style: AppTheme.milestoneTitle.copyWith(fontSize: 26, height: 32 / 26),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            controller: _searchCtrl,
            decoration: InputDecoration(
              hintText: 'Buscar por nombre…',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: query.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => _searchCtrl.clear(),
                    )
                  : null,
            ),
          ),
        ),
        if (_loadError != null)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No se pudo cargar la lista.',
                  textAlign: TextAlign.center,
                  style: AppTheme.ui.copyWith(color: AppTheme.error),
                ),
              ),
            ),
          )
        else if (_all == null)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 16,
                crossAxisSpacing: 8,
                childAspectRatio: 0.78,
              ),
              itemCount: filtered.length + 1,
              itemBuilder: (context, index) {
                if (index == filtered.length) {
                  return _NewPersonCell(onTap: _createNew);
                }
                final p = filtered[index];
                return _PersonGridCell(
                  person: p,
                  selected: _selectedIds.contains(p.id),
                  onTap: () => _toggle(p),
                );
              },
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: _all == null ? null : _done,
              child: const Text('Listo'),
            ),
          ),
        ),
      ],
    );
  }
}

class _PersonGridCell extends StatelessWidget {
  const _PersonGridCell({
    required this.person,
    required this.selected,
    required this.onTap,
  });

  final PersonCollection person;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = personDisplayName(person);
    final initial = name.isEmpty ? '?' : name[0];
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radius),
      child: Column(
        children: [
          PersonCircleAvatar(
            key: ValueKey<String>(
              '${person.id}|${faceImageWidgetCacheKey(person.faceImagePath)}',
            ),
            faceImagePath: person.faceImagePath,
            diameter: 56,
            semanticLabel: name,
            fallbackInitial: initial,
            borderWidth: selected ? 2 : 0,
            borderColor: selected ? AppTheme.ink : null,
          ),
          const SizedBox(height: AppTheme.spaceSm),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppTheme.uiSecondary.copyWith(
              color: selected ? AppTheme.ink : AppTheme.secondary,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}

class _NewPersonCell extends StatelessWidget {
  const _NewPersonCell({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radius),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppTheme.divider),
            ),
            child: const Icon(Icons.add, color: AppTheme.ink),
          ),
          const SizedBox(height: AppTheme.spaceSm),
          Text(
            'Nueva',
            style: AppTheme.uiSecondary,
          ),
        ],
      ),
    );
  }
}
