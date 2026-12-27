import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/services/complete_story_prompt_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../injection_container.dart';
import '../bloc/create_milestone_cubit.dart';
import '../complete_story_topics.dart';

/// «¿Por dónde empezamos?» y las preguntas de cada tema.
class CompleteStoryPage extends StatefulWidget {
  const CompleteStoryPage({super.key});

  @override
  State<CompleteStoryPage> createState() => _CompleteStoryPageState();
}

class _CompleteStoryPageState extends State<CompleteStoryPage> {
  var _savedAny = false;

  Future<void> _openTopic(CompleteStoryTopic topic) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => BlocProvider(
          create: (_) => sl<CreateMilestoneCubit>(),
          child: CompleteStoryTopicPage(topic: topic),
        ),
      ),
    );
    if (saved == true) _savedAny = true;
  }

  Future<void> _finish() async {
    await CompleteStoryPromptStore().markDone();
    if (mounted) Navigator.pop(context, _savedAny);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: TextButton(
          onPressed: () => Navigator.pop(context, _savedAny),
          child: const Text('Cancelar'),
        ),
        leadingWidth: 96,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        children: [
          const Text('¿Por dónde empezamos?', style: AppTheme.screenTitle),
          const SizedBox(height: AppTheme.spaceLg),
          for (final topic in kCompleteStoryTopics) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(topic.label, style: AppTheme.ui),
              trailing: const Icon(Icons.chevron_right, color: AppTheme.secondary),
              onTap: () => _openTopic(topic),
            ),
            const Divider(height: 1, color: AppTheme.divider),
          ],
          const SizedBox(height: AppTheme.spaceLg),
          FilledButton(
            onPressed: _finish,
            child: const Text('Terminar'),
          ),
        ],
      ),
    );
  }
}

class CompleteStoryTopicPage extends StatefulWidget {
  const CompleteStoryTopicPage({super.key, required this.topic});

  final CompleteStoryTopic topic;

  @override
  State<CompleteStoryTopicPage> createState() => _CompleteStoryTopicPageState();
}

class _CompleteStoryTopicPageState extends State<CompleteStoryTopicPage> {
  late final List<TextEditingController> _answers;
  final _yearController = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _answers = [
      for (final _ in widget.topic.questions) TextEditingController(),
    ];
  }

  @override
  void dispose() {
    for (final c in _answers) {
      c.dispose();
    }
    _yearController.dispose();
    super.dispose();
  }

  void _save() {
    final year = int.tryParse(_yearController.text.trim());
    final narrative = completeStoryNarrative(
      widget.topic,
      _answers.map((c) => c.text).toList(),
    );
    if (narrative.isEmpty) {
      setState(() => _error = 'Escribe al menos una respuesta.');
      return;
    }
    if (!completeStoryYearIsValid(year)) {
      setState(() => _error = 'Indica un año entre 1900 y hoy.');
      return;
    }
    setState(() => _error = null);
    context.read<CreateMilestoneCubit>().submit(
          title: widget.topic.label,
          userNote: narrative,
          eventDate: DateTime(year!, 1, 1),
          datePrecision: 'year',
          categoryId: widget.topic.categoryId,
        );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<CreateMilestoneCubit, CreateMilestoneState>(
      listener: (context, state) {
        if (state is CreateMilestoneSuccess) {
          Navigator.pop(context, true);
        }
        if (state is CreateMilestoneError) {
          setState(() => _error = state.message);
        }
      },
      builder: (context, state) {
        final saving = state is CreateMilestoneSubmitting;
        return Scaffold(
          appBar: AppBar(
            leading: TextButton(
              onPressed: saving ? null : () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            leadingWidth: 96,
            title: Text(widget.topic.label),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            children: [
              for (var i = 0; i < widget.topic.questions.length; i++) ...[
                Text(widget.topic.questions[i], style: AppTheme.ui),
                const SizedBox(height: AppTheme.spaceSm),
                TextField(
                  controller: _answers[i],
                  enabled: !saving,
                  minLines: 2,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  style: AppTheme.story.copyWith(fontSize: 17, height: 26 / 17),
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: AppTheme.spaceLg),
              ],
              const Text('¿En qué año fue?', style: AppTheme.ui),
              const SizedBox(height: AppTheme.spaceSm),
              TextField(
                controller: _yearController,
                enabled: !saving,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: '2012',
                ),
                onChanged: (value) {
                  final year = int.tryParse(value.trim());
                  setState(() {
                    _error = completeStoryYearIsValid(year)
                        ? null
                        : _error;
                  });
                },
              ),
              const SizedBox(height: AppTheme.spaceSm),
              Text(
                _yearPreview(),
                style: AppTheme.uiSecondary,
              ),
              if (_error != null) ...[
                const SizedBox(height: AppTheme.spaceSm),
                Text(_error!, style: AppTheme.ui.copyWith(color: AppTheme.error)),
              ],
              const SizedBox(height: AppTheme.spaceLg),
              FilledButton(
                onPressed: saving ? null : _save,
                child: Text(saving ? 'Guardando…' : 'Guardar hito'),
              ),
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(context, false),
                child: const Text('Saltar'),
              ),
            ],
          ),
        );
      },
    );
  }

  String _yearPreview() {
    final year = int.tryParse(_yearController.text.trim());
    if (!completeStoryYearIsValid(year)) {
      return 'Se mostrará como «Hacia $year».';
    }
    return 'Se mostrará como «Hacia $year».';
  }
}
