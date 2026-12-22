import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/config/app_flags.dart';
import '../../../../core/failures/failure.dart';
import '../../../../core/services/place_autocomplete_service.dart';
import '../../../../core/models/milestone_location_data.dart';
import '../../../../core/utils/milestone_title_utils.dart';
import '../../../../core/utils/person_display_helpers.dart';
import '../../../../core/services/location_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/constants/milestone_categories.dart';
import '../../../../core/exceptions/duplicate_saved_location_name_exception.dart';
import '../../../../domain/entities/media_item.dart';
import '../../../../domain/entities/milestone.dart';
import '../../../../domain/services/face_cropper_service.dart';
import '../../../../injection_container.dart';
import '../../../../data/datasources/isar_milestone_datasource.dart';
import '../../../milestones/data/datasources/isar_category_datasource.dart';
import '../../../milestones/data/datasources/isar_saved_location_datasource.dart';
import '../../../auth/presentation/bloc/auth_cubit.dart';
import '../../../profile/data/datasources/user_profile_local_datasource.dart';
import '../../../profile/domain/entities/user_profile_details.dart';
import '../bloc/create_milestone_cubit.dart';
import '../bloc/edit_milestone_cubit.dart';
import '../../data/datasources/isar_person_datasource.dart';
import '../../data/models/local/media_item_embed.dart';
import '../../data/models/local/person_collection.dart';
import '../../data/models/local/category_collection.dart';
import '../../data/models/local/saved_location_collection.dart';
import '../widgets/milestone_form_row.dart';
import '../widgets/milestone_form_sections.dart';
import '../widgets/milestone_voice_section.dart';
import '../widgets/face_source_bottom_sheet.dart';
import '../widgets/milestone_participant_picker_sheet.dart';
import '../widgets/person_avatar_badge.dart';
import '../widgets/person_name_alert_dialog.dart';
import '../../../sync/schedule_cloud_sync.dart';
import 'location_picker_page.dart';

int _clampGalleryCoverIndexForCount(int coverIndex, int mediaCount) {
  if (mediaCount <= 0) return 0;
  return coverIndex.clamp(0, mediaCount - 1);
}

int _adjustGalleryCoverAfterRemove({
  required int cover,
  required int removedGlobalIndex,
  required int oldTotalCount,
}) {
  final newLen = oldTotalCount - 1;
  if (newLen <= 0) return 0;
  var c = cover;
  if (removedGlobalIndex < c) {
    c--;
  } else if (removedGlobalIndex == c) {
    c = c.clamp(0, newLen - 1);
  }
  return c.clamp(0, newLen - 1);
}

/// Título cuando el usuario deja el campo en blanco al editar (creación usa
/// [milestoneFallbackTitleFromDescription] en el repositorio con la misma regla).
String milestoneTitleFromDescription(String description) =>
    milestoneFallbackTitleFromDescription(description);

/// Hay contenido suficiente para guardar sin exigir un relato.
bool milestoneFormHasContent({
  required String title,
  required String note,
  required bool hasMedia,
  required bool hasLocation,
  required bool hasPeople,
  bool hasVoice = false,
}) {
  return title.trim().isNotEmpty ||
      note.trim().isNotEmpty ||
      hasMedia ||
      hasLocation ||
      hasPeople ||
      hasVoice;
}

class AddMilestonePage extends StatelessWidget {
  final Milestone? initial;

  const AddMilestonePage({super.key, this.initial});

  @override
  Widget build(BuildContext context) {
    if (initial != null) {
      return BlocProvider(
        create: (_) => sl<EditMilestoneCubit>(),
        child: _EditMilestoneView(milestone: initial!),
      );
    }
    return BlocProvider(
      create: (_) => sl<CreateMilestoneCubit>(),
      child: const _CreateMilestoneView(),
    );
  }
}

// ── Create mode ───────────────────────────────────────────────────────────────

class _CreateMilestoneView extends StatefulWidget {
  const _CreateMilestoneView();

  @override
  State<_CreateMilestoneView> createState() => _CreateMilestoneViewState();
}

class _CreateMilestoneViewState extends State<_CreateMilestoneView> {
  final _titleController = TextEditingController();
  final _noteController = TextEditingController();
  final _picker = ImagePicker();
  final List<PersonCollection> _participants = [];
  final Set<String> _protagonistIds = {};
  final _faceCropService = sl<FaceCropperService>();
  final _personDs = sl<IsarPersonDataSource>();
  final _placeAutocomplete = PlaceAutocompleteService();
  DateTime _selectedDate = DateTime.now();
  String _datePrecision = 'day';
  String _categoryId = 'otros';
  List<CategoryCollection> _categories = const [];
  bool _loadingCategories = true;
  final List<MilestoneMediaDraft> _selectedMedia = [];
  MilestoneLocationData? _pickedPlace;
  int? _savedLocationId;
  String? _voicePath;
  int? _voiceDurationMs;
  int? _importingImagesTotal;
  int _importingImagesDone = 0;

  @override
  void initState() {
    super.initState();
    _loadCategories();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrapSelfFromProfile());
  }

  Future<void> _loadCategories() async {
    try {
      final ds = sl<IsarCategoryDataSource>();
      await ds.ensureSeeded();
      final cats = await ds.fetchAll();
      if (!mounted) return;
      setState(() {
        _categories = cats;
        _loadingCategories = false;
      });
      // Ensure selected id exists.
      if (_categories.isNotEmpty &&
          !_categories.any((c) => c.id == _categoryId)) {
        setState(() => _categoryId = _categories.first.id);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingCategories = false);
    }
  }

  Future<void> _maybeSavePickedPlace() async {
    // Legacy safety: favorite saving is now handled in the picker.
  }

  /// Añade al usuario actual como participante (y protagonista).
  /// En modo local usa la persona Isar con `isMe == true`.
  Future<void> _bootstrapSelfFromProfile() async {
    if (!AppFlags.kIsCloudEnabled) {
      final me = await _personDs.getRootUser();
      if (me == null || !mounted) return;
      if (_participants.any((p) => p.id == me.id)) return;
      setState(() {
        _participants.add(me);
        _protagonistIds.add(me.id);
      });
      return;
    }

    final auth = context.read<AuthCubit>().state;
    if (auth is! AuthAuthenticated) return;
    final userId = auth.user.id.trim();
    if (userId.isEmpty || !mounted) return;

    final profile = await sl<UserProfileLocalDataSource>().getByUserId(userId);
    var me = await _personDs.fetchByLinkedUserId(userId);
    me ??= await _createSelfPersonFromLinkedAccount(
      userId: userId,
      email: auth.user.email,
      profile: profile,
    );
    if (me == null || !mounted) return;
    me = await _hydrateSelfParticipantFace(me, profile, userId);
    if (!mounted) return;
    final self = me;
    if (_participants.any((p) => p.id == self.id)) return;
    setState(() {
      _participants.add(self);
      _protagonistIds.add(self.id);
    });
  }

  /// Persona Isar vinculada a la cuenta; solo si hay fila en [UserProfileCollection] vía [profile].
  Future<PersonCollection?> _createSelfPersonFromLinkedAccount({
    required String userId,
    required String email,
    required UserProfileDetails? profile,
  }) async {
    if (profile == null) return null;
    final nickname = profile.displayName.trim();
    if (nickname.isEmpty) return null;
    final id = const Uuid().v4();
    final c = PersonCollection()
      ..id = id
      ..name = nickname
      ..firstName = profile.firstName
      ..lastName = profile.lastName
      ..birthDate = profile.birthDate
      ..linkedUserId = userId
      ..linkedUserEmail =
          email.trim().isEmpty ? null : email.trim().toLowerCase();
    return _personDs.upsert(c);
  }

  /// Copia el avatar del perfil (ruta local Isar o URL) a `faces/{personId}.jpg`.
  Future<PersonCollection> _hydrateSelfParticipantFace(
    PersonCollection person,
    UserProfileDetails? profile,
    String userId,
  ) async {
    final existing = await _personDs.fetchById(person.id);
    if (existing == null) return person;
    final fp = existing.faceImagePath?.trim();
    if (fp != null && fp.isNotEmpty && File(fp).existsSync()) {
      return existing;
    }

    final profileLocal = sl<UserProfileLocalDataSource>();
    final localSrc = await profileLocal.getLocalAvatarPath(userId);
    final remote = profile?.avatarUrl?.trim() ?? '';

    final appDir = await getApplicationDocumentsDirectory();
    final facesDir = Directory('${appDir.path}/faces');
    if (!facesDir.existsSync()) await facesDir.create(recursive: true);
    final destPath = '${facesDir.path}/${existing.id}.jpg';

    try {
      if (localSrc != null &&
          localSrc.isNotEmpty &&
          File(localSrc).existsSync()) {
        await File(localSrc).copy(destPath);
        if (localSrc != destPath) {
          await profileLocal.patchLocalAvatarPath(userId, destPath);
        }
      } else if (remote.isNotEmpty) {
        final uri = Uri.tryParse(remote);
        if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
          return existing;
        }
        final res = await http
            .get(uri)
            .timeout(const Duration(seconds: 20));
        if (res.statusCode < 200 ||
            res.statusCode >= 300 ||
            res.bodyBytes.isEmpty) {
          return existing;
        }
        await File(destPath).writeAsBytes(res.bodyBytes, flush: true);
        await profileLocal.patchLocalAvatarPath(userId, destPath);
      } else {
        return existing;
      }
    } catch (_) {
      return existing;
    }

    PaintingBinding.instance.imageCache.evict(FileImage(File(destPath)));

    final updated = existing.copyScalars()
      ..faceImagePath = destPath
      ..driveFaceFileId = existing.driveFaceFileId;
    return _personDs.upsert(updated);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    final files = await _picker.pickMultiImage(imageQuality: 72);
    if (files.isEmpty || !mounted) return;
    final n = files.length;
    if (n == 1) {
      setState(() {
        _selectedMedia.add(
          MilestoneMediaDraft(file: File(files.first.path), type: MediaType.image),
        );
      });
      return;
    }
    setState(() {
      _importingImagesTotal = n;
      _importingImagesDone = 0;
    });
    try {
      for (var i = 0; i < n; i++) {
        if (!mounted) return;
        setState(() {
          _selectedMedia.add(
            MilestoneMediaDraft(file: File(files[i].path), type: MediaType.image),
          );
          _importingImagesDone = i + 1;
        });
        if (i < n - 1) await Future<void>.delayed(Duration.zero);
      }
    } finally {
      if (mounted) {
        setState(() {
          _importingImagesTotal = null;
          _importingImagesDone = 0;
        });
      }
    }
  }

  Future<void> _pickVideo() async {
    final xFile = await _picker.pickVideo(source: ImageSource.gallery);
    if (xFile == null || !mounted) return;
    setState(() {
      _selectedMedia.add(MilestoneMediaDraft(file: File(xFile.path), type: MediaType.video));
    });
  }

  void _removeMediaAt(int index) {
    setState(() => _selectedMedia.removeAt(index));
  }

  Future<void> _pickDate(BuildContext context) async {
    final picked = await showMilestoneDateSheet(
      context: context,
      initialDate: _selectedDate,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = picked;
        _datePrecision = 'day';
      });
    }
  }

  Future<void> _editParticipants() async {
    if (!mounted) return;
    final picked = await showMilestoneParticipantPickerSheet(
      context: context,
      selected: List<PersonCollection>.from(_participants),
      personDs: _personDs,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _participants
        ..clear()
        ..addAll(picked);
      _protagonistIds.removeWhere(
        (id) => !_participants.any((p) => p.id == id),
      );
    });
  }

  Future<void> _openPlaceSheet() async {
    final initialQuery = _pickedPlace?.name.trim() ?? '';
    final result = await showPlacePickerSheet(
      context: context,
      initialQuery: initialQuery,
      service: _placeAutocomplete,
    );
    if (!mounted) return;
    if (result != null) {
      setState(() {
        _pickedPlace = result.place;
        _savedLocationId = result.savedLocationId;
      });
    }
  }

  String _categoryLabel() {
    final match = _categories.where((c) => c.id == _categoryId).firstOrNull;
    final name = (match?.name ?? _categoryId).trim();
    if (name.isEmpty) return '';
    return name[0].toUpperCase() + name.substring(1);
  }

  List<MediaItemEmbed> _milestoneImageEmbedsForFacePicker() {
    return _selectedMedia
        .where((m) => m.type == MediaType.image)
        .map((m) => MediaItemEmbed()
          ..localPath = m.file.path
          ..thumbnailPath = m.file.path
          ..mediaType = MediaType.image)
        .toList();
  }

  Future<void> _assignParticipantPhoto(PersonCollection p) async {
    final mediaItems = _milestoneImageEmbedsForFacePicker();

    if (!mounted) return;
    final selection = await showFaceSourceBottomSheet(
      context: context,
      milestoneMediaItems: mediaItems.isEmpty ? null : mediaItems,
    );
    if (selection == null || !mounted) return;

    final cropResult = await _faceCropService.pickAndCrop(
      source: selection.source,
      milestoneImagePath: selection.milestoneImagePath,
    );

    if (!mounted) return;
    await cropResult.fold(
      (failure) async {
        if (failure is! FaceCropCancelledFailure) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(failure.message),
              backgroundColor: Colors.red.shade700,
            ),
          );
        }
      },
      (file) async {
        final saveResult = await _faceCropService.saveForPerson(
          personId: p.id,
          croppedFile: file,
        );
        if (!mounted) return;
        saveResult.fold(
          (failure) => ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(failure.message),
              backgroundColor: Colors.red.shade700,
            ),
          ),
          (updatedPerson) {
            setState(() {
              final idx = _participants.indexWhere((x) => x.id == p.id);
              if (idx != -1) {
                _participants[idx] = p.copyScalars()
                  ..faceImagePath = updatedPerson.faceImagePath
                  ..driveFaceFileId = updatedPerson.driveFaceFileId;
              }
            });
          },
        );
      },
    );
  }

  bool _canSave() => milestoneFormHasContent(
        title: _titleController.text,
        note: _noteController.text,
        hasMedia: _selectedMedia.isNotEmpty,
        hasLocation: _pickedPlace != null,
        hasPeople: _participants.isNotEmpty,
        hasVoice: (_voicePath ?? '').trim().isNotEmpty,
      );

  void _submit(BuildContext context) {
    if (!_canSave()) return;
    final note = _noteController.text.trim();
    final title = _titleController.text.trim();
    final picked = _pickedPlace;
    final usePicked = picked != null;
    final coordsLat = usePicked ? picked.latitude : null;
    final coordsLon = usePicked ? picked.longitude : null;
    context.read<CreateMilestoneCubit>().submit(
          title: title.isEmpty ? null : title,
          userNote: note,
          eventDate: _selectedDate,
          datePrecision: _datePrecision,
          categoryId: _categoryId,
          mediaFiles: _selectedMedia.map((e) => e.file).toList(),
          mediaTypes: _selectedMedia.map((e) => e.type).toList(),
          savedLocationId: _savedLocationId,
          locationName: usePicked ? picked.name.trim() : null,
          locationCity: usePicked ? picked.city : null,
          locationCountry: usePicked ? picked.country : null,
          latitude: coordsLat,
          longitude: coordsLon,
          participants: _participants.map((p) => p.id).toList(),
          protagonistIds: _protagonistIds
              .where((id) => _participants.any((p) => p.id == id))
              .toList(),
          voiceNotePath: _voicePath,
          voiceNoteDurationMs: _voiceDurationMs,
        );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return BlocConsumer<CreateMilestoneCubit, CreateMilestoneState>(
      listener: (context, state) {
        if (state is CreateMilestoneSuccess) {
          _maybeSavePickedPlace();
          Navigator.pop(context, true);
        }
        if (state is CreateMilestoneError) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.message),
              backgroundColor: Colors.red.shade700,
            ),
          );
        }
      },
      builder: (context, state) {
        final isSubmitting = state is CreateMilestoneSubmitting;
        final step = isSubmitting ? state.step : null;

        return Scaffold(
          resizeToAvoidBottomInset: true,
          appBar: AppBar(
            automaticallyImplyLeading: false,
            titleSpacing: AppTheme.spaceSm,
            title: TextButton(
              onPressed: isSubmitting ? null : () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
          ),
          body: Builder(
            builder: (context) {
              final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  AppTheme.spaceMd,
                  AppTheme.spaceSm,
                  AppTheme.spaceMd,
                  AppTheme.spaceMd + keyboardInset,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _titleController,
                      enabled: !isSubmitting,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      style: AppTheme.milestoneTitle,
                      decoration: _plainFieldDecoration('Título (opcional)'),
                    ),
                    const SizedBox(height: AppTheme.spaceMd),
                    TextField(
                      controller: _noteController,
                      minLines: 4,
                      maxLines: null,
                      enabled: !isSubmitting,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      textAlignVertical: TextAlignVertical.top,
                      style: AppTheme.story,
                      decoration: _plainFieldDecoration('Relato (opcional)'),
                    ),
                    const SizedBox(height: AppTheme.spaceLg),
                    MilestoneMediaSection(
                      drafts: _selectedMedia,
                      isSubmitting: isSubmitting,
                      importImagesTotal: _importingImagesTotal,
                      importImagesDone: _importingImagesDone,
                      onPickImages: _pickImages,
                      onPickVideo: _pickVideo,
                      onRemoveDraft: _removeMediaAt,
                    ),
                    const SizedBox(height: AppTheme.spaceLg),
                    MilestoneVoiceSection(
                      enabled: !isSubmitting,
                      path: _voicePath,
                      durationMs: _voiceDurationMs,
                      onChanged: (path, duration) => setState(() {
                        _voicePath = path;
                        _voiceDurationMs = duration;
                      }),
                    ),
                    const SizedBox(height: AppTheme.spaceLg),
                    MilestoneFormRow(
                      label: 'Cuándo',
                      value: formatMilestoneFormDate(
                        _selectedDate,
                        precision: _datePrecision,
                      ),
                      enabled: !isSubmitting,
                      onTap: () => _pickDate(context),
                    ),
                    MilestoneFormRow(
                      label: 'Dónde',
                      value: _pickedPlace?.name,
                      enabled: !isSubmitting,
                      onTap: _openPlaceSheet,
                      onClear: () => setState(() {
                        _pickedPlace = null;
                        _savedLocationId = null;
                      }),
                    ),
                    MilestoneFormRow(
                      label: 'Con quién',
                      enabled: !isSubmitting,
                      onTap: _editParticipants,
                      valueWidget: _participants.isEmpty
                          ? null
                          : _PeopleRowCircles(people: _participants),
                    ),
                    if (_participants.isNotEmpty) ...[
                      const SizedBox(height: AppTheme.spaceSm),
                      MilestoneParticipantsSection(
                        participants: _participants,
                        protagonistIds: _protagonistIds,
                        enabled: !isSubmitting,
                        showAddButton: false,
                        onAdd: _editParticipants,
                        onAssignPhoto: _assignParticipantPhoto,
                        onToggleProtagonist: (p) => setState(() {
                          if (_protagonistIds.contains(p.id)) {
                            _protagonistIds.remove(p.id);
                          } else {
                            _protagonistIds.add(p.id);
                          }
                        }),
                        onRemove: (p) => setState(() {
                          _participants.removeWhere((x) => x.id == p.id);
                          _protagonistIds.remove(p.id);
                        }),
                      ),
                    ],
                    MilestoneFormRow(
                      label: 'Tipo',
                      value: _categoryLabel(),
                      enabled: !isSubmitting && !_loadingCategories,
                      onTap: () async {
                        final picked = await _CategorySelector.openPicker(
                          context,
                          categories: _categories,
                          selectedId: _categoryId,
                        );
                        if (picked != null && mounted) {
                          setState(() => _categoryId = picked);
                        }
                      },
                    ),
                    const Divider(height: 1, color: AppTheme.divider),
                    const SizedBox(height: AppTheme.spaceLg),
                    if (step != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppTheme.spaceSm),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppTheme.navy,
                              ),
                            ),
                            const SizedBox(width: AppTheme.spaceSm),
                            Text(step, style: theme.textTheme.bodySmall),
                          ],
                        ),
                      ),
                    ListenableBuilder(
                      listenable: Listenable.merge([
                        _titleController,
                        _noteController,
                      ]),
                      builder: (context, _) {
                        return _SubmitButton(
                          label: 'Guardar',
                          isSubmitting: isSubmitting,
                          enabled: _canSave(),
                          onPressed: () => _submit(context),
                        );
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

// ── Edit mode ─────────────────────────────────────────────────────────────────

class _EditMilestoneView extends StatefulWidget {
  final Milestone milestone;
  const _EditMilestoneView({required this.milestone});

  @override
  State<_EditMilestoneView> createState() => _EditMilestoneViewState();
}

class _EditMilestoneViewState extends State<_EditMilestoneView> {
  late final TextEditingController _titleController;
  late final TextEditingController _descController;
  late DateTime _selectedDate;
  late String _datePrecision;
  late String _categoryId;
  List<CategoryCollection> _categories = const [];
  bool _loadingCategories = true;
  MilestoneLocationData? _pickedPlace;
  int? _savedLocationId;
  String? _voicePath;
  int? _voiceDurationMs;
  bool _voiceCleared = false;
  final _placeAutocomplete = PlaceAutocompleteService();

  final List<PersonCollection> _participants = [];
  final Set<String> _protagonistIds = {};
  final List<MilestoneMediaDraft> _newMedia = [];
  late List<MediaItem> _existingMedia;
  late int _galleryCoverIndex;
  int? _importingImagesTotal;
  int _importingImagesDone = 0;
  final _picker = ImagePicker();
  final _personDs = sl<IsarPersonDataSource>();
  final _faceCropService = sl<FaceCropperService>();

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.milestone.title);
    _descController =
        TextEditingController(text: widget.milestone.description ?? '');
    _savedLocationId = widget.milestone.savedLocationId;
    _selectedDate = widget.milestone.eventDate;
    _datePrecision =
        widget.milestone.datePrecision.trim().toLowerCase() == 'year'
            ? 'year'
            : 'day';
    _categoryId = (widget.milestone.categoryId ?? 'otros').trim().isEmpty
        ? 'otros'
        : widget.milestone.categoryId!.trim().toLowerCase();
    _existingMedia = List.from(widget.milestone.mediaItems);
    _galleryCoverIndex = _clampGalleryCoverIndexForCount(
      widget.milestone.galleryCoverIndex,
      _existingMedia.length,
    );
    _loadCategories();
    _loadParticipants();
    _protagonistIds
      ..clear()
      ..addAll(widget.milestone.protagonistIds);
    _voicePath = widget.milestone.voiceNotePath;
    _voiceDurationMs = widget.milestone.voiceNoteDurationMs;

    final existingName = (widget.milestone.locationName ?? '').trim();
    if (existingName.isNotEmpty) {
      _pickedPlace = MilestoneLocationData(
        name: existingName,
        city: widget.milestone.locationCity,
        country: widget.milestone.locationCountry,
        latitude: widget.milestone.latitude,
        longitude: widget.milestone.longitude,
      );
    }
  }

  Future<void> _loadCategories() async {
    try {
      final ds = sl<IsarCategoryDataSource>();
      await ds.ensureSeeded();
      final cats = await ds.fetchAll();
      if (!mounted) return;
      setState(() {
        _categories = cats;
        _loadingCategories = false;
      });
      if (_categories.isNotEmpty &&
          !_categories.any((c) => c.id == _categoryId)) {
        setState(() => _categoryId = _categories.first.id);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingCategories = false);
    }
  }

  Future<void> _maybeSavePickedPlace() async {
    // Legacy safety: favorite saving is now handled in the picker.
  }

  Future<void> _loadParticipants() async {
    final ids = widget.milestone.participantIds;
    if (ids.isEmpty) return;
    final loaded = await _personDs.fetchByIds(ids);
    if (!mounted) return;
    final byId = {for (final p in loaded) p.id: p};
    setState(() {
      _participants
        ..clear()
        ..addAll(ids.map((id) => byId[id]).whereType<PersonCollection>());
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    final files = await _picker.pickMultiImage(imageQuality: 72);
    if (files.isEmpty || !mounted) return;
    final n = files.length;
    if (n == 1) {
      setState(() {
        _newMedia.add(
          MilestoneMediaDraft(file: File(files.first.path), type: MediaType.image),
        );
      });
      return;
    }
    setState(() {
      _importingImagesTotal = n;
      _importingImagesDone = 0;
    });
    try {
      for (var i = 0; i < n; i++) {
        if (!mounted) return;
        setState(() {
          _newMedia.add(
            MilestoneMediaDraft(file: File(files[i].path), type: MediaType.image),
          );
          _importingImagesDone = i + 1;
        });
        if (i < n - 1) await Future<void>.delayed(Duration.zero);
      }
    } finally {
      if (mounted) {
        setState(() {
          _importingImagesTotal = null;
          _importingImagesDone = 0;
        });
      }
    }
  }

  Future<void> _pickVideo() async {
    final xFile = await _picker.pickVideo(source: ImageSource.gallery);
    if (xFile == null || !mounted) return;
    setState(() {
      _newMedia.add(MilestoneMediaDraft(file: File(xFile.path), type: MediaType.video));
    });
  }

  int get _totalEditMediaCount => _existingMedia.length + _newMedia.length;

  void _removeExistingMediaAt(int index) {
    setState(() {
      final oldTotal = _totalEditMediaCount;
      _existingMedia.removeAt(index);
      _galleryCoverIndex = _adjustGalleryCoverAfterRemove(
        cover: _galleryCoverIndex,
        removedGlobalIndex: index,
        oldTotalCount: oldTotal,
      );
    });
  }

  void _removeNewMediaAt(int index) {
    setState(() {
      final globalIndex = _existingMedia.length + index;
      final oldTotal = _totalEditMediaCount;
      _newMedia.removeAt(index);
      _galleryCoverIndex = _adjustGalleryCoverAfterRemove(
        cover: _galleryCoverIndex,
        removedGlobalIndex: globalIndex,
        oldTotalCount: oldTotal,
      );
    });
  }

  Future<void> _pickDate(BuildContext context) async {
    final picked = await showMilestoneDateSheet(
      context: context,
      initialDate: _selectedDate,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = picked;
        _datePrecision = 'day';
      });
    }
  }

  Future<void> _editParticipants() async {
    if (!mounted) return;
    final picked = await showMilestoneParticipantPickerSheet(
      context: context,
      selected: List<PersonCollection>.from(_participants),
      personDs: _personDs,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _participants
        ..clear()
        ..addAll(picked);
      _protagonistIds.removeWhere(
        (id) => !_participants.any((p) => p.id == id),
      );
    });
  }

  Future<void> _openPlaceSheet() async {
    final initialQuery = (_pickedPlace?.name ?? '').trim();
    final result = await showPlacePickerSheet(
      context: context,
      initialQuery: initialQuery,
      service: _placeAutocomplete,
    );
    if (!mounted) return;
    if (result != null) {
      setState(() {
        _pickedPlace = result.place;
        _savedLocationId = result.savedLocationId;
      });
    }
  }

  String _categoryLabel() {
    final match = _categories.where((c) => c.id == _categoryId).firstOrNull;
    final name = (match?.name ?? _categoryId).trim();
    if (name.isEmpty) return '';
    return name[0].toUpperCase() + name.substring(1);
  }

  List<MediaItemEmbed> _milestoneImageEmbedsForFacePicker() {
    final existingEmbeds = _existingMedia
        .where((m) => m.mediaType == MediaType.image)
        .map((m) => MediaItemEmbed()
          ..localPath = m.localPath
          ..thumbnailPath = m.thumbnailPath
          ..mediaType = MediaType.image)
        .toList();
    final newEmbeds = _newMedia
        .where((m) => m.type == MediaType.image)
        .map((m) => MediaItemEmbed()
          ..localPath = m.file.path
          ..thumbnailPath = m.file.path
          ..mediaType = MediaType.image)
        .toList();
    return [...existingEmbeds, ...newEmbeds];
  }

  Future<void> _assignParticipantPhoto(PersonCollection p) async {
    final allEmbeds = _milestoneImageEmbedsForFacePicker();

    if (!mounted) return;
    final selection = await showFaceSourceBottomSheet(
      context: context,
      milestoneMediaItems: allEmbeds.isEmpty ? null : allEmbeds,
    );
    if (selection == null || !mounted) return;

    final cropResult = await _faceCropService.pickAndCrop(
      source: selection.source,
      milestoneImagePath: selection.milestoneImagePath,
    );

    if (!mounted) return;
    await cropResult.fold(
      (failure) async {
        if (failure is! FaceCropCancelledFailure) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(failure.message),
              backgroundColor: Colors.red.shade700,
            ),
          );
        }
      },
      (file) async {
        final saveResult = await _faceCropService.saveForPerson(
          personId: p.id,
          croppedFile: file,
        );
        if (!mounted) return;
        saveResult.fold(
          (failure) => ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(failure.message),
              backgroundColor: Colors.red.shade700,
            ),
          ),
          (updatedPerson) {
            setState(() {
              final idx = _participants.indexWhere((x) => x.id == p.id);
              if (idx != -1) {
                _participants[idx] = p.copyScalars()
                  ..faceImagePath = updatedPerson.faceImagePath
                  ..driveFaceFileId = updatedPerson.driveFaceFileId;
              }
            });
          },
        );
      },
    );
  }

  bool _canSave() => milestoneFormHasContent(
        title: _titleController.text,
        note: _descController.text,
        hasMedia: _existingMedia.isNotEmpty || _newMedia.isNotEmpty,
        hasLocation: _pickedPlace != null,
        hasPeople: _participants.isNotEmpty,
        hasVoice: !_voiceCleared && (_voicePath ?? '').trim().isNotEmpty,
      );

  void _submit(BuildContext context) {
    if (!_canSave()) return;
    final desc = _descController.text.trim();
    final picked = _pickedPlace;
    final usePicked = picked != null;
    final coordsLat = usePicked ? picked.latitude : null;
    final coordsLon = usePicked ? picked.longitude : null;
    final titleInput = _titleController.text.trim();
    final title = titleInput.isEmpty
        ? milestoneTitleFromDescription(desc)
        : titleInput;
    final totalMedia = _totalEditMediaCount;
    final cover = _clampGalleryCoverIndexForCount(
      _galleryCoverIndex,
      totalMedia,
    );
    context.read<EditMilestoneCubit>().submit(
          id: widget.milestone.id,
          title: title,
          description: desc,
          categoryId: _categoryId,
          eventDate: _selectedDate,
          datePrecision: _datePrecision,
          savedLocationId: _savedLocationId,
          locationName: usePicked ? picked.name.trim() : null,
          locationCity: usePicked ? picked.city : null,
          locationCountry: usePicked ? picked.country : null,
          latitude: coordsLat,
          longitude: coordsLon,
          participantIds: _participants.map((p) => p.id).toList(),
          protagonistIds: _protagonistIds
              .where((id) => _participants.any((p) => p.id == id))
              .toList(),
          mediaToKeep: List.from(_existingMedia),
          newMediaFiles: _newMedia.map((m) => m.file).toList(),
          newMediaTypes: _newMedia.map((m) => m.type).toList(),
          galleryCoverIndex: cover,
          voiceNotePath: _voiceCleared ? null : _voicePath,
          voiceNoteDurationMs: _voiceCleared ? null : _voiceDurationMs,
          clearVoiceNote: _voiceCleared,
        );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<EditMilestoneCubit, EditMilestoneState>(
      listener: (context, state) {
        if (state is EditMilestoneSuccess) {
          _maybeSavePickedPlace();
          Navigator.pop(context, true);
        }
        if (state is EditMilestoneError) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.message),
              backgroundColor: Colors.red.shade700,
            ),
          );
        }
      },
      builder: (context, state) {
        final isSubmitting = state is EditMilestoneSubmitting;

        return Scaffold(
          resizeToAvoidBottomInset: true,
          appBar: AppBar(
            automaticallyImplyLeading: false,
            titleSpacing: AppTheme.spaceSm,
            title: TextButton(
              onPressed: isSubmitting ? null : () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
          ),
          body: Builder(
            builder: (context) {
              final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  AppTheme.spaceMd,
                  AppTheme.spaceSm,
                  AppTheme.spaceMd,
                  AppTheme.spaceMd + keyboardInset,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _titleController,
                      enabled: !isSubmitting,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      style: AppTheme.milestoneTitle,
                      decoration: _plainFieldDecoration('Título (opcional)'),
                    ),
                    const SizedBox(height: AppTheme.spaceMd),
                    TextField(
                      controller: _descController,
                      minLines: 4,
                      maxLines: null,
                      enabled: !isSubmitting,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      textAlignVertical: TextAlignVertical.top,
                      style: AppTheme.story,
                      decoration: _plainFieldDecoration('Relato (opcional)'),
                    ),
                    const SizedBox(height: AppTheme.spaceLg),
                    MilestoneMediaSection(
                      drafts: _newMedia,
                      existing: _existingMedia,
                      galleryCoverIndex: _galleryCoverIndex,
                      onSetGalleryCover: (i) {
                        if (isSubmitting) return;
                        setState(() {
                          _galleryCoverIndex = _clampGalleryCoverIndexForCount(
                            i,
                            _totalEditMediaCount,
                          );
                        });
                      },
                      isSubmitting: isSubmitting,
                      importImagesTotal: _importingImagesTotal,
                      importImagesDone: _importingImagesDone,
                      onPickImages: _pickImages,
                      onPickVideo: _pickVideo,
                      onRemoveExisting: _removeExistingMediaAt,
                      onRemoveDraft: _removeNewMediaAt,
                    ),
                    const SizedBox(height: AppTheme.spaceLg),
                    MilestoneVoiceSection(
                      enabled: !isSubmitting,
                      path: _voiceCleared ? null : _voicePath,
                      durationMs: _voiceCleared ? null : _voiceDurationMs,
                      onChanged: (path, duration) => setState(() {
                        _voicePath = path;
                        _voiceDurationMs = duration;
                        _voiceCleared = path == null;
                      }),
                    ),
                    const SizedBox(height: AppTheme.spaceLg),
                    MilestoneFormRow(
                      label: 'Cuándo',
                      value: formatMilestoneFormDate(
                        _selectedDate,
                        precision: _datePrecision,
                      ),
                      enabled: !isSubmitting,
                      onTap: () => _pickDate(context),
                    ),
                    MilestoneFormRow(
                      label: 'Dónde',
                      value: _pickedPlace?.name,
                      enabled: !isSubmitting,
                      onTap: _openPlaceSheet,
                      onClear: () => setState(() {
                        _pickedPlace = null;
                        _savedLocationId = null;
                      }),
                    ),
                    MilestoneFormRow(
                      label: 'Con quién',
                      enabled: !isSubmitting,
                      onTap: _editParticipants,
                      valueWidget: _participants.isEmpty
                          ? null
                          : _PeopleRowCircles(people: _participants),
                    ),
                    if (_participants.isNotEmpty) ...[
                      const SizedBox(height: AppTheme.spaceSm),
                      MilestoneParticipantsSection(
                        participants: _participants,
                        protagonistIds: _protagonistIds,
                        enabled: !isSubmitting,
                        showAddButton: false,
                        onAdd: _editParticipants,
                        onAssignPhoto: _assignParticipantPhoto,
                        onToggleProtagonist: (p) => setState(() {
                          if (_protagonistIds.contains(p.id)) {
                            _protagonistIds.remove(p.id);
                          } else {
                            _protagonistIds.add(p.id);
                          }
                        }),
                        onRemove: (p) => setState(() {
                          _participants.removeWhere((x) => x.id == p.id);
                          _protagonistIds.remove(p.id);
                        }),
                      ),
                    ],
                    MilestoneFormRow(
                      label: 'Tipo',
                      value: _categoryLabel(),
                      enabled: !isSubmitting && !_loadingCategories,
                      onTap: () async {
                        final picked = await _CategorySelector.openPicker(
                          context,
                          categories: _categories,
                          selectedId: _categoryId,
                        );
                        if (picked != null && mounted) {
                          setState(() => _categoryId = picked);
                        }
                      },
                    ),
                    const Divider(height: 1, color: AppTheme.divider),
                    const SizedBox(height: AppTheme.spaceLg),
                    ListenableBuilder(
                      listenable: Listenable.merge([
                        _titleController,
                        _descController,
                      ]),
                      builder: (context, _) {
                        return _SubmitButton(
                          label: 'Actualizar',
                          isSubmitting: isSubmitting,
                          enabled: _canSave(),
                          onPressed: () => _submit(context),
                        );
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

// ── Shared helpers ────────────────────────────────────────────────────────────

InputDecoration _plainFieldDecoration(String hint) {
  return InputDecoration(
    hintText: hint,
    hintStyle: AppTheme.ui.copyWith(color: AppTheme.secondary),
    filled: false,
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: InputBorder.none,
    disabledBorder: InputBorder.none,
    contentPadding: EdgeInsets.zero,
  );
}

class PlacePickerResult {
  final MilestoneLocationData place;
  final int? savedLocationId;
  const PlacePickerResult({required this.place, this.savedLocationId});
}

Future<PlacePickerResult?> showPlacePickerSheet({
  required BuildContext context,
  required String initialQuery,
  required PlaceAutocompleteService service,
}) {
  return showModalBottomSheet<PlacePickerResult>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: AppTheme.cream,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppTheme.radiusSheet),
      ),
    ),
    builder: (_) => _PlacePickerSheet(
      initialQuery: initialQuery,
      service: service,
    ),
  );
}

class _PlacePickerSheet extends StatefulWidget {
  final String initialQuery;
  final PlaceAutocompleteService service;
  const _PlacePickerSheet({
    required this.initialQuery,
    required this.service,
  });

  @override
  State<_PlacePickerSheet> createState() => _PlacePickerSheetState();
}

class _PlacePickerSheetState extends State<_PlacePickerSheet> {
  late final TextEditingController _ctrl;
  List<MilestoneLocationData> _items = const [];
  List<SavedLocationCollection> _saved = const [];
  List<MilestoneLocationData> _recents = const [];
  bool _loading = false;
  String? _error;
  int _reqId = 0;
  String _lastQuery = '';
  bool _saveToMyPlaces = false;
  MilestoneLocationData? _selected;
  int? _selectedSavedLocationId;
  bool _savedExpanded = false;
  String? _geocodeAddressForSave;

  Future<int?> _maybePersistToMyPlaces(
    MilestoneLocationData picked, {
    int? existingIsarId,
    String? geocodeAddress,
  }) async {
    if (!_saveToMyPlaces) return null;
    final name = picked.name.trim();
    if (name.isEmpty) return null;
    try {
      final ds = sl<IsarSavedLocationDataSource>();
      SavedLocationCollection? existing;
      if (existingIsarId != null) {
        existing = await ds.fetchById(existingIsarId);
      }
      final c = SavedLocationCollection()
        ..name = name
        ..address = (geocodeAddress ?? '').trim().isEmpty
            ? null
            : geocodeAddress!.trim()
        ..city = (picked.city ?? '').trim().isEmpty ? null : picked.city!.trim()
        ..country = (picked.country ?? '').trim().isEmpty
            ? null
            : picked.country!.trim()
        ..latitude = picked.latitude
        ..longitude = picked.longitude;
      if (existing != null) {
        c
          ..isarId = existing.isarId
          ..clientId = existing.clientId;
      }
      final saved = await ds.upsert(c);
      scheduleCloudDataSync();
      await _loadSaved();
      return saved.isarId;
    } on DuplicateSavedLocationNameException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No se pudo guardar el lugar: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
    return null;
  }

  Future<MilestoneLocationData?> _promptFriendlyPlaceName(
    MilestoneLocationData picked,
  ) async {
    if (!_saveToMyPlaces) return picked;
    _geocodeAddressForSave = picked.name.trim();
    final friendly = await showPersonNameAlertDialog(
      context: context,
      title: 'Nombre del lugar',
      initialValue: picked.name,
      hintText: 'Nombre amigable',
      submitLabel: 'Guardar',
      textCapitalization: TextCapitalization.sentences,
      useRootNavigator: true,
    );
    final name = (friendly ?? '').trim();
    if (name.isEmpty) return picked;
    return MilestoneLocationData(
      name: name,
      city: picked.city,
      country: picked.country,
      latitude: picked.latitude,
      longitude: picked.longitude,
    );
  }

  /// Guarda en «Mis lugares» si la estrella está activa y hay selección.
  Future<void> _persistSelectionIfSaving() async {
    if (!_saveToMyPlaces) return;
    final base = _selected;
    if (base == null) return;

    final named = await _promptFriendlyPlaceName(base);
    if (!mounted || named == null) return;

    final savedId = await _maybePersistToMyPlaces(
      named,
      existingIsarId: _selectedSavedLocationId,
      geocodeAddress: _geocodeAddressForSave,
    );
    if (!mounted) return;

    setState(() {
      _selected = named;
      if (savedId != null) _selectedSavedLocationId = savedId;
      _savedExpanded = true;
      _ctrl.text = named.name;
      _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
    });
    if (savedId != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('«${named.name}» guardado en Mis lugares'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialQuery);
    _loadSaved();
    _loadRecents();
    _search(widget.initialQuery);
    _ctrl.addListener(() => _search(_ctrl.text));
  }

  Future<void> _loadSaved() async {
    try {
      final ds = sl<IsarSavedLocationDataSource>();
      final items = await ds.fetchAll();
      if (!mounted) return;
      setState(() {
        _saved = items.where((e) => e.name.trim().isNotEmpty).toList();
        if (_saved.isNotEmpty) _savedExpanded = true;
      });
    } catch (_) {
      // Ignore: saved places are best-effort.
    }
  }

  Future<void> _loadRecents() async {
    try {
      final ds = sl<IsarMilestoneDataSource>();
      final recents = await ds.fetchRecentLocations(limit: 8);
      if (!mounted) return;
      setState(() {
        _recents = recents
            .map(
              (e) => MilestoneLocationData(
                name: (e.name ?? '').trim(),
                city: e.city,
                country: e.country,
                latitude: e.latitude,
                longitude: e.longitude,
              ),
            )
            .where((e) => e.name.trim().isNotEmpty)
            .toList();
      });
    } catch (_) {
      // Ignore: recents are best-effort.
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  /// Conserva coordenadas de [_selected] aunque el usuario edite el nombre en el campo.
  MilestoneLocationData _resolvePickedForAccept(String q) {
    final query = q.trim();
    final base = _selected;
    if (base != null) {
      if (query.isEmpty) return base;
      return MilestoneLocationData(
        name: query,
        city: base.city,
        country: base.country,
        latitude: base.latitude,
        longitude: base.longitude,
      );
    }
    if (query.isEmpty) {
      return const MilestoneLocationData(name: '');
    }
    final match = _findLocationMatchForQuery(query);
    return match ?? MilestoneLocationData(name: query);
  }

  Future<void> _acceptPlace(
    MilestoneLocationData picked, {
    int? savedLocationId,
  }) async {
    var place = picked;
    if (place.name.trim().isEmpty) return;
    if (_saveToMyPlaces) {
      final named = await _promptFriendlyPlaceName(place);
      if (!mounted) return;
      place = named ?? place;
    }

    final savedId = await _maybePersistToMyPlaces(
      place,
      existingIsarId: savedLocationId,
      geocodeAddress: _geocodeAddressForSave,
    );
    if (!mounted) return;
    Navigator.pop(
      context,
      PlacePickerResult(
        place: place,
        savedLocationId: savedLocationId ?? savedId,
      ),
    );
  }

  Future<void> _confirmSelection() async {
    final q = _ctrl.text.trim();
    if (_selected == null && q.isEmpty) return;
    await _acceptPlace(
      _resolvePickedForAccept(q),
      savedLocationId: _selectedSavedLocationId,
    );
  }

  Future<void> _useCurrentLocation() async {
    try {
      final data = await sl<LocationService>().fetchLocation();
      if (!mounted) return;
      if (data == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo obtener la ubicación actual.'),
          ),
        );
        return;
      }
      final name = (data.placeName ?? '').trim();
      await _acceptPlace(
        MilestoneLocationData(
          name: name.isEmpty
              ? '${data.latitude.toStringAsFixed(5)}, ${data.longitude.toStringAsFixed(5)}'
              : name,
          latitude: data.latitude,
          longitude: data.longitude,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo obtener la ubicación actual.'),
        ),
      );
    }
  }

  MilestoneLocationData? _findLocationMatchForQuery(String query) {
    final qLower = query.toLowerCase();
    bool nameMatches(MilestoneLocationData l) =>
        l.name.trim().toLowerCase() == qLower;

    for (final s in _saved) {
      if (nameMatches(
        MilestoneLocationData(
          name: s.name,
          city: s.city,
          country: s.country,
          latitude: s.latitude,
          longitude: s.longitude,
        ),
      )) {
        return MilestoneLocationData(
          name: query,
          city: s.city,
          country: s.country,
          latitude: s.latitude,
          longitude: s.longitude,
        );
      }
    }
    for (final r in _recents) {
      if (nameMatches(r)) {
        return MilestoneLocationData(
          name: query,
          city: r.city,
          country: r.country,
          latitude: r.latitude,
          longitude: r.longitude,
        );
      }
    }
    for (final i in _items) {
      if (nameMatches(i)) {
        return MilestoneLocationData(
          name: query,
          city: i.city,
          country: i.country,
          latitude: i.latitude,
          longitude: i.longitude,
        );
      }
    }
    return null;
  }

  void _search(String q) {
    final query = q.trim();
    _lastQuery = query;
    if (query.isEmpty) {
      _reqId++;
      setState(() {
        _items = const [];
        _loading = false;
        _error = null;
      });
      return;
    }

    // Debounce simple.
    final myId = ++_reqId;
    setState(() {
      _loading = true;
      _error = null;
    });
    Future<void>.delayed(const Duration(milliseconds: 280), () async {
      if (!mounted) return;
      if (myId != _reqId) return; // stale
      if (query != _lastQuery) return;
      try {
        final res = await widget.service.search(query);
        if (!mounted) return;
        if (myId != _reqId) return; // stale
        setState(() {
          _items = res;
          _loading = false;
          _error = null;
        });
      } catch (_) {
        if (!mounted) return;
        if (myId != _reqId) return; // stale
        setState(() {
          _items = const [];
          _loading = false;
          _error =
              'No se pudo buscar lugares ahora mismo. Revisa tu conexión e inténtalo de nuevo.';
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final q = _ctrl.text.trim();
    final qLower = q.toLowerCase();

    bool matchesQuerySaved(SavedLocationCollection l) {
      if (qLower.isEmpty) return true;
      final hay = <String>[
        l.name,
        l.city ?? '',
        l.country ?? '',
      ].join(' ').toLowerCase();
      return hay.contains(qLower);
    }

    bool matchesQuery(MilestoneLocationData l) {
      if (qLower.isEmpty) return true;
      final hay = <String>[
        l.name,
        l.city ?? '',
        l.country ?? '',
      ].join(' ').toLowerCase();
      return hay.contains(qLower);
    }

    final savedFiltered = _saved.where(matchesQuerySaved).toList();
    final recentsFiltered = _recents.where(matchesQuery).toList();
    final showSaved = savedFiltered.isNotEmpty;
    final savedExpandedEffective = qLower.isNotEmpty || _savedExpanded;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '¿Dónde fue?',
              style: AppTheme.milestoneTitle,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _ctrl,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _confirmSelection(),
            decoration: const InputDecoration(
              hintText: 'Escribe una ciudad, lugar o dirección…',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: () async {
                  final picked = await Navigator.push<MilestoneLocationData>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => LocationPickerPage(
                        placeService: widget.service,
                      ),
                    ),
                  );
                  if (!context.mounted) return;
                  if (picked != null) {
                    await _acceptPlace(picked);
                  }
                },
                icon: const Icon(Icons.map_outlined, size: 18),
                label: const Text('Seleccionar en el mapa'),
              ),
              TextButton.icon(
                onPressed: _useCurrentLocation,
                icon: const Icon(Icons.my_location, size: 18),
                label: const Text('Usar ubicación actual'),
              ),
              TextButton.icon(
                onPressed: () async {
                  final enabling = !_saveToMyPlaces;
                  setState(() => _saveToMyPlaces = enabling);
                  if (enabling) await _persistSelectionIfSaving();
                },
                icon: Icon(_saveToMyPlaces ? Icons.star : Icons.star_border),
                label: const Text('Guardar en Mis lugares'),
              ),
            ],
          ),
          if (q.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _acceptPlace(MilestoneLocationData(name: q)),
                child: Text(placeUseAsIsLabel(q)),
              ),
            ),
          const SizedBox(height: 10),
          Flexible(
            child: ListView.builder(
              padding: const EdgeInsets.only(top: 2),
              itemCount: (showSaved
                      ? (1 + (savedExpandedEffective ? savedFiltered.length : 0))
                      : 0) +
                  (recentsFiltered.isEmpty ? 0 : (1 + recentsFiltered.length)) +
                  (_items.isEmpty ? 1 : _items.length),
              itemBuilder: (context, index) {
                var cursor = 0;
                if (showSaved) {
                  if (index == cursor) {
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: qLower.isNotEmpty
                          ? null
                          : () => setState(
                                () => _savedExpanded = !_savedExpanded,
                              ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'MIS LUGARES GUARDADOS',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppTheme.navy.withValues(alpha: 0.45),
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                            Icon(
                              savedExpandedEffective
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                              size: 18,
                              color: AppTheme.navy.withValues(alpha: 0.45),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  cursor += 1;
                  if (savedExpandedEffective) {
                    final endSaved = cursor + savedFiltered.length;
                    if (index >= cursor && index < endSaved) {
                      final s = savedFiltered[index - cursor];
                      final subtitle = (s.city ?? '').trim();
                      final loc = MilestoneLocationData(
                        name: s.name.trim(),
                        city: s.city,
                        country: s.country,
                        latitude: s.latitude,
                        longitude: s.longitude,
                      );
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _acceptPlace(
                            loc,
                            savedLocationId: s.isarId,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Icon(
                                    Icons.star,
                                    size: 18,
                                    color:
                                        AppTheme.navy.withValues(alpha: 0.75),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        s.name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          height: 1.15,
                                        ),
                                      ),
                                      if (subtitle.isNotEmpty) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          subtitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: AppTheme.navy.withValues(
                                                alpha: 0.55),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }
                    cursor = endSaved;
                  }
                }
                if (recentsFiltered.isNotEmpty) {
                  if (index == cursor) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
                      child: Text(
                        'Sitios recientes',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: AppTheme.navy.withValues(alpha: 0.8),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    );
                  }
                  cursor += 1;
                  final endRecents = cursor + recentsFiltered.length;
                  if (index >= cursor && index < endRecents) {
                    final s = recentsFiltered[index - cursor];
                    final subtitleParts = <String>[
                      if (s.city != null && s.city!.trim().isNotEmpty) s.city!.trim(),
                      if (s.country != null && s.country!.trim().isNotEmpty)
                        s.country!.trim(),
                    ];
                    final subtitle = subtitleParts.join(', ');
                    return InkWell(
                      onTap: () => _acceptPlace(s),
                      child: Padding(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Icon(
                                Icons.history,
                                size: 18,
                                color: AppTheme.navy.withValues(alpha: 0.7),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      height: 1.15,
                                    ),
                                  ),
                                  if (subtitle.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: AppTheme.navy.withValues(alpha: 0.7),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  cursor = endRecents;
                }

                if (_items.isEmpty) {
                  if (_loading) {
                    return const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (_error != null) {
                    return Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _error!,
                            style: theme.textTheme.bodySmall,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () => _search(_ctrl.text),
                            icon: const Icon(Icons.refresh),
                            label: const Text('Reintentar'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.navy,
                              side: const BorderSide(color: AppTheme.navy),
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                    child: Text(
                      _lastQuery.isEmpty ? 'Escribe para ver sugerencias.' : 'Sin resultados.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.navy.withValues(alpha: 0.65),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  );
                }

                final s = _items[index - cursor];
                final subtitleParts = <String>[
                  if (s.city != null) s.city!,
                  if (s.country != null) s.country!,
                ];
                final subtitle = subtitleParts.join(' · ');
                return InkWell(
                  onTap: () => _acceptPlace(s),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(
                            Icons.place_outlined,
                            size: 18,
                            color: AppTheme.navy.withValues(alpha: 0.7),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  height: 1.15,
                                ),
                              ),
                              if (subtitle.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppTheme.navy.withValues(alpha: 0.7),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CategorySelector {
  static Future<String?> openPicker(
    BuildContext context, {
    required List<CategoryCollection> categories,
    required String selectedId,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: AppTheme.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTheme.radiusSheet),
        ),
      ),
      builder: (_) => _CategoryPickerSheet(
        categories: categories,
        selectedId: selectedId.trim().toLowerCase(),
      ),
    );
  }
}

class _CategoryPickerSheet extends StatelessWidget {
  final List<CategoryCollection> categories;
  final String selectedId;
  const _CategoryPickerSheet({
    required this.categories,
    required this.selectedId,
  });

  String _label(String raw) {
    final v = raw.trim();
    if (v.isEmpty) return raw;
    return v[0].toUpperCase() + v.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tipo',
            style: AppTheme.milestoneTitle,
          ),
          const SizedBox(height: 10),
          Flexible(
            child: GridView.builder(
              shrinkWrap: true,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 3.6,
              ),
              itemCount: categories.length,
              itemBuilder: (context, index) {
                final c = categories[index];
                final selected = c.id == selectedId;
                final color = Color(c.colorValue);
                final icon =
                    kCategoryIconPalette[c.iconName] ?? Icons.category_outlined;
                return InkWell(
                  onTap: () => Navigator.pop(context, c.id),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: selected
                          ? color.withValues(alpha: 0.18)
                          : const Color(0xFFFAFAE8),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected
                            ? color.withValues(alpha: 0.85)
                            : theme.colorScheme.outline,
                        width: selected ? 1.4 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(icon, size: 18, color: color),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _label(c.name),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: AppTheme.navy,
                              fontWeight:
                                  selected ? FontWeight.w800 : FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _SubmitButton extends StatelessWidget {
  final String label;
  final bool isSubmitting;
  final bool enabled;
  final VoidCallback onPressed;

  const _SubmitButton({
    required this.label,
    required this.isSubmitting,
    required this.enabled,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.navy,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppTheme.navy.withValues(alpha: 0.4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        onPressed: isSubmitting || !enabled ? null : onPressed,
        child: isSubmitting
            ? const SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              )
            : Text(label,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

Future<DateTime?> showMilestoneDateSheet({
  required BuildContext context,
  required DateTime initialDate,
}) {
  final now = DateTime.now();
  final last = DateTime(now.year, now.month, now.day);
  var initial = DateTime(initialDate.year, initialDate.month, initialDate.day);
  if (initial.isAfter(last)) initial = last;
  if (initial.isBefore(DateTime(1900))) initial = DateTime(1900);

  return showModalBottomSheet<DateTime>(
    context: context,
    backgroundColor: AppTheme.paper,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppTheme.radiusSheet),
      ),
    ),
    builder: (sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Cuándo', style: AppTheme.milestoneTitle),
              CalendarDatePicker(
                initialDate: initial,
                firstDate: DateTime(1900),
                lastDate: last,
                onDateChanged: (picked) => Navigator.pop(sheetContext, picked),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _PeopleRowCircles extends StatelessWidget {
  const _PeopleRowCircles({required this.people});

  final List<PersonCollection> people;

  @override
  Widget build(BuildContext context) {
    final shown = people.take(3).toList();
    final extra = people.length - shown.length;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < shown.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          PersonCircleAvatar(
            faceImagePath: shown[i].faceImagePath,
            diameter: 32,
            fallbackInitial: personDisplayName(shown[i]),
            semanticLabel: personDisplayName(shown[i]),
          ),
        ],
        if (extra > 0) ...[
          const SizedBox(width: 4),
          Text('+$extra', style: AppTheme.uiSecondary),
        ],
      ],
    );
  }
}

