import 'package:flutter/material.dart';

import '../../../../core/services/complete_story_prompt_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../injection_container.dart';
import '../../data/datasources/isar_person_datasource.dart';
import '../pages/complete_story_page.dart';

/// Tarjeta del timeline que invita a completar la historia.
class CompleteStoryCard extends StatelessWidget {
  const CompleteStoryCard({
    super.key,
    required this.name,
    required this.onStart,
    required this.onLater,
  });

  final String name;
  final VoidCallback onStart;
  final VoidCallback onLater;

  String get greeting {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return 'Hola. ¿Quieres contarme más sobre ti?';
    }
    return 'Hola, $trimmed. ¿Quieres contarme más sobre ti?';
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.paper,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radius),
        side: const BorderSide(color: AppTheme.divider),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spaceMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(greeting, style: AppTheme.milestoneTitle.copyWith(fontSize: 22)),
            const SizedBox(height: AppTheme.spaceSm),
            Text(
              'Tu formación, tu trabajo, dónde has vivido. Lo convertimos en hitos de tu vida.',
              style: AppTheme.uiSecondary,
            ),
            const SizedBox(height: AppTheme.spaceMd),
            Row(
              children: [
                FilledButton(
                  onPressed: onStart,
                  child: const Text('Sí, empezamos'),
                ),
                const SizedBox(width: AppTheme.spaceSm),
                TextButton(
                  onPressed: onLater,
                  child: const Text('Ahora no'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Carga el nombre y decide si la tarjeta sigue visible.
class CompleteStoryBanner extends StatefulWidget {
  const CompleteStoryBanner({super.key, required this.onMilestonesChanged});

  final VoidCallback onMilestonesChanged;

  @override
  State<CompleteStoryBanner> createState() => _CompleteStoryBannerState();
}

class _CompleteStoryBannerState extends State<CompleteStoryBanner> {
  final _store = CompleteStoryPromptStore();
  var _visible = false;
  var _name = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final show = await _store.shouldShow();
    var name = '';
    try {
      final root = await sl<IsarPersonDataSource>().getRootUser();
      name = (root?.name ?? '').trim();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _visible = show;
      _name = name;
    });
  }

  Future<void> _start() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CompleteStoryPage()),
    );
    if (!mounted) return;
    await _load();
    if (changed == true) widget.onMilestonesChanged();
  }

  Future<void> _later() async {
    await _store.snoozeForSevenDays();
    if (mounted) setState(() => _visible = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spaceMd,
        AppTheme.spaceMd,
        AppTheme.spaceMd,
        AppTheme.spaceSm,
      ),
      child: CompleteStoryCard(
        name: _name,
        onStart: _start,
        onLater: _later,
      ),
    );
  }
}
