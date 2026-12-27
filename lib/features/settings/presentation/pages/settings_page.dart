import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/config/app_flags.dart';
import '../../../../core/dev/dev_seed_data.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/person_ui_filters.dart';
import '../../../../core/utils/bitacora_backup_json.dart';
import '../../../../core/utils/missing_backup_files.dart';
import '../../../../core/utils/picked_file_utf8_text.dart';
import '../../../../core/services/bitacora_drive_import_probe.dart';
import '../../../../core/services/cloud_sync_service.dart';
import '../../../../core/services/cloud_sync_status_store.dart';
import '../../../../core/services/premium_service.dart';
import '../../../sync/data/services/sync_service.dart';
import '../../../sync/schedule_cloud_sync.dart';
import '../../../../injection_container.dart';
import '../../../profile/domain/entities/user_profile_details.dart';
import '../../../profile/domain/repositories/profile_repository.dart';
import '../../../auth/presentation/bloc/auth_cubit.dart';
import '../../../milestones/data/datasources/isar_person_datasource.dart';
import '../../../milestones/data/models/local/person_collection.dart';
import 'manage_locations_page.dart';
import 'manage_categories_page.dart';
import 'storage_usage_page.dart';
import '../../../milestones/presentation/widgets/person_avatar_badge.dart'
    show PersonCircleAvatar, faceImageWidgetCacheKey;
import '../../../profile/presentation/pages/data_leaving_device_page.dart';
import '../../../profile/presentation/pages/local_user_profile_page.dart';
import '../../../profile/presentation/widgets/profile_timeline_hint.dart';
import '../../../profile/presentation/pages/profile_page.dart';
import '../../../milestones/domain/usecases/export_bitacora_usecase.dart';
import '../bloc/export_cubit.dart';
import '../bloc/import_cubit.dart';
import '../widgets/account_settings_widgets.dart';
import '../widgets/google_drive_reauth_banner.dart';
import '../../../premium/presentation/pages/paywall_view.dart';
import '../../../premium/presentation/pages/premium_dashboard_view.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => sl<ExportCubit>()),
        BlocProvider(create: (_) => sl<ImportCubit>()),
      ],
      child: const _SettingsView(),
    );
  }
}

Future<void> _handleBitacoraImportSuccess(
  BuildContext context,
  ImportSuccess state,
) async {
  var message = state.imported == 0
      ? 'Importación completada (0 hitos nuevos).'
      : 'Importados ${state.imported} hito${state.imported == 1 ? '' : 's'}.';

  final auth = context.read<AuthCubit>().state;
  if (auth is AuthAuthenticated && auth.isPremium) {
    if (sl.isRegistered<SyncService>()) {
      await sl<SyncService>().markAllLocalRowsPending();
      scheduleCloudDataSyncAfterLocalRestore();
    }
    if (sl.isRegistered<CloudSyncService>()) {
      final restore =
          await sl<CloudSyncService>().restoreMilestoneMediaFromDrive(force: true);
      if (restore.anyWork) {
        message +=
            ' Medios enlazados desde Drive: ${restore.filesLinked} archivo(s) '
            'en ${restore.milestonesTouched} hito(s).';
      }
    }
  }

  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message)),
  );
  if (state.missingFiles.isNotEmpty && context.mounted) {
    await _showMissingFilesDialog(
      context,
      missing: state.missingFiles,
      action: 'importar',
    );
  }
  if (context.mounted) context.read<ImportCubit>().reset();
}

Future<void> _showMissingFilesDialog(
  BuildContext context, {
  required List<MissingBackupFile> missing,
  required String action,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(
        'Faltan ${missing.length} archivo${missing.length == 1 ? '' : 's'}',
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Text(
            missingBackupFilesMessage(missing, action: action),
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Entendido'),
        ),
      ],
    ),
  );
}

class _SettingsView extends StatelessWidget {
  const _SettingsView();

  static Future<void> runBitacoraImport(BuildContext context) async {
    final importCubit = context.read<ImportCubit>();
    if (importCubit.state is ImportLoading) return;

    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['json', 'zip'],
    );
    if (!context.mounted) return;
    if (picked == null) return;

    final path = picked.path?.trim() ?? '';
    final name = picked.name.toLowerCase();
    final isZip = name.endsWith('.zip') || path.toLowerCase().endsWith('.zip');
    if (isZip) {
      if (path.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo leer la ruta del ZIP.'),
          ),
        );
        return;
      }
      final preview = await importCubit.previewZip(path);
      if (!context.mounted) return;
      if (preview == null) return;
      if (preview.milestoneCount == 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se encontraron hitos válidos en el ZIP.'),
          ),
        );
        importCubit.reset();
        return;
      }
      final missingHint = preview.missingFiles.isEmpty
          ? ''
          : '\n\n${missingBackupFilesMessage(preview.missingFiles, action: 'importar')}';
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Importar ZIP'),
          content: SingleChildScrollView(
            child: Text(
              'Se importarán ${preview.milestoneCount} hito(s) y se restaurarán '
              'fotos, vídeos, miniaturas, voces y caras.\n\n'
              'El ZIP no va cifrado. Cualquiera con el archivo puede leer la bitácora y los medios.'
              '$missingHint\n\n'
              '¿Continuar?',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Importar'),
            ),
          ],
        ),
      );
      if (ok != true || !context.mounted) {
        importCubit.reset();
        return;
      }
      await importCubit.importZip(path);
      return;
    }

    String? text;
    try {
      text = await readPickedFileAsUtf8Text(picked);
    } on FormatException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El archivo no es UTF-8 válido.')),
      );
      return;
    }
    if (text == null || text.isEmpty) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo leer el archivo.')),
      );
      return;
    }
    final n = BitacoraBackupJson.countMilestones(text);
    if (!context.mounted) return;
    if (n == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se encontraron hitos válidos en el JSON.'),
        ),
      );
      return;
    }

    var driveFolderHint = '';
    if (sl<PremiumService>().isPremium &&
        sl.isRegistered<BitacoraDriveImportProbe>()) {
      final probe = await sl<BitacoraDriveImportProbe>().probeFromJson(text);
      if (probe.hasMatches && context.mounted) {
        driveFolderHint =
            '\n\nCarpetas de imágenes anteriores detectadas en Google Drive '
            '(LifeTime_App/Media): ${probe.count} hito(s) con archivos que coinciden '
            'por id. Tras importar se intentará reconstruir los medios desde la nube.';
      }
    }
    if (!context.mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Importar hitos'),
        content: Text(
          'Se importarán $n hito(s). En archivos v3 también se fusionan personas, '
          'categorías personalizadas, sitios guardados, grupos, enlaces y relaciones '
          'cuando el JSON las incluya. Los hitos con el mismo id sustituyen al local. '
          'Los JSON antiguos siguen importándose; si faltan fotos o vídeos se indicará cuáles.'
          '$driveFolderHint\n\n'
          '¿Continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Importar'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await importCubit.importJson(text);
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<ExportCubit, ExportState>(
          listener: (context, state) {
            if (state is ExportReady) {
              unawaited(_onJsonExportReady(context, state.result));
            }
            if (state is ExportZipReady) {
              unawaited(_onZipExportReady(context, state));
            }
            if (state is ExportError) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(state.message),
                  backgroundColor: Colors.red.shade700,
                ),
              );
            }
          },
        ),
        BlocListener<ImportCubit, ImportState>(
          listener: (context, state) {
            if (state is ImportSuccess) {
              unawaited(_handleBitacoraImportSuccess(context, state));
            }
            if (state is ImportError) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(state.message),
                  backgroundColor: Colors.red.shade700,
                ),
              );
              context.read<ImportCubit>().reset();
            }
          },
        ),
      ],
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('Ajustes'),
        ),
        body: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            const GoogleDriveReauthBanner(),
            if (!AppFlags.kIsCloudEnabled)
              _LocalProfileTile()
            else
              BlocBuilder<AuthCubit, AuthState>(
                builder: (context, auth) {
                  if (auth is! AuthAuthenticated) {
                    return const SizedBox.shrink();
                  }
                  final dn = auth.user.displayName?.trim();
                  final label =
                      (dn != null && dn.isNotEmpty) ? dn : auth.user.email;
                  final photo = auth.user.photoUrl;
                  return Column(
                    children: [
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        leading: CircleAvatar(
                          radius: 28,
                          backgroundColor: AppTheme.navy.withValues(alpha: 0.12),
                          backgroundImage: photo != null && photo.isNotEmpty
                              ? NetworkImage(photo)
                              : null,
                          child: photo == null || photo.isEmpty
                              ? Text(
                                  label.isNotEmpty
                                      ? label[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.navy,
                                  ),
                                )
                              : null,
                        ),
                        title: const Text('Mi perfil'),
                        subtitle: Text(label),
                        trailing: const Icon(
                          Icons.chevron_right,
                          color: AppTheme.navy,
                        ),
                        onTap: () {
                          Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (_) => const ProfilePage(),
                            ),
                          );
                        },
                      ),
                      const Divider(height: 1),
                    ],
                  );
                },
              ),
            const SettingsSectionHeader(label: 'Mis datos'),
            const _UpcomingBirthdaysTile(),
            ListTile(
              leading: const Icon(Icons.place_outlined, color: AppTheme.navy),
              title: const Text('Mis sitios'),
              subtitle: const Text('Tus sitios guardados'),
              trailing: const Icon(Icons.chevron_right, color: AppTheme.navy),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ManageLocationsPage(),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.category_outlined, color: AppTheme.navy),
              title: const Text('Categorías'),
              subtitle: const Text('Crea y personaliza categorías'),
              trailing: const Icon(Icons.chevron_right, color: AppTheme.navy),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ManageCategoriesPage(),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined, color: AppTheme.navy),
              title: const Text(kDataLeavingDeviceTitle),
              subtitle: const Text('Mapa, búsqueda de lugares y ubicación'),
              trailing: const Icon(Icons.chevron_right, color: AppTheme.navy),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const DataLeavingDevicePage(),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.pie_chart_outline, color: AppTheme.navy),
              title: const Text('Almacenamiento'),
              subtitle: const Text('Espacio usado: imágenes, vídeos y datos'),
              trailing: const Icon(Icons.chevron_right, color: AppTheme.navy),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const StorageUsagePage(),
                ),
              ),
            ),
            if (AppFlags.kEnableDevSeed) ...[
              const SettingsSectionHeader(label: 'Desarrollo'),
              ListTile(
                leading: const Icon(Icons.science_outlined, color: AppTheme.navy),
                title: const Text('Generar datos de demostración'),
                subtitle: const Text(
                  '200 hitos (~5 fotos), 150 lugares y 1000 personas con relaciones',
                ),
                onTap: () => _runDevSeed(context),
              ),
              ListTile(
                leading: Icon(Icons.delete_sweep_outlined, color: Colors.red.shade700),
                title: const Text('Borrar datos de demostración'),
                subtitle: const Text('Elimina hitos, lugares, personas y vínculos'),
                onTap: () => _wipeDevSeed(context),
              ),
            ],
            BlocBuilder<AuthCubit, AuthState>(
              builder: (context, auth) {
                if (auth is! AuthAuthenticated) {
                  return const SizedBox.shrink();
                }
                return Column(
                  children: [
                    const SettingsSectionHeader(label: 'Premium'),
                    ListTile(
                      leading: Icon(
                        auth.isPremium
                            ? Icons.workspace_premium_outlined
                            : Icons.star_outline,
                        color: AppTheme.navy,
                      ),
                      title: Text(
                        auth.isPremium ? 'Panel Premium' : 'Pasar a Premium',
                      ),
                      subtitle: Text(
                        auth.isPremium
                            ? 'Almacenamiento, Drive y sincronización'
                            : 'Respaldo en la nube y funciones avanzadas',
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: AppTheme.navy,
                      ),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => auth.isPremium
                                ? const PremiumDashboardView()
                                : const PaywallView(),
                          ),
                        );
                      },
                    ),
                    const Divider(height: 1),
                  ],
                );
              },
            ),
            const SettingsSectionHeader(label: 'Copia de seguridad'),
            const _CloudBackupStatusTile(),
            const _ExportTile(),
            const _ImportTile(),
          ],
        ),
      ),
    );
  }

  Future<void> _onJsonExportReady(
    BuildContext context,
    ExportResult result,
  ) async {
    if (result.missingFiles.isNotEmpty) {
      await _showMissingFilesDialog(
        context,
        missing: result.missingFiles,
        action: 'exportar',
      );
    }
    if (!context.mounted) return;
    _showFormatSheet(context, result.json, result.markdown);
  }

  Future<void> _onZipExportReady(
    BuildContext context,
    ExportZipReady state,
  ) async {
    if (state.missingFiles.isNotEmpty) {
      await _showMissingFilesDialog(
        context,
        missing: state.missingFiles,
        action: 'exportar',
      );
    }
    if (!context.mounted) return;
    final share = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ZIP listo'),
        content: const Text(
          'El ZIP no va cifrado. Cualquiera con el archivo puede leer la bitácora y los medios.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cerrar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Compartir'),
          ),
        ],
      ),
    );
    if (share == true) {
      final now = DateTime.now();
      final dateTag =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      await SharePlus.instance.share(
        ShareParams(
          subject: 'Mi Bitácora LifeTime',
          files: [
            XFile(
              state.zipPath,
              mimeType: 'application/zip',
              name: 'lifetime-bitacora-$dateTag.zip',
            ),
          ],
        ),
      );
    }
    if (context.mounted) context.read<ExportCubit>().reset();
  }

  void _showFormatSheet(
      BuildContext context, String jsonContent, String mdContent) {
    final now = DateTime.now();
    final dateTag =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFD4D4B8),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Exportar bitácora',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'JSON para copias antiguas, o ZIP con todos los medios. El ZIP no va cifrado.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.black54,
                        ),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.folder_zip_outlined, color: AppTheme.navy),
              title: const Text('ZIP completo'),
              subtitle: const Text(
                'JSON y medios. El ZIP no va cifrado.',
              ),
              onTap: () {
                Navigator.pop(sheetCtx);
                context.read<ExportCubit>().exportZip();
              },
            ),
            ListTile(
              leading: const Icon(Icons.data_object_outlined,
                  color: AppTheme.navy),
              title: const Text('JSON'),
              subtitle: const Text('Compartir archivo .json'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _shareFile(
                  content: jsonContent,
                  filename: 'lifetime-bitacora-$dateTag.json',
                  mimeType: 'application/json',
                  subject: 'Mi Bitácora LifeTime',
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy_outlined, color: AppTheme.navy),
              title: const Text('Copiar JSON'),
              subtitle: const Text('Al portapapeles en este dispositivo'),
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: jsonContent));
                if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('JSON copiado al portapapeles'),
                    ),
                  );
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.article_outlined, color: AppTheme.navy),
              title: const Text('Markdown'),
              subtitle: const Text('Para leer en Obsidian o cualquier editor'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _shareFile(
                  content: mdContent,
                  filename: 'lifetime-bitacora-$dateTag.md',
                  mimeType: 'text/markdown',
                  subject: 'Mi Bitácora LifeTime',
                );
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _shareFile({
    required String content,
    required String filename,
    required String mimeType,
    required String subject,
  }) async {
    final bytes = Uint8List.fromList(utf8.encode(content));
    await SharePlus.instance.share(
      ShareParams(
        subject: subject,
        files: [XFile.fromData(bytes, mimeType: mimeType, name: filename)],
      ),
    );
  }

  Future<void> _runDevSeed(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cream,
        title: const Text('Generar datos de demostración'),
        content: const Text(
          'Se añadirán 1000 personas con relaciones, 150 lugares y 200 hitos '
          '(con unas 5 fotos generadas cada uno). Puede tardar unos segundos.\n\n'
          '¿Continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Generar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final progress = ValueNotifier<String>('Preparando…');
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.cream,
        content: Row(
          children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: ValueListenableBuilder<String>(
                valueListenable: progress,
                builder: (_, msg, __) => Text(msg),
              ),
            ),
          ],
        ),
      ),
    );

    try {
      final summary =
          await DevSeedData.run(onProgress: (m) => progress.value = m);
      if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
      messenger.showSnackBar(
        SnackBar(content: Text('Datos creados: $summary')),
      );
    } catch (e) {
      if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text('No se pudieron generar los datos: $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      progress.dispose();
    }
  }

  Future<void> _wipeDevSeed(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cream,
        title: const Text('Borrar datos de demostración'),
        content: const Text(
          'Se eliminarán TODOS los hitos, lugares, personas (excepto tú) y '
          'vínculos de este dispositivo. Esta acción no se puede deshacer.\n\n'
          '¿Continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await DevSeedData.wipeAll();
      messenger.showSnackBar(
        const SnackBar(content: Text('Datos de demostración borrados.')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('No se pudieron borrar: $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }
}

Future<List<PersonCollection>> _loadPeopleForBirthdays() async {
  final ds = sl<IsarPersonDataSource>();
  final raw = await ds.fetchAll();

  if (!AppFlags.kIsCloudEnabled) {
    return raw;
  }

  final contacts = withoutLinkedCurrentUser(raw);
  final u = sl<SupabaseClient>().auth.currentUser;
  if (u == null) return contacts;

  final linked = raw
      .where((p) => (p.linkedUserId ?? '').trim() == u.id.trim())
      .firstOrNull;
  if (linked != null) {
    return [...contacts, linked];
  }
  return contacts;
}

class _UpcomingBirthdayEntry {
  const _UpcomingBirthdayEntry({
    required this.displayName,
    required this.nextDate,
    this.faceImagePath,
    this.avatarUrl,
  });

  final String displayName;
  final DateTime nextDate;
  final String? faceImagePath;
  final String? avatarUrl;
}

String _formatUpcomingBirthdayDate(DateTime date, DateTime reference) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  if (date.year != reference.year) {
    return '$day/$month/${date.year}';
  }
  return '$day/$month';
}

List<_UpcomingBirthdayEntry> _collectUpcomingBirthdays(
  List<PersonCollection> people, {
  UserProfileDetails? selfProfile,
  int daysAhead = 30,
}) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  DateTime nextOccurrence(DateTime birth) {
    final candidate = DateTime(now.year, birth.month, birth.day);
    if (candidate.isBefore(today)) {
      return DateTime(now.year + 1, birth.month, birth.day);
    }
    return candidate;
  }

  int daysUntil(DateTime next) {
    final target = DateTime(next.year, next.month, next.day);
    return target.difference(today).inDays;
  }

  final out = <_UpcomingBirthdayEntry>[];
  final coveredSelfBirthday = <String>{};

  for (final p in people) {
    final birth = p.birthDate;
    if (birth == null) continue;
    final name = p.name.trim();
    if (name.isEmpty) continue;
    final next = nextOccurrence(birth);
    if (daysUntil(next) > daysAhead) continue;
    out.add(
      _UpcomingBirthdayEntry(
        displayName: name,
        nextDate: next,
        faceImagePath: p.faceImagePath,
      ),
    );
    if (p.isMe) {
      coveredSelfBirthday.add('${birth.month}-${birth.day}');
    }
  }

  final selfBirth = selfProfile?.birthDate;
  if (selfBirth != null) {
    final key = '${selfBirth.month}-${selfBirth.day}';
    if (!coveredSelfBirthday.contains(key)) {
      final next = nextOccurrence(selfBirth);
      if (daysUntil(next) <= daysAhead) {
        final dn = (selfProfile!.displayName).trim();
        final fn = (selfProfile.firstName ?? '').trim();
        final ln = (selfProfile.lastName ?? '').trim();
        final composed =
            [fn, ln].where((s) => s.isNotEmpty).join(' ').trim();
        final name = dn.isNotEmpty
            ? dn
            : (composed.isNotEmpty ? composed : selfProfile.email);
        out.add(
          _UpcomingBirthdayEntry(
            displayName: name,
            nextDate: next,
            avatarUrl: selfProfile.avatarUrl,
          ),
        );
      }
    }
  }

  out.sort((a, b) => a.nextDate.compareTo(b.nextDate));
  return out;
}

Widget _birthdayLeadingAvatar(_UpcomingBirthdayEntry entry) {
  final path = (entry.faceImagePath ?? '').trim();
  if (path.isNotEmpty) {
    return PersonCircleAvatar(
      key: ValueKey<String>(faceImageWidgetCacheKey(path)),
      faceImagePath: path,
      diameter: 44,
      semanticLabel: entry.displayName,
    );
  }

  final url = (entry.avatarUrl ?? '').trim();
  if (url.isNotEmpty) {
    return CircleAvatar(
      radius: 22,
      backgroundColor: AppTheme.navy.withValues(alpha: 0.12),
      backgroundImage: NetworkImage(url),
    );
  }

  final initial =
      entry.displayName.isNotEmpty ? entry.displayName[0].toUpperCase() : '?';
  return CircleAvatar(
    radius: 22,
    backgroundColor: AppTheme.navy.withValues(alpha: 0.12),
    child: Text(
      initial,
      style: const TextStyle(
        fontWeight: FontWeight.w700,
        color: AppTheme.navy,
      ),
    ),
  );
}

class _UpcomingBirthdaysTile extends StatefulWidget {
  const _UpcomingBirthdaysTile();

  @override
  State<_UpcomingBirthdaysTile> createState() => _UpcomingBirthdaysTileState();
}

class _UpcomingBirthdaysTileState extends State<_UpcomingBirthdaysTile> {
  late final Future<
      ({List<PersonCollection> people, UserProfileDetails? profile})> _future =
      _loadBirthdaysData();

  Future<({List<PersonCollection> people, UserProfileDetails? profile})>
      _loadBirthdaysData() async {
    final people = await _loadPeopleForBirthdays();
    UserProfileDetails? profile;
    if (AppFlags.kIsCloudEnabled) {
      final u = sl<SupabaseClient>().auth.currentUser;
      if (u != null) {
        final r = await sl<ProfileRepository>().fetchUserProfile(
          userId: u.id,
          emailFallback: u.email ?? '',
        );
        profile = r.fold((_) => null, (d) => d);
      }
    }
    return (people: people, profile: profile);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<
        ({List<PersonCollection> people, UserProfileDetails? profile})>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox.shrink();
        }
        final data = snapshot.data;
        if (data == null) return const SizedBox.shrink();

        final now = DateTime.now();
        final upcoming = _collectUpcomingBirthdays(
          data.people,
          selfProfile: data.profile,
          daysAhead: 30,
        );
        if (upcoming.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SettingsSectionHeader(label: 'Cumpleaños próximos'),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text(
                'En los próximos 30 días',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.black54,
                    ),
              ),
            ),
            for (final entry in upcoming)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                leading: _birthdayLeadingAvatar(entry),
                title: Text(
                  entry.displayName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(_formatUpcomingBirthdayDate(entry.nextDate, now)),
              ),
            const Divider(height: 1),
          ],
        );
      },
    );
  }
}

class _CloudBackupStatusTile extends StatefulWidget {
  const _CloudBackupStatusTile();

  @override
  State<_CloudBackupStatusTile> createState() => _CloudBackupStatusTileState();
}

class _CloudBackupStatusTileState extends State<_CloudBackupStatusTile> {
  @override
  void initState() {
    super.initState();
    if (sl.isRegistered<CloudSyncStatusStore>()) {
      unawaited(sl<CloudSyncStatusStore>().hydrate());
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      builder: (context, auth) {
        if (auth is! AuthAuthenticated || !auth.isPremium) {
          return const SizedBox.shrink();
        }
        if (!sl.isRegistered<CloudSyncStatusStore>()) {
          return const SizedBox.shrink();
        }
        final store = sl<CloudSyncStatusStore>();
        return ValueListenableBuilder<DateTime?>(
          valueListenable: store.lastSuccessUtc,
          builder: (context, lastUtc, _) {
            final subtitle = lastUtc == null
                ? 'Aún no hay una copia completa en la nube. Sincroniza con Premium.'
                : 'Última copia en nube: ${CloudSyncStatusStore.formatForDisplay(lastUtc)}';
            return ListTile(
              leading: const Icon(Icons.cloud_done_outlined, color: AppTheme.navy),
              title: const Text('Respaldo en la nube'),
              subtitle: Text(subtitle),
            );
          },
        );
      },
    );
  }
}

class _ImportTile extends StatelessWidget {
  const _ImportTile();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ImportCubit, ImportState>(
      builder: (context, state) {
        final loading = state is ImportLoading;
        return ListTile(
          leading: const Icon(Icons.upload_file_outlined, color: AppTheme.navy),
          title: const Text('Importar hitos'),
          subtitle: const Text(
            'JSON antiguo o ZIP con medios. El ZIP no va cifrado.',
          ),
          trailing: loading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.navy,
                  ),
                )
              : const Icon(Icons.chevron_right, color: AppTheme.navy),
          onTap: loading ? null : () => _SettingsView.runBitacoraImport(context),
        );
      },
    );
  }
}

// ── Export tile ───────────────────────────────────────────────────────────────

class _ExportTile extends StatelessWidget {
  const _ExportTile();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ExportCubit, ExportState>(
      builder: (context, state) {
        final isLoading = state is ExportLoading;
        return ListTile(
          leading: const Icon(Icons.download_outlined, color: AppTheme.navy),
          title: const Text('Exportar datos'),
          subtitle: const Text(
            'ZIP con fotos, vídeos, voces y caras, o JSON / Markdown. El ZIP no va cifrado.',
          ),
          trailing: isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: AppTheme.navy),
                )
              : const Icon(Icons.chevron_right, color: AppTheme.navy),
          onTap: isLoading
              ? null
              : () => context.read<ExportCubit>().export(),
        );
      },
    );
  }
}

class _LocalProfileTile extends StatefulWidget {
  const _LocalProfileTile();

  @override
  State<_LocalProfileTile> createState() => _LocalProfileTileState();
}

class _LocalProfileTileState extends State<_LocalProfileTile> {
  late Future<PersonCollection?> _rootFuture;

  @override
  void initState() {
    super.initState();
    _rootFuture = sl<IsarPersonDataSource>().getRootUser();
  }

  String _displayName(PersonCollection p) {
    final parts = [p.firstName, p.lastName]
        .where((s) => (s ?? '').trim().isNotEmpty)
        .map((s) => s!.trim());
    final legal = parts.join(' ');
    if (legal.isNotEmpty) return legal;
    return p.name.trim().isEmpty ? 'Sin nombre' : p.name.trim();
  }

  Future<void> _openProfile() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const LocalUserProfilePage(),
      ),
    );
    if (!mounted) return;
    setState(() {
      _rootFuture = sl<IsarPersonDataSource>().getRootUser();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PersonCollection?>(
      future: _rootFuture,
      builder: (context, snapshot) {
        final root = snapshot.data;
        final label = root == null ? 'Configura tu perfil' : _displayName(root);
        return Column(
          children: [
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 6,
              ),
              leading: root == null
                  ? CircleAvatar(
                      radius: 28,
                      backgroundColor: AppTheme.navy.withValues(alpha: 0.12),
                      child: const Icon(
                        Icons.person_outline,
                        color: AppTheme.navy,
                      ),
                    )
                  : PersonCircleAvatar(
                      key: ValueKey<String>(
                        faceImageWidgetCacheKey(root.faceImagePath),
                      ),
                      faceImagePath: root.faceImagePath,
                      diameter: 56,
                      semanticLabel: label,
                    ),
              title: const Text('Mi perfil'),
              subtitle: Text(label),
              trailing: const Icon(
                Icons.chevron_right,
                color: AppTheme.navy,
              ),
              onTap: _openProfile,
            ),
            if (root != null && profileNeedsTimelineHint(root))
              const ProfileTimelineHint(),
            const Divider(height: 1),
          ],
        );
      },
    );
  }
}

