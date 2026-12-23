import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../injection_container.dart';
import '../../../milestones/data/datasources/isar_person_datasource.dart';
import '../../../milestones/data/models/local/person_collection.dart';
import '../../../home/presentation/pages/main_shell_page.dart';
import 'data_leaving_device_page.dart';

/// Resumen de privacidad del onboarding. El detalle está en [DataLeavingDevicePage].
const kOnboardingPrivacyNote =
    'Tu bitácora se guarda en este dispositivo. No hace falta cuenta. '
    'El mapa y la búsqueda de lugares usan internet.';

/// Onboarding 100% local: sustituye al login clásico cuando la nube está
/// desactivada. Crea el nodo raíz ("yo") en Isar y entra a la bitácora.
class LocalOnboardingView extends StatefulWidget {
  const LocalOnboardingView({super.key});

  @override
  State<LocalOnboardingView> createState() => _LocalOnboardingViewState();
}

class _LocalOnboardingViewState extends State<LocalOnboardingView> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  int _step = 0;
  bool _saving = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _saving = true);
    final ds = sl<IsarPersonDataSource>();
    final name = _nameController.text.trim();

    final person = PersonCollection()
      ..id = const Uuid().v4()
      ..name = name
      ..firstName = name
      ..lastName = null
      ..birthDate = null
      ..isMe = true
      ..isSynced = false;

    try {
      await ds.upsert(person);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo guardar tu perfil: $e')),
      );
      return;
    }

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const MainShellPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.cream,
      body: SafeArea(
        child: _step == 0 ? _buildWelcome() : _buildName(),
      ),
    );
  }

  Widget _buildWelcome() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 32, 28, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          const Icon(
            Icons.lock_outline_rounded,
            size: 40,
            color: AppTheme.ink,
          ),
          const SizedBox(height: AppTheme.spaceLg),
          const Text(
            'Tu vida, escrita por ti',
            style: AppTheme.screenTitle,
          ),
          const SizedBox(height: AppTheme.spaceMd),
          const Text(
            kOnboardingPrivacyNote,
            style: AppTheme.uiSecondary,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const DataLeavingDevicePage(),
                  ),
                );
              },
              child: const Text(kDataLeavingDeviceTitle),
            ),
          ),
          const Spacer(),
          FilledButton(
            onPressed: () => setState(() => _step = 1),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
  }

  Widget _buildName() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 32, 28, 24),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '¿Cómo te llamas?',
              style: AppTheme.screenTitle,
            ),
            const SizedBox(height: AppTheme.spaceSm),
            const Text(
              'Como quieras que te llamemos.',
              style: AppTheme.uiSecondary,
            ),
            const SizedBox(height: AppTheme.spaceXl),
            TextFormField(
              controller: _nameController,
              enabled: !_saving,
              textCapitalization: TextCapitalization.words,
              keyboardType: TextInputType.name,
              autofillHints: const [],
              textInputAction: TextInputAction.done,
              style: AppTheme.ui,
              decoration: const InputDecoration(
                labelText: 'Nombre o mote',
              ),
              validator: (value) {
                if ((value ?? '').trim().isEmpty) {
                  return 'Escribe tu nombre para continuar.';
                }
                return null;
              },
              onFieldSubmitted: (_) => _start(),
            ),
            const Spacer(),
            FilledButton(
              onPressed: _saving ? null : _start,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Empezar mi bitácora'),
            ),
          ],
        ),
      ),
    );
  }
}
