import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'friendly_app_error.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'document_review_service.dart';
import 'driver_document_preview.dart';
import 'driver_guided_capture.dart';
import 'driver_manual_identity_capture.dart';
import 'driver_document_cards.dart';
import 'driver_photo_upload.dart';
import 'driver_registration_status_watcher.dart';
import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'express_motion.dart';
import 'location_service.dart';
import 'services/express_service.dart';

class DriverSetupPage extends StatefulWidget {
  final ExpressService service;
  final bool editExisting;
  final bool webRegistrationMode;
  final int initialStep;
  final String? focusSection;
  /// Con focusSection 'documents': el documento de la zona que se abre.
  final String? focusRequirementId;

  const DriverSetupPage({
    super.key,
    required this.service,
    this.editExisting = false,
    this.webRegistrationMode = false,
    this.initialStep = 0,
    this.focusSection,
    this.focusRequirementId,
  });

  @override
  State<DriverSetupPage> createState() => _DriverSetupPageState();
}

class _DriverSetupPageState extends State<DriverSetupPage> with WidgetsBindingObserver {
  late final DriverRegistrationStatusWatcher _approvalWatcher;
  final brand = TextEditingController();
  final model = TextEditingController();
  final color = TextEditingController();
  final plate = TextEditingController();
  final year = TextEditingController();

  final ImagePicker _picker = ImagePicker();
  // Las fotos se suben una a la vez, nunca en paralelo.
  final DriverUploadQueue _uploads = DriverUploadQueue();
  Timer? _draftTimer;
  bool _draftCleared = false;
  final Map<String, _DocumentDraft> _documents = <String, _DocumentDraft>{};

  int step = 0;
  bool loading = true;
  bool saving = false;
  bool detecting = false;
  String approval = 'pending';
  bool registrationAllowed = false;
  String? availabilityMessage;
  double? detectedLatitude;
  double? detectedLongitude;
  bool manualLocationSelected = false;

  bool get _manualIdentity => true;

  bool get _vehicleStepEnabled => services.any((service) {
        final type = _text(service['vehicle_type']).toLowerCase();
        return type.isNotEmpty && type != 'none';
      });

  bool get _documentsStepEnabled => requirements.isNotEmpty;

  bool get _licenseRequirementEnabled => requirements.any(
        (requirement) =>
            _text(requirement['code']).toLowerCase() == 'driver_license',
      );

  List<String> get _flowSteps => <String>[
        'location',
        'profile',
        if (_vehicleStepEnabled) 'vehicle',
        if (_documentsStepEnabled) 'documents',
        'review',
      ];

  String? countryCode;
  String? zoneId;
  String? profilePhotoPath;
  final List<String> vehiclePhotoPaths = <String>[];
  final Set<String> selectedServices = <String>{};
  String vehicleType = '';

  List<Map<String, dynamic>> countries = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> zones = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> services = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> requirements = <Map<String, dynamic>>[];
  // Revisión de documentos encendida para esta cuenta (solo Prueba): muestra el aviso de lectura.
  bool documentReviewEnabled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    loadDocumentReviewStatus().then((status) {
      if (mounted) setState(() => documentReviewEnabled = status.enabled);
    });
    step = widget.initialStep.clamp(0, 4).toInt();
    _approvalWatcher = DriverRegistrationStatusWatcher(
      userId: widget.service.userId,
      onChanged: _checkApprovalWithoutOverwritingForm,
    )..start();
    _load();
  }

  /// Keep partially entered form fields intact when the administrator
  /// approves, rejects or reopens registration on another device.
  Future<void> _checkApprovalWithoutOverwritingForm() async {
    if (!mounted || saving) return;
    try {
      final row = await supabase
          .from('driver_profiles')
          .select('approval_status')
          .eq('id', widget.service.userId)
          .maybeSingle();
      if (!mounted || row == null) return;
      final next = _text(row['approval_status'], 'pending');
      if (next == approval) return;
      setState(() => approval = next);
      if (next == 'approved' && !widget.editExisting) {
        Navigator.of(context).pop(<String, dynamic>{
          'approval_status': 'approved',
        });
      }
    } catch (_) {
      // A transient network failure must not remove the user's form edits.
    }
  }

  Map<String, dynamic> _map(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  List<Map<String, dynamic>> _list(dynamic value) => value is List
      ? value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : <Map<String, dynamic>>[];

  String _text(dynamic value, [String fallback = '']) {
    final s = value?.toString().trim() ?? '';
    return s.isEmpty ? fallback : s;
  }

  bool get _focusedEdit =>
      widget.editExisting && (widget.focusSection?.trim().isNotEmpty ?? false);

  bool _identityRequirement(Map<String, dynamic> requirement) {
    final code = _text(requirement['code']).toLowerCase();
    final label = _text(requirement['label']).toLowerCase();
    const tokens = <String>[
      'identity',
      'national_id',
      'id_card',
      'carnet',
      'cedula',
      'cédula',
      'documento de identidad',
    ];
    return tokens.any(
      (token) => code.contains(token) || label.contains(token),
    );
  }

  Future<Map<String, dynamic>> _catalog({
    String? country,
    String? zone,
    double? lat,
    double? lng,
  }) async {
    final raw = await supabase.rpc(
      'driver_onboarding_catalog',
      params: {
        'p_country_code': country,
        'p_zone_id': zone,
        'p_lat': lat,
        'p_lng': lng,
      },
    );
    return _map(raw);
  }

  Future<void> _load() async {
    try {
      final stateValue = await supabase.rpc('my_driver_onboarding_state');
      final catalogValue = await _catalog();
      final state = _map(stateValue);
      final initialCatalog = _map(catalogValue);
      final profile = _map(state['profile']);
      final vehicle = _map(state['vehicle']);

      approval = _text(profile['approval_status'], 'pending');
      brand.text = _text(vehicle['brand']);
      model.text = _text(vehicle['model']);
      color.text = _text(vehicle['color']);
      plate.text = _text(vehicle['plate']);
      year.text = _text(vehicle['year']);
      profilePhotoPath = profile['profile_photo_path']?.toString();
      vehicleType = _text(vehicle['vehicle_type']);
      vehiclePhotoPaths
        ..clear()
        ..addAll(
          vehicle['photo_paths'] is List
              ? (vehicle['photo_paths'] as List).map((e) => e.toString())
              : const <String>[],
        );

      countryCode = _text(profile['country_code']).isEmpty
          ? null
          : _text(profile['country_code']);
      zoneId = profile['zone_id']?.toString();

      selectedServices
        ..clear()
        ..addAll(
          _list(state['services'])
              .where((e) => e['enabled'] != false)
              .map((e) => e['service_key'].toString()),
        );

      countries = _list(initialCatalog['countries']);
      zones = _list(initialCatalog['zones']);

      if (widget.webRegistrationMode && !widget.editExisting) {
        // Resolve country/city once for a new web registration only. Existing
        // web corrections keep the saved zone and never request GPS again.
        await _detectLocation();
      } else if (!widget.editExisting) {
        await _detectLocation(silent: true);
      } else if (countryCode != null || zoneId != null) {
        await _refreshCatalog(country: countryCode, zone: zoneId);
      } else {
        await _detectLocation(silent: true);
      }

      final existingDocs = _list(state['documents']);
      for (final row in existingDocs) {
        final requirementId = row['requirement_id']?.toString();
        if (requirementId == null || requirementId.isEmpty) continue;
        final draft = _documents.putIfAbsent(
          requirementId,
          () => _DocumentDraft(requirementId),
        );
        draft.number.text = _text(row['document_number']);
        draft.frontPath = row['front_object_path']?.toString();
        draft.backPath = row['back_object_path']?.toString();
        draft.selfiePath = row['selfie_object_path']?.toString();
        draft.originalFrontPath = draft.frontPath;
        draft.originalBackPath = draft.backPath;
        draft.originalSelfiePath = draft.selfiePath;
        draft.status = _text(row['status'], 'not_started').toLowerCase();
        draft.reviewParts = _map(row['review_parts']);
        final expiration = DateTime.tryParse(_text(row['expires_at']));
        // Fecha final exclusiva almacenada en la zona horaria del documento.
        draft.expiryDate = expiration?.toLocal().subtract(
          const Duration(seconds: 1),
        );
        draft.rejectionReason = _text(
          row['rejection_reason'] ?? row['notes'],
        );
        draft.dirty = false;
      }

      await _recoverLostPick();
      await _restoreDraft();

      // Cuando el flujo de cambio de modo abre esta pantalla y el backend ya
      // reconoce al conductor como aprobado, no debemos volver a mostrarle el
      // onboarding. La edición manual sigue disponible desde Perfil usando
      // editExisting=true.
      if (approval.trim().toLowerCase() == 'approved' &&
          !widget.editExisting &&
          mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          Navigator.of(context).pop(<String, dynamic>{
            'approval_status': 'approved',
          });
        });
      }
    } catch (e) {
      if (mounted) {
        _snack(
          ExpressRuntimeChannel.userSafeError(
            e,
            fallback: 'No se pudo cargar el registro de conductor. Intenta nuevamente.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _refreshCatalog({
    String? country,
    String? zone,
    double? lat,
    double? lng,
  }) async {
    final data = await _catalog(
      country: country,
      zone: zone,
      lat: lat,
      lng: lng,
    );
    if (!mounted) return;

    final nextCountries = _list(data['countries']);
    final nextZones = _list(data['zones']);
    final selectedZone = _map(data['selected_zone']);
    final suggested = data['suggested_zone_id']?.toString();
    var nextRequirements = _list(data['document_requirements']);
    final selectedCountry = _text(
      selectedZone['country_code'] ?? country ?? countryCode,
    ).toUpperCase();
    if (selectedCountry.isNotEmpty) {
      // The legacy provider-specific catalog hides identity requirements.
      final raw=await supabase.from('driver_document_requirements')
          .select().eq('active',true);
      final all=_list(raw);
      final ids=nextRequirements.map((r)=>r['id']?.toString()).toSet();
      nextRequirements=[
        ...nextRequirements,
        ...all.where((row) {
          final code=_text(row['code']).toLowerCase();
          final region=_text(row['country_code']).toUpperCase();
          final rowZone=_text(row['zone_id']);
          return <String>{'identity_card','national_id','id_card',
              'identity','carnet','cedula','cédula'}.contains(code) &&
            (region.isEmpty || region==selectedCountry) &&
            (rowZone.isEmpty ||
              rowZone==(zone ?? selectedZone['id']?.toString())) &&
            !ids.contains(row['id']?.toString());
        }),
      ];
    }
    final nextRegistrationAllowed = data['registration_allowed'] == true;
    final nextAvailabilityMessage = data['availability_message']?.toString();

    if (!mounted) return;
    setState(() {
      if (nextCountries.isNotEmpty) countries = nextCountries;
      zones = nextZones;
      services = _list(data['services']);
      requirements = nextRequirements;
      registrationAllowed = nextRegistrationAllowed;
      availabilityMessage = nextAvailabilityMessage;

      final requestedCountry = country?.trim().toUpperCase();
      final countryExists = requestedCountry != null &&
          nextCountries.any(
            (row) => row['code']?.toString().toUpperCase() == requestedCountry,
          );
      if (countryExists) {
        countryCode = requestedCountry;
      } else if (!widget.editExisting && selectedZone.isEmpty) {
        countryCode = null;
      }

      if (selectedZone.isNotEmpty) {
        zoneId = selectedZone['id']?.toString();
        countryCode = selectedZone['country_code']?.toString();
      } else if (zone == null && suggested != null && suggested.isNotEmpty) {
        zoneId = suggested;
      } else if (!widget.editExisting) {
        zoneId = null;
      }

      _syncDocumentDrafts();
      _syncServiceSelection();
      final maxStep = _flowSteps.length - 1;
      if (step > maxStep) step = maxStep;
    });
  }

  void _syncDocumentDrafts() {
    for (final requirement in requirements) {
      final id = requirement['id']?.toString();
      if (id == null || id.isEmpty) continue;
      _documents.putIfAbsent(id, () => _DocumentDraft(id));
    }
  }

  void _syncServiceSelection() {
    final allowed = services.map((e) => e['service_key']?.toString()).whereType<String>().toSet();
    selectedServices.removeWhere((key) => !allowed.contains(key));
    if (selectedServices.isEmpty && services.length == 1) {
      selectedServices.add(services.first['service_key'].toString());
    }
  }

  Future<void> _detectLocation({bool silent = false}) async {
    if (detecting) return;
    setState(() => detecting = true);

    try {
      const locationService = ExpressLocationService();
      Position? position;

      if (silent) {
        // Onboarding can be opened repeatedly while the driver is completing
        // data. Reuse the device cache and never pop a permission dialog just
        // because this screen was rebuilt.
        position = await locationService.cachedPosition(
          maxAge: ExpressLocationService.persistentFallbackMaxAge,
        );

        if (position == null) {
          final permission = await Geolocator.checkPermission();
          final granted = permission == LocationPermission.always ||
              permission == LocationPermission.whileInUse;
          final enabled = await Geolocator.isLocationServiceEnabled();
          if (granted && enabled) {
            position = await locationService.passivePosition(
              cacheMaxAge: const Duration(minutes: 15),
            );
          }
        }

        if (position == null) {
          if (countryCode != null || zoneId != null) {
            await _refreshCatalog(country: countryCode, zone: zoneId);
          }
          return;
        }
      } else {
        // Explicit "detect my location" is the only onboarding action allowed
        // to request permission. It still uses the low-cost location tier.
        position = await locationService.passivePosition(
          cacheMaxAge: const Duration(minutes: 2),
        );
        if (position == null) {
          _snack(
            'Activa la ubicación para detectar tu ciudad o selecciónala manualmente.',
          );
          return;
        }
      }

      detectedLatitude = position.latitude;
      detectedLongitude = position.longitude;
      manualLocationSelected = false;

      // The backend already owns the coverage polygons and country/zone
      // mapping. Let it resolve the point directly instead of making a second
      // reverse-geocoding HTTP request from the phone.
      await _refreshCatalog(
        lat: position.latitude,
        lng: position.longitude,
      );

      if (!silent && !registrationAllowed) {
        _snack(
          availabilityMessage ??
              'Express todavía no está disponible para conductores en esta zona.',
        );
      }
    } catch (_) {
      if (!silent) {
        _snack(
          'No se pudo validar tu ubicación. Puedes seleccionar país y ciudad manualmente.',
        );
      }
    } finally {
      if (mounted) setState(() => detecting = false);
    }
  }

  Future<void> _selectCountry(String? value) async {
    if (value == null) return;
    setState(() {
      countryCode = value;
      zoneId = null;
      manualLocationSelected = true;
      detectedLatitude = null;
      detectedLongitude = null;
      services = <Map<String, dynamic>>[];
      requirements = <Map<String, dynamic>>[];
      selectedServices.clear();
    });
    await _refreshCatalog(country: value);
  }

  Future<void> _selectZone(String? value) async {
    if (value == null) return;
    setState(() {
      zoneId = value;
      manualLocationSelected = true;
      detectedLatitude = null;
      detectedLongitude = null;
      selectedServices.clear();
    });
    await _refreshCatalog(country: countryCode, zone: value);
  }

  void _toggleService(Map<String, dynamic> service, bool selected) {
    final key = service['service_key']?.toString();
    if (key == null) return;
    final type = _text(service['vehicle_type'], vehicleType);

    setState(() {
      if (selected) {
        final existingType = selectedServices.isEmpty
            ? null
            : _text(
                services.firstWhere(
                  (row) => selectedServices.contains(row['service_key']?.toString()),
                  orElse: () => <String, dynamic>{},
                )['vehicle_type'],
              );
        if (existingType != null && existingType.isNotEmpty && existingType != type) {
          selectedServices.clear();
        }
        selectedServices.add(key);
        // El servicio no elige automáticamente el vehículo. El conductor
        // debe confirmarlo explícitamente en su formulario.
        if (vehicleType.isNotEmpty && vehicleType != type) {
          vehicleType = '';
        }
      } else {
        selectedServices.remove(key);
      }
    });
  }

  Future<String?> _pickAndUpload({
    required String folder,
    required String slot,
    required ImageSource source,
    String? mirrorFolder,
    String? mirrorSlot,
    void Function(String path)? onMirror,
  }) async {
    final userId = widget.service.userId;
    XFile? image;
    // Mientras la cámara está abierta el sistema puede cerrar la app: se deja
    // anotado qué foto se estaba tomando para recuperarla al volver.
    await DriverFormDraftStore.markPendingPick(
      userId,
      folder: folder,
      slot: slot,
      mirrorFolder: mirrorFolder,
      mirrorSlot: mirrorSlot,
    );
    _flushDraft();
    try {
      // La selfie se toma con la cámara frontal; el documento, con la trasera.
      image = await pickDriverPhoto(
        _picker,
        source: source,
        frontCamera: slot == 'selfie',
      );
    } finally {
      await DriverFormDraftStore.clearPendingPick(userId);
    }
    if (image == null) return null;
    return _uploadPicked(
      image,
      folder: folder,
      slot: slot,
      mirrorFolder: mirrorFolder,
      mirrorSlot: mirrorSlot,
      onMirror: onMirror,
    );
  }

  /// Sube la foto ya reducida. Los bytes viven solo durante la subida, y la
  /// copia como foto de perfil se hace en el servidor (sin subirla otra vez).
  Future<String?> _uploadPicked(
    XFile image, {
    required String folder,
    required String slot,
    String? mirrorFolder,
    String? mirrorSlot,
    void Function(String path)? onMirror,
  }) {
    return _uploads.run<String?>(() async {
      final format = driverPhotoFormat(image.name);
      final stamp = DateTime.now().millisecondsSinceEpoch.toString();
      final path = '${widget.service.userId}/$folder/$slot-$stamp.${format.ext}';
      final storage = supabase.storage.from('driver-onboarding');
      final options = FileOptions(
        upsert: true,
        contentType: format.contentType,
        cacheControl: '3600',
      );

      // Los bytes (ya reducidos) viven solo dentro de este bloque.
      {
        final bytes = await image.readAsBytes();
        if (driverPhotoTooLarge(bytes.length)) {
          _snack('La imagen es demasiado grande.');
          return null;
        }
        await storage.uploadBinary(path, bytes, fileOptions: options);
      }

      if (mirrorFolder != null && mirrorSlot != null) {
        final mirrorPath =
            '${widget.service.userId}/$mirrorFolder/$mirrorSlot-$stamp.${format.ext}';
        try {
          await storage.copy(path, mirrorPath);
        } catch (_) {
          // Si el servidor no puede copiarla, se sube de nuevo una sola vez.
          final again = await image.readAsBytes();
          await storage.uploadBinary(mirrorPath, again, fileOptions: options);
        }
        onMirror?.call(mirrorPath);
      }
      return path;
    });
  }

  /// Datos de lo que el conductor ya escribió y subió (solo rutas y texto).
  Map<String, dynamic> _draftSnapshot() {
    final docs = <String, dynamic>{};
    _documents.forEach((id, draft) {
      if (draft.approved && !draft.renewalRequested) return;
      if (draft.pending && !draft.dirty) return;
      if (!draft.dirty) return;
      final d = draft.expiryDate;
      docs[id] = <String, dynamic>{
        'number': draft.number.text.trim(),
        'front': draft.frontPath,
        'back': draft.backPath,
        'selfie': draft.selfiePath,
        'mirror': draft.profileMirrorPath,
        'expiry': d == null
            ? null
            : '${d.year.toString().padLeft(4, '0')}-'
                '${d.month.toString().padLeft(2, '0')}-'
                '${d.day.toString().padLeft(2, '0')}',
      };
    });
    return <String, dynamic>{
      'saved_at': DateTime.now().millisecondsSinceEpoch,
      'profile_photo_path': profilePhotoPath,
      'docs': docs,
    };
  }

  void _persistDraftSoon() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 500), _flushDraft);
  }

  void _flushDraft() {
    _draftTimer?.cancel();
    _draftTimer = null;
    if (loading || _draftCleared) return;
    unawaited(
      DriverFormDraftStore.save(widget.service.userId, _draftSnapshot()),
    );
  }

  Future<void> _clearDraft() async {
    _draftCleared = true;
    _draftTimer?.cancel();
    _draftTimer = null;
    await DriverFormDraftStore.clear(widget.service.userId);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _flushDraft();
    }
  }

  /// Vuelve a poner lo guardado antes de que la página se recargara.
  Future<void> _restoreDraft() async {
    final saved = await DriverFormDraftStore.load(widget.service.userId);
    if (saved == null) return;
    final docs = saved['docs'];
    if (docs is Map) {
      docs.forEach((id, raw) {
        final draft = _documents[id.toString()];
        if (draft == null || raw is! Map) return;
        // Lo aprobado o ya en revisión no se vuelve a tocar.
        if (draft.approved || draft.pending) return;
        final number = raw['number']?.toString() ?? '';
        if (number.isNotEmpty) draft.number.text = number;
        draft.frontPath = raw['front']?.toString() ?? draft.frontPath;
        draft.backPath = raw['back']?.toString() ?? draft.backPath;
        draft.selfiePath = raw['selfie']?.toString() ?? draft.selfiePath;
        draft.profileMirrorPath =
            raw['mirror']?.toString() ?? draft.profileMirrorPath;
        final expiry = DateTime.tryParse(raw['expiry']?.toString() ?? '');
        if (expiry != null) draft.expiryDate = expiry;
        draft.dirty = true;
      });
    }
    final profile = saved['profile_photo_path']?.toString();
    if ((profilePhotoPath ?? '').isEmpty && profile != null && profile.isNotEmpty) {
      profilePhotoPath = profile;
    }
  }

  /// En Android, si el sistema cerró la app mientras la cámara estaba abierta,
  /// la foto tomada se recupera y se sube al volver a esta pantalla.
  Future<void> _recoverLostPick() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final userId = widget.service.userId;
    final pending = await DriverFormDraftStore.takePendingPick(userId);
    if (pending == null) return;
    try {
      final lost = await _picker.retrieveLostData();
      final file = lost.file;
      if (lost.isEmpty || file == null) return;
      final folder = pending['folder']?.toString() ?? '';
      final slot = pending['slot']?.toString() ?? '';
      if (folder.isEmpty || slot.isEmpty) return;
      String? mirror;
      final path = await _uploadPicked(
        file,
        folder: folder,
        slot: slot,
        mirrorFolder: pending['mirror_folder']?.toString(),
        mirrorSlot: pending['mirror_slot']?.toString(),
        onMirror: (value) => mirror = value,
      );
      if (path == null) return;
      if (folder == 'profile') {
        profilePhotoPath = path;
      } else if (folder == 'vehicle') {
        if (vehiclePhotoPaths.length < 4) vehiclePhotoPaths.add(path);
      } else if (folder.startsWith('documents/')) {
        final draft = _documents.putIfAbsent(
          folder.substring('documents/'.length),
          () => _DocumentDraft(folder.substring('documents/'.length)),
        );
        if (draft.approved || draft.pending) return;
        if (slot == 'front') draft.frontPath = path;
        if (slot == 'back') draft.backPath = path;
        if (slot == 'selfie') {
          draft.selfiePath = path;
          draft.profileMirrorPath = mirror;
        }
        draft.dirty = true;
      }
    } catch (_) {
      // Si no se pudo recuperar, el conductor vuelve a tomar la foto.
    }
  }

  Future<ImageSource?> _sourceSheet(String title) {
    return showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              const SizedBox(height: 14),
              ListTile(
                leading: const CircleAvatar(child: Icon(Icons.photo_camera_outlined)),
                title: const Text('Tomar una foto'),
                subtitle: const Text('Usar la cámara del teléfono'),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
              ListTile(
                leading: const CircleAvatar(child: Icon(Icons.photo_library_outlined)),
                title: const Text('Elegir de la galería'),
                subtitle: const Text('Seleccionar una imagen existente'),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickProfilePhoto() async {
    XFile? guidedPhoto;
    ImageSource? source;
    if (kIsWeb) {
      guidedPhoto = await _guidedCaptureFor(
        slot: 'profile',
        label: 'Foto de perfil',
        identity: true,
        hasBack: false,
        hasPhoto: profilePhotoPath?.isNotEmpty == true,
      );
      if (guidedPhoto == null) return;
    } else {
      source = await _sourceSheet('Foto de perfil');
      if (source == null) return;
    }
    setState(() => saving = true);
    try {
      final path = guidedPhoto != null
          ? await _uploadPicked(guidedPhoto, folder: 'profile', slot: 'profile')
          : await _pickAndUpload(folder: 'profile', slot: 'profile', source: source!);
      if (path != null && mounted) {
        setState(() => profilePhotoPath = path);
        _flushDraft();
      }
    } catch (e) {
      _snack(
        ExpressRuntimeChannel.userSafeError(
          e,
          fallback: 'No se pudo subir la foto. Intenta nuevamente.',
        ),
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _addVehiclePhoto() async {
    if (vehiclePhotoPaths.length >= 4) {
      _snack('Puedes cargar hasta 4 fotos del vehículo.');
      return;
    }
    final source = await _sourceSheet('Foto del vehículo');
    if (source == null) return;
    setState(() => saving = true);
    try {
      final path = await _pickAndUpload(
        folder: 'vehicle',
        slot: 'vehicle-' + vehiclePhotoPaths.length.toString(),
        source: source,
      );
      if (path != null && mounted) setState(() => vehiclePhotoPaths.add(path));
    } catch (e) {
      _snack(friendlyActionError('No se pudo subir la foto', e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  /// Consejos de preparación ya mostrados en esta sesión (uno por tipo).
  final Set<DriverCaptureKind> _guidePrepSeen = <DriverCaptureKind>{};

  /// Captura guiada de una foto del documento (frente, reverso o cara).
  /// Al subir de nuevo una foto ya cargada abre la cámara directo.
  Future<XFile?> _guidedCapture(
    Map<String, dynamic> requirement,
    String slot,
    _DocumentDraft draft,
  ) {
    final path = _slotPath(draft, slot);
    return _guidedCaptureFor(
      slot: slot,
      label: _text(requirement['label'], 'Documento'),
      identity: _identityRequirement(requirement),
      hasBack: requirement['require_back'] == true,
      hasPhoto: path != null && path.isNotEmpty,
    );
  }

  Future<XFile?> _guidedCaptureFor({
    required String slot,
    required String label,
    required bool identity,
    required bool hasBack,
    required bool hasPhoto,
  }) {
    final kind = switch (slot) {
      'selfie' || 'profile' => DriverCaptureKind.face,
      'back' => DriverCaptureKind.documentBack,
      _ => hasBack ? DriverCaptureKind.documentFront : DriverCaptureKind.document,
    };
    final title = switch (kind) {
      DriverCaptureKind.face => identity ? 'Foto de perfil' : 'Selfie',
      DriverCaptureKind.documentBack => 'Reverso del documento',
      DriverCaptureKind.documentFront => 'Frente del documento',
      DriverCaptureKind.document => label,
    };
    final prepKind = kind == DriverCaptureKind.documentBack
        ? DriverCaptureKind.documentFront
        : kind;
    final showPrep = !hasPhoto && _guidePrepSeen.add(prepKind);
    // Se guarda lo ya escrito antes de abrir la cámara, igual que antes.
    _flushDraft();
    return showDriverGuidedCapture(
      context,
      kind: kind,
      title: title,
      subject: label,
      showPrep: showPrep,
      pickFallback: (source) => _pickFallbackPhoto(
        source: source,
        frontCamera: slot == 'selfie' || slot == 'profile',
      ),
    );
  }

  /// Selector del sistema para la captura guiada (galería o cámara de reserva),
  /// con la misma reducción de siempre.
  Future<XFile?> _pickFallbackPhoto({
    required ImageSource source,
    required bool frontCamera,
  }) =>
      pickDriverPhoto(_picker, source: source, frontCamera: frontCamera);

  Future<void> _pickDocument(
    Map<String, dynamic> requirement,
    String slot,
  ) async {
    final id = requirement['id']?.toString();
    if (id == null) return;
    final faceSlot = slot == 'selfie' && _identityRequirement(requirement);
    final draft = _documents.putIfAbsent(id, () => _DocumentDraft(id));

    // En la web la foto se toma con la captura guiada (cámara con marco y
    // revisión). La galería sigue disponible dentro del mismo flujo.
    XFile? guidedPhoto;
    ImageSource? source;
    if (kIsWeb) {
      guidedPhoto = await _guidedCapture(requirement, slot, draft);
      if (guidedPhoto == null) return;
    } else {
      source = await _sourceSheet(_text(requirement['label'], 'Documento'));
      if (source == null) return;
    }

    setState(() => saving = true);
    try {
      String? mirror;
      final path = guidedPhoto != null
          ? await _uploadPicked(
              guidedPhoto,
              folder: 'documents/$id',
              slot: slot,
              mirrorFolder: faceSlot ? 'profile' : null,
              mirrorSlot: faceSlot ? 'profile' : null,
              onMirror: faceSlot ? (value) => mirror = value : null,
            )
          : await _pickAndUpload(
              folder: 'documents/' + id,
              slot: slot,
              source: source!,
              mirrorFolder: faceSlot ? 'profile' : null,
              mirrorSlot: faceSlot ? 'profile' : null,
              onMirror: faceSlot ? (value) => mirror = value : null,
            );
      if (path == null) return;
      setState(() {
        if (slot == 'front') draft.frontPath = path;
        if (slot == 'back') draft.backPath = path;
        if (slot == 'selfie') {
          draft.selfiePath = path;
          draft.profileMirrorPath = mirror;
        }
        draft.dirty = true;
      });
      _flushDraft();
    } catch (e) {
      _snack(
        ExpressRuntimeChannel.userSafeError(
          e,
          fallback: 'No se pudo subir el documento. Intenta nuevamente.',
        ),
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  bool _flowStepValid(String flowStep, {bool showMessage = true}) {
    String? message;
    if (flowStep == 'location') {
      if (!widget.editExisting && !registrationAllowed) {
        message = availabilityMessage ??
            'Express todavía no está disponible para conductores en esta zona.';
      } else if (countryCode == null || zoneId == null) {
        message = 'No pudimos validar una zona activa de Express.';
      } else if (selectedServices.isEmpty) {
        message = 'Selecciona al menos un servicio activo de la ciudad.';
      }
    } else if (flowStep == 'profile') {
      if (profilePhotoPath == null || profilePhotoPath!.isEmpty) {
        message = 'Carga tu fotografía facial.';
      }
    } else if (flowStep == 'vehicle' && _vehicleStepEnabled) {
      if (vehicleType.isEmpty) {
        message = 'Selecciona el tipo de vehículo que vas a utilizar.';
      } else if (selectedServices.isEmpty) {
        message = 'Selecciona al menos un servicio compatible con tu vehículo.';
      } else if (selectedServices.any((key) => !services.any(
          (service) => service['service_key']?.toString() == key &&
              _text(service['vehicle_type']).toLowerCase() == vehicleType
      ))) {
        message = 'Los servicios seleccionados no coinciden con tu vehículo.';
      } else if (brand.text.trim().isEmpty ||
          model.text.trim().isEmpty ||
          plate.text.trim().isEmpty) {
        message = 'Completa marca, modelo y placa.';
      } else if (vehiclePhotoPaths.isEmpty) {
        message = 'Sube al menos una foto del vehículo.';
      }
    } else if (flowStep == 'documents' && _documentsStepEnabled) {
      for (final requirement in requirements) {
        if (requirement['required'] != true) continue;
        final id = requirement['id']?.toString();
        if (id == null) continue;
        final draft = _documents[id] ?? _DocumentDraft(id);
        final label = _text(requirement['label'], 'Documento');
        if (requirement['require_number'] == true &&
            draft.number.text.trim().isEmpty) {
          message = 'Completa el número de ' + label + '.';
          break;
        }
        if (requirement['require_front'] == true &&
            (draft.frontPath?.isNotEmpty != true)) {
          message = 'Sube el frente de ' + label + '.';
          break;
        }
        if (requirement['require_back'] == true &&
            (draft.backPath?.isNotEmpty != true)) {
          message = 'Sube el reverso de ' + label + '.';
          break;
        }
        if (requirement['require_selfie'] == true &&
            (draft.selfiePath?.isNotEmpty != true)) {
          message = 'Toma la selfie solicitada para ' + label + '.';
          break;
        }
        if (_needsExpiry(requirement) &&
            draft.expiryDate == null && !draft.approved) {
          message = 'Indica el vencimiento de ' + label + '.';
          break;
        }
        if (draft.expiryDate != null) {
          final d=draft.expiryDate!;
          final now=DateTime.now();
          if (DateTime(d.year,d.month,d.day).isBefore(
             DateTime(now.year,now.month,now.day))) {
            message = 'El documento ' + label + ' está vencido.';
            break;
          }
        }
      }
    }

    if (message != null && showMessage) _snack(message);
    return message == null;
  }

  Future<void> _continue() async {
    final flow = _flowSteps;
    if (flow.isEmpty) return;
    final current = step.clamp(0, flow.length - 1).toInt();
    if (!_flowStepValid(flow[current])) return;
    if (current < flow.length - 1) {
      setState(() => step = current + 1);
    }
  }

  void _back() {
    if (step > 0) setState(() => step--);
  }

  String _documentNumberForCode(String code) {
    for (final requirement in requirements) {
      if (_text(requirement['code']) != code) continue;
      final id = requirement['id']?.toString();
      if (id == null || id.isEmpty) continue;
      return _documents[id]?.number.text.trim() ?? '';
    }
    return '';
  }

  Future<void> _submit() async {
    if (!widget.editExisting && !registrationAllowed) {
      _snack(
        availabilityMessage ??
            'Selecciona una ciudad activa de Express para continuar.',
      );
      setState(() => step = 0);
      return;
    }
    final flow = _flowSteps;
    for (var i = 0; i < flow.length; i++) {
      final flowStep = flow[i];
      if (flowStep == 'review') continue;
      if (!_flowStepValid(flowStep)) {
        setState(() => step = i);
        return;
      }
    }

    final vehicleYear =
        year.text.trim().isEmpty ? null : int.tryParse(year.text.trim());
    if (_vehicleStepEnabled &&
        year.text.trim().isNotEmpty &&
        vehicleYear == null) {
      _snack('El año del vehículo no es válido.');
      final vehicleStep = flow.indexOf('vehicle');
      if (vehicleStep >= 0) setState(() => step = vehicleStep);
      return;
    }

    final docs = <Map<String, dynamic>>[];
    for (final requirement in requirements) {
      final id = requirement['id']?.toString();
      if (id == null) continue;
      final draft = _documents[id];
      if (draft == null) continue;
      docs.add({
        'requirement_id': id,
        'document_type': _text(requirement['code'], 'document'),
        'document_number': draft.number.text.trim(),
        'front_object_path': draft.frontPath,
        'back_object_path': draft.backPath,
        'selfie_object_path': draft.selfiePath,
        'expires_at': draft.expiryDate == null ? null
            : '${draft.expiryDate!.year.toString().padLeft(4, '0')}-'
              '${draft.expiryDate!.month.toString().padLeft(2, '0')}-'
              '${draft.expiryDate!.day.toString().padLeft(2, '0')}',
      });
    }

    setState(() => saving = true);
    try {
      final result = await supabase.rpc(
        widget.webRegistrationMode
            ? 'submit_driver_web_onboarding'
            : widget.editExisting
                ? 'submit_driver_onboarding'
                : 'submit_driver_onboarding_v2',
        params: {
          'p_zone_id': zoneId,
          'p_license_number': _documentNumberForCode('driver_license'),
          'p_service_keys': selectedServices.toList(),
          'p_vehicle_type': vehicleType,
          'p_vehicle_brand': brand.text.trim(),
          'p_vehicle_model': model.text.trim(),
          'p_vehicle_color': color.text.trim(),
          'p_vehicle_plate': plate.text.trim(),
          'p_vehicle_year': vehicleYear,
          'p_profile_photo_path': profilePhotoPath,
          'p_vehicle_photo_paths': vehiclePhotoPaths,
          'p_documents': docs,
          if (!widget.editExisting || widget.webRegistrationMode)
            'p_lat': manualLocationSelected ? null : detectedLatitude,
          if (!widget.editExisting || widget.webRegistrationMode)
            'p_lng': manualLocationSelected ? null : detectedLongitude,
        },
      );
      kickDocumentReview();
      await _clearDraft();
      if (!mounted) return;
      setState(() => approval = 'pending');
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.verified_user_outlined, size: 42),
          title: const Text('Registro enviado'),
          content: const Text(
            'Tu solicitud quedó en revisión. Puedes consultar el estado y corregir documentos desde esta página o desde Express.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Entendido'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      _snack(friendlyActionError('No se pudo enviar el registro', e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void _snack(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  String _countryName(String code) {
    final row = countries.cast<Map<String, dynamic>?>().firstWhere(
          (e) => e?['code']?.toString() == code,
          orElse: () => null,
        );
    return row?['name']?.toString() ?? code;
  }

  String _zoneName(String id) {
    final row = zones.cast<Map<String, dynamic>?>().firstWhere(
          (e) => e?['id']?.toString() == id,
          orElse: () => null,
        );
    return row?['city']?.toString() ?? row?['name']?.toString() ?? id;
  }

  Widget _statusCard() {
    final approved = approval == 'approved';
    final tone = approved ? const Color(0xFF067647) : const Color(0xFFB54708);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark
        ? tone.withValues(alpha: .12)
        : approved
            ? const Color(0xFFECFDF3)
            : const Color(0xFFFFFAEB);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: tone.withOpacity(.25)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: tone.withOpacity(.12),
            foregroundColor: tone,
            child: Icon(approved ? Icons.verified_rounded : Icons.hourglass_top_rounded),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  approved ? 'Conductor aprobado' : 'Registro de conductor',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                ),
                const SizedBox(height: 3),
                Text(
                  approved
                      ? 'Puedes actualizar tus datos cuando sea necesario.'
                      : 'Completa los pasos. Tus documentos quedarán en revisión antes de recibir solicitudes.',
                  style: const TextStyle(height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _locationStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _HintCard(
          icon: Icons.my_location_rounded,
          title: widget.webRegistrationMode
              ? 'Ubicación para el registro'
              : 'Detectamos tu zona con GPS',
          text: widget.webRegistrationMode
              ? 'Usaremos tu ubicación una vez para sugerir país y ciudad. Solo sirve para completar el registro; no activamos ubicación para viajes. Si falla, puedes elegirlos manualmente.'
              : widget.editExisting
                  ? 'Usa tu ubicación para confirmar la zona operativa. Si no está disponible, puedes elegir país y ciudad manualmente.'
                  : 'Express intentará detectar automáticamente tu ciudad. Si el GPS no está disponible, selecciona país y ciudad manualmente para continuar.',
          action: TextButton.icon(
            onPressed: detecting ? null : () => _detectLocation(),
            icon: detecting
                ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.gps_fixed_rounded),
            label: Text(detecting ? 'Detectando...' : 'Detectar de nuevo'),
          ),
        ),
        const SizedBox(height: 14),
        if (!widget.editExisting &&
            zoneId != null &&
            !registrationAllowed) ...[
          _HintCard(
            icon: Icons.location_off_rounded,
            title: 'Zona todavía no disponible',
            text: availabilityMessage ??
                'Express todavía no está disponible para conductores en esta zona.',
          ),
          const SizedBox(height: 12),
        ],
        DropdownButtonFormField<String>(
          value: countryCode,
          decoration: const InputDecoration(
            labelText: 'País',
            prefixIcon: Icon(Icons.public_rounded),
          ),
          items: countries
              .map(
                (row) => DropdownMenuItem<String>(
                  value: row['code']?.toString(),
                  child: Text(row['name']?.toString() ?? row['code'].toString()),
                ),
              )
              .toList(),
          onChanged: saving ? null : _selectCountry,
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: zoneId,
          decoration: const InputDecoration(
            labelText: 'Ciudad',
            prefixIcon: Icon(Icons.location_city_rounded),
          ),
          items: zones
              .map(
                (row) => DropdownMenuItem<String>(
                  value: row['id']?.toString(),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle_outline_rounded, size: 18),
                      const SizedBox(width: 8),
                      Text(row['city']?.toString() ?? row['name'].toString()),
                    ],
                  ),
                ),
              )
              .toList(),
          onChanged: countryCode == null || saving ? null : _selectZone,
        ),
        const SizedBox(height: 18),
        const Text('Servicios activos en esta ciudad', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        Text(
          zoneId == null
              ? 'Selecciona una ciudad para ver sus servicios.'
              : services.isEmpty
                  ? 'No hay servicios de conductor activos en esta ciudad.'
                  : 'Solo verás servicios habilitados para ' + _zoneName(zoneId!) + '.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: services.map((service) {
            final key = service['service_key']?.toString() ?? '';
            final selected = selectedServices.contains(key);
            return FilterChip(
              selected: selected,
              avatar: Icon(
                _vehicleIcon(_text(service['vehicle_type'])),
                size: 18,
              ),
              label: Text(_text(service['name'], key)),
              onSelected: saving ? null : (value) => _toggleService(service, value),
            );
          }).toList(),
        ),
      ],
    );
  }

  Future<void> _captureManualIdentity() async {
    if (!_manualIdentity || saving) return;
    final identity = requirements.where((row) =>
        _identityRequirement(row)).toList();
    if (identity.isEmpty) {
      _snack('No encontramos el requisito de identidad para tu zona.');
      return;
    }
    final id = identity.first['id']?.toString();
    if (id == null || id.isEmpty) return;
    final draft = _documents.putIfAbsent(id, () => _DocumentDraft(id));
    // Interrupted attempts may already have uploaded their three private
    // pictures. Recover only this authenticated driver's matching requirement
    // photos; never treat these objects as an approved document by themselves.
    if (draft.frontPath == null || draft.backPath == null ||
        draft.selfiePath == null) {
      try {
        final prefix = widget.service.userId + '/documents/' + id;
        final staged = await supabase.storage.from('driver-onboarding')
            .list(path: prefix, searchOptions: const SearchOptions(limit: 100));
        String? latest(String slot) {
          final candidates = staged.where((photo) =>
              photo.name.startsWith(slot + '-') &&
              (photo.name.endsWith('.jpg') ||
               photo.name.endsWith('.png') ||
               photo.name.endsWith('.webp')))
              .map((photo) => photo.name).toList()..sort();
          return candidates.isEmpty ? null : prefix + '/' + candidates.last;
        }
        draft.frontPath ??= latest('front');
        draft.backPath ??= latest('back');
        draft.selfiePath ??= latest('selfie');
      } catch (_) {
        // The standard upload path remains available when listing is offline.
      }
    }
    final result = await Navigator.of(context)
        .push<DriverManualIdentityCaptureResult>(MaterialPageRoute(
      builder: (_) => DriverManualIdentityCapturePage(
        countryName: countryCode == null ? 'No seleccionado' : _countryName(countryCode!),
        initialDocumentNumber: draft.number.text,
        initialFrontPath: draft.frontPath,
        initialBackPath: draft.backPath,
        initialSelfiePath: draft.selfiePath,
        // En la web la captura guiada no tiene límite de tiempo.
        captureTimeout: kIsWeb ? null : const Duration(seconds: 60),
        uploadCameraPhoto: (slot) async {
          if (!kIsWeb) {
            return _pickAndUpload(
              folder: 'documents/$id',
              slot: slot,
              source: ImageSource.camera,
            );
          }
          final path = slot == 'front'
              ? draft.frontPath
              : slot == 'back'
                  ? draft.backPath
                  : draft.selfiePath;
          final photo = await _guidedCaptureFor(
            slot: slot,
            label: _text(identity.first['label'], 'Documento de identidad'),
            identity: true,
            hasBack: true,
            hasPhoto: path != null && path.isNotEmpty,
          );
          if (photo == null) return null;
          return _uploadPicked(photo, folder: 'documents/$id', slot: slot);
        },
      ),
    ));
    if (result == null || !mounted) return;
    setState(() {
      draft.number.text = result.documentNumber;
      draft.frontPath = result.frontPath;
      draft.backPath = result.backPath;
      draft.selfiePath = result.selfiePath;
      draft.dirty = true;
      profilePhotoPath = result.selfiePath;
    });
    _flushDraft();

    // An isolated identity edit must persist immediately. The regular signup
    // wizard still submits all data together in _submit().
    if (widget.editExisting && widget.focusSection == 'identity') {
      setState(() => saving = true);
      try {
        await supabase.rpc('update_my_driver_documents_for_review', params: {
          'p_documents': [
            {
              'requirement_id': id,
              'document_type': _text(identity.first['code'], 'identity_card'),
              'document_number': result.documentNumber,
              'front_object_path': result.frontPath,
              'back_object_path': result.backPath,
              'selfie_object_path': result.selfiePath,
            }
          ],
        });
        // The existing database trigger mirrors the selfie into the driver's
        // profile and starts independent review; no duplicate upload needed.
        kickDocumentReview();
        await _clearDraft();
        if (!mounted) return;
        Navigator.of(context).pop(true);
      } catch (e) {
        if (mounted) {
          _snack(ExpressRuntimeChannel.userSafeError(
            e,
            fallback: 'No se pudo enviar el carné a revisión. Intenta nuevamente.',
          ));
        }
      } finally {
        if (mounted) setState(() => saving = false);
      }
    }
  }

  Widget _profileStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _UploadTile(
        icon: Icons.badge_outlined,
        title: 'Carga tu documento',
        subtitle: 'Frente, reverso y una fotografía facial.',
        complete: profilePhotoPath?.isNotEmpty == true,
        onTap: saving ? null : _captureManualIdentity,
      ),
      const SizedBox(height: 12),
      if (countryCode != null && zoneId != null)
        _InfoLine(icon: Icons.pin_drop_outlined,
          text: '${_countryName(countryCode!)} · ${_zoneName(zoneId!)}'),
    ],
  );
  Widget _focusedIdentityStep() {
    final targets = _focusedTargets();
    if (targets.isEmpty) return _profileStep();
    return _documentsStep(only: targets, focused: true);
  }

  // Profile photographs have their own upload and save flow. They must not
  // reopen the three-step identity/carnet capture.
  Widget _focusedProfilePhotoStep() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _UploadTile(
            icon: Icons.account_circle_outlined,
            title: 'Foto de perfil',
            subtitle: 'Sube solo tu fotografía; no es necesario repetir el carné.',
            complete: profilePhotoPath?.isNotEmpty == true,
            onTap: saving ? null : _pickProfilePhoto,
          ),
          const SizedBox(height: 12),
          const _HintCard(
            icon: Icons.info_outline_rounded,
            title: 'Revisión independiente',
            text: 'La foto de perfil se revisa por separado. El frente y reverso '
                'de tu documento conservan sus aprobaciones.',
          ),
        ],
      );

  Widget _focusedLocationStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _HintCard(
          icon: Icons.public_rounded,
          title: 'País y zona de trabajo',
          text:
              'Si cambias de país o ciudad, tu cuenta de conductor volverá a revisión antes de recibir solicitudes.',
          action: TextButton.icon(
            onPressed: detecting ? null : () => _detectLocation(),
            icon: detecting
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.gps_fixed_rounded),
            label: Text(detecting ? 'Detectando...' : 'Usar mi ubicación'),
          ),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          value: countryCode,
          decoration: const InputDecoration(
            labelText: 'País',
            prefixIcon: Icon(Icons.public_rounded),
          ),
          items: countries
              .map(
                (row) => DropdownMenuItem<String>(
                  value: row['code']?.toString(),
                  child: Text(
                    row['name']?.toString() ?? row['code'].toString(),
                  ),
                ),
              )
              .toList(),
          onChanged: saving ? null : _selectCountry,
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: zoneId,
          decoration: const InputDecoration(
            labelText: 'Zona / ciudad',
            prefixIcon: Icon(Icons.location_city_rounded),
          ),
          items: zones
              .map(
                (row) => DropdownMenuItem<String>(
                  value: row['id']?.toString(),
                  child: Text(
                    row['city']?.toString() ?? row['name'].toString(),
                  ),
                ),
              )
              .toList(),
          onChanged: countryCode == null || saving ? null : _selectZone,
        ),
      ],
    );
  }

  Widget _focusedDocumentsStep() {
    final targets = _focusedTargets();
    if (targets.isEmpty) {
      return const _HintCard(
        icon: Icons.description_outlined,
        title: 'Documento no disponible',
        text: 'Tu zona no pide este documento.',
      );
    }
    return _documentsStep(only: targets, focused: true);
  }

  Widget _vehicleStep() {
    final selectedNames = services
        .where((e) => selectedServices.contains(e['service_key']?.toString()))
        .map((e) => _text(e['name']))
        .where((e) => e.isNotEmpty)
        .join(', ');

    final types = services
        .map((service) => _text(service['vehicle_type']).toLowerCase())
        .where((type) => type.isNotEmpty && type != 'none')
        .toSet()
        .toList()..sort();
    if (vehicleType.isNotEmpty && !types.contains(vehicleType)) {
      types.add(vehicleType);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('¿Qué vehículo vas a ocupar?',
          style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        const Text('Selecciona tu vehículo. Solo recibirás servicios compatibles con tu zona.'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            for (final type in types)
              ChoiceChip(
                avatar: Icon(_vehicleIcon(type), size: 18),
                label: Text(switch(type) {
                  'motorcycle' => 'Moto',
                  'car' => 'Automóvil',
                  'suv' => 'SUV',
                  'van' => 'Van',
                  'bicycle' => 'Bicicleta',
                  _ => type,
                }),
                selected: vehicleType == type,
                onSelected: saving ? null : (value) {
                  if (!value) return;
                  setState(() {
                    vehicleType = type;
                    selectedServices.removeWhere((key) => !services.any(
                      (service) => service['service_key']?.toString() == key &&
                          _text(service['vehicle_type']).toLowerCase() == type,
                    ));
                    final matching = services.where((service) =>
                      _text(service['vehicle_type']).toLowerCase() == type).toList();
                    if (selectedServices.isEmpty && matching.length == 1) {
                      selectedServices.add(matching.first['service_key'].toString());
                    }
                  });
                },
              ),
          ],
        ),
        if (vehicleType.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Servicios que realizarás con este vehículo',
              style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 7),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final service in services.where((row) =>
                _text(row['vehicle_type']).toLowerCase() == vehicleType))
              FilterChip(
                label: Text(_text(service['name'],
                    _text(service['service_key'], 'Servicio'))),
                selected: selectedServices.contains(
                    service['service_key']?.toString()),
                onSelected: saving ? null
                    : (selected) => _toggleService(service, selected),
              ),
          ]),
        ],
        if (selectedNames.isNotEmpty) ...[
          const SizedBox(height: 8),
          _HintCard(
            icon: _vehicleIcon(vehicleType),
            title: 'Vehículo para ' + selectedNames,
            text: 'Estos servicios están habilitados en tu zona.',
          ),
        ],
        const SizedBox(height: 12),
        TextField(controller: brand, decoration: const InputDecoration(labelText: 'Marca')),
        const SizedBox(height: 12),
        TextField(controller: model, decoration: const InputDecoration(labelText: 'Modelo')),
        const SizedBox(height: 12),
        TextField(controller: color, decoration: const InputDecoration(labelText: 'Color')),
        const SizedBox(height: 12),
        TextField(controller: plate, decoration: const InputDecoration(labelText: 'Placa')),
        const SizedBox(height: 12),
        TextField(
          controller: year,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Año'),
        ),
        const SizedBox(height: 14),
        _UploadTile(
          icon: Icons.directions_car_filled_outlined,
          title: 'Fotos del vehículo',
          subtitle: vehiclePhotoPaths.isEmpty
              ? 'Agrega al menos una foto. Puedes subir hasta 4.'
              : vehiclePhotoPaths.length.toString() + ' foto(s) cargada(s)',
          complete: vehiclePhotoPaths.isNotEmpty,
          onTap: saving ? null : _addVehiclePhoto,
        ),
        if (vehiclePhotoPaths.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (var i = 0; i < vehiclePhotoPaths.length; i++)
                InputChip(
                  label: Text('Foto ' + (i + 1).toString()),
                  avatar: const Icon(Icons.image_outlined, size: 18),
                  onDeleted: saving
                      ? null
                      : () => setState(() => vehiclePhotoPaths.removeAt(i)),
                ),
            ],
          ),
        ],
      ],
    );
  }

  bool _needsExpiry(Map<String,dynamic> requirement) {
    if (requirement['expiration_required'] == true) return true;
    final code = _text(requirement['code']).toLowerCase();
    return code == 'driver_license' || code == 'soat'
        || code.contains('insurance') || code.contains('seguro')
        || code.contains('technical_inspection')
        || code.contains('revision_tecnica');
  }

  bool _mayRenew(_DocumentDraft draft, Map<String, dynamic> requirement) {
    if (!draft.approved) return true;
    final expires = draft.expiryDate;
    // Legacy approved documents have no expiry; let drivers renew them
    // explicitly with a new photograph instead of locking them forever.
    if (expires == null) return _needsExpiry(requirement);
    final now = DateTime.now();
    final remaining = DateTime(expires.year, expires.month, expires.day)
        .difference(DateTime(now.year, now.month, now.day)).inDays;
    return remaining <= 30;
  }

  Future<void> _chooseDocumentExpiry(_DocumentDraft draft) async {
    final today = DateTime.now();
    final first = DateTime(today.year, today.month, today.day);
    final initial = draft.expiryDate != null &&
        !draft.expiryDate!.isBefore(first)
      ? draft.expiryDate! : first;
    final selected = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: DateTime(today.year + 15, today.month, today.day),
      helpText: 'Fecha de vencimiento del documento',
    );
    if (selected == null || !mounted) return;
    setState(() {
      draft.expiryDate = selected;
      draft.dirty = true;
    });
    _flushDraft();
  }

  String? _slotPath(_DocumentDraft draft, String slot) => switch (slot) {
        'front' => draft.frontPath,
        'back' => draft.backPath,
        'selfie' => draft.selfiePath,
        _ => null,
      };

  (String, Color) _slotLook(String status) {
    return switch (status) {
      'approved' => ('Aprobado', const Color(0xFF067647)),
      'rejected' => ('Rechazado', const Color(0xFFB42318)),
      'pending' => ('En revisión', const Color(0xFFB54708)),
      'ready' => ('Por guardar', const Color(0xFFB54708)),
      _ => ('Falta cargar', Theme.of(context).colorScheme.onSurfaceVariant),
    };
  }

  bool _slotReplaceBlocked(_DocumentDraft draft, String status) =>
      saving ||
      ((status == 'pending' || status == 'approved') &&
          !draft.renewalRequested);

  /// En «Documento de identidad» siempre se piden número, frente, reverso y
  /// foto de perfil, igual en todos los países.
  Map<String, dynamic> _effectiveRequirement(Map<String, dynamic> requirement) {
    if (!_identityRequirement(requirement)) return requirement;
    return <String, dynamic>{
      ...requirement,
      'require_number': true,
      'require_front': true,
      'require_back': true,
      'require_selfie': true,
    };
  }

  /// Filas de fotos del documento, en orden fijo: frente, reverso y
  /// selfie / foto de perfil.
  List<(String slot, String label, IconData icon)> _slotSpecs(
      Map<String, dynamic> requirement) {
    final identity = _identityRequirement(requirement);
    final hasBack = requirement['require_back'] == true;
    return [
      if (requirement['require_front'] == true)
        (
          'front',
          hasBack ? 'Frente' : 'Documento',
          Icons.credit_card_rounded,
        ),
      if (hasBack)
        ('back', 'Reverso', Icons.flip_to_back_rounded),
      if (requirement['require_selfie'] == true)
        (
          'selfie',
          identity ? 'Foto de perfil' : 'Selfie',
          Icons.face_retouching_natural_rounded,
        ),
    ];
  }

  /// Estado de una foto. La foto de perfil del carné unifica la fotografía
  /// facial y la foto de perfil.
  String _slotState(
      Map<String, dynamic> requirement, _DocumentDraft draft, String slot) {
    final base = draft.slotStatus(slot);
    if (slot != 'selfie' || !_identityRequirement(requirement)) return base;
    if (base == 'missing' || base == 'ready') return base;
    return switch (driverFaceReviewState(
      selfieStatus: base,
      profilePart: draft.reviewParts['profile'],
      currentProfilePath: profilePhotoPath,
    )) {
      DriverDocState.missing => 'missing',
      DriverDocState.pending => 'pending',
      DriverDocState.approved => 'approved',
      DriverDocState.rejected => 'rejected',
    };
  }

  String _slotReason(
      Map<String, dynamic> requirement, _DocumentDraft draft, String slot) {
    if (draft.slotStatus(slot) != 'rejected' &&
        _slotState(requirement, draft, slot) != 'rejected') {
      return '';
    }
    final part = draft.reviewParts[slot];
    final own = part is Map ? _text(part['reason']) : '';
    if (slot == 'selfie' && _identityRequirement(requirement)) {
      return driverFaceRejectionReason(
        selfieStatus: draft.slotStatus('selfie'),
        selfieReason: own,
        profilePart: draft.reviewParts['profile'],
        currentProfilePath: profilePhotoPath,
      );
    }
    return own;
  }

  /// Archivos ya cargados, en el orden de la lista, para el visor.
  List<(Map<String, dynamic>, String, DriverDocumentPreviewItem)>
      _documentPreviewEntries(List<Map<String, dynamic>> source) {
    final out =
        <(Map<String, dynamic>, String, DriverDocumentPreviewItem)>[];
    for (final requirement in source) {
      final id = requirement['id']?.toString() ?? '';
      final draft = _documents[id];
      if (draft == null) continue;
      final specs = _slotSpecs(requirement);
      for (final spec in specs) {
        final path = _slotPath(draft, spec.$1);
        if (path == null || path.isEmpty) continue;
        final state = _slotState(requirement, draft, spec.$1);
        final look = _slotLook(state);
        final label = _text(requirement['label'], 'Documento');
        final reason = _slotReason(requirement, draft, spec.$1);
        out.add((
          requirement,
          spec.$1,
          DriverDocumentPreviewItem(
            title: specs.length > 1 ? '$label · ${spec.$2}' : label,
            path: path,
            statusLabel: look.$1,
            statusColor: look.$2,
            rejectionReason: state == 'rejected'
                ? (reason.isEmpty ? draft.rejectionReason : reason)
                : null,
            onReplace: _slotReplaceBlocked(draft, state)
                ? null
                : () => _pickDocument(requirement, spec.$1),
          ),
        ));
      }
    }
    return out;
  }

  void _openDocumentPreview(
      List<Map<String, dynamic>> source, String requirementId, String slot) {
    final entries = _documentPreviewEntries(source);
    final index = entries.indexWhere(
      (e) => e.$1['id']?.toString() == requirementId && e.$2 == slot,
    );
    if (index < 0) return;
    showDriverDocumentPreview(
      context,
      items: entries.map((e) => e.$3).toList(),
      initialIndex: index,
    );
  }

  /// Los documentos que abre la pantalla enfocada (ya con las reglas del
  /// documento de identidad aplicadas).
  List<Map<String, dynamic>> _focusedTargets() {
    switch (widget.focusSection) {
      case 'identity':
        return requirements
            .where(_identityRequirement)
            .take(1)
            .map(_effectiveRequirement)
            .toList();
      case 'documents':
        final wanted = widget.focusRequirementId;
        return requirements
            .where((row) =>
                !_identityRequirement(row) &&
                (wanted == null || row['id']?.toString() == wanted))
            .toList();
      default:
        return const <Map<String, dynamic>>[];
    }
  }

  bool _requirementComplete(
      Map<String, dynamic> requirement, _DocumentDraft draft) {
    if (requirement['require_number'] == true &&
        draft.number.text.trim().isEmpty) {
      return false;
    }
    if (requirement['require_front'] == true &&
        draft.frontPath?.isNotEmpty != true) {
      return false;
    }
    if (requirement['require_back'] == true &&
        draft.backPath?.isNotEmpty != true) {
      return false;
    }
    if (requirement['require_selfie'] == true &&
        draft.selfiePath?.isNotEmpty != true) {
      return false;
    }
    if (_needsExpiry(requirement) && draft.expiryDate == null) return false;
    return true;
  }

  Widget _documentForm(
    Map<String, dynamic> requirement,
    List<Map<String, dynamic>> source,
  ) {
    final id = requirement['id']?.toString() ?? '';
    final draft = _documents.putIfAbsent(id, () => _DocumentDraft(id));
    final scheme = Theme.of(context).colorScheme;
    final locked = draft.approved && !draft.renewalRequested;
    final identity = _identityRequirement(requirement);
    final specs = _slotSpecs(requirement);
    final states = {
      for (final spec in specs) spec.$1: _slotState(requirement, draft, spec.$1)
    };
    final reasons = {
      for (final spec in specs) spec.$1: _slotReason(requirement, draft, spec.$1)
    };
    final anyRejected = states.values.contains('rejected');
    final anyPending = states.values.contains('pending');
    // Un documento sin partes revisadas por separado se rechaza completo.
    final overall = draft.approved && !anyRejected
        ? DriverDocState.approved
        : (draft.rejected || anyRejected)
            ? DriverDocState.rejected
            : (draft.pending || anyPending)
                ? DriverDocState.pending
                : DriverDocState.missing;
    final tone = driverDocStateColor(overall, scheme.onSurfaceVariant);
    final showExpiry = _needsExpiry(requirement) ||
        draft.expiryDate != null ||
        identity;
    final perSlotReason = reasons.values.any((r) => r.isNotEmpty);
    final slots = <DriverDocumentFormSlot>[
      for (final spec in specs)
        () {
          final path = _slotPath(draft, spec.$1);
          final has = path != null && path.isNotEmpty;
          final state = states[spec.$1] ?? 'missing';
          final look = _slotLook(state);
          final rejected = state == 'rejected';
          return DriverDocumentFormSlot(
            slot: spec.$1,
            label: spec.$2,
            icon: spec.$3,
            path: path,
            statusLabel: look.$1,
            statusColor: look.$2,
            reason: rejected ? reasons[spec.$1] : null,
            actionLabel: !has
                ? 'Subir foto'
                : rejected
                    ? 'Subir de nuevo'
                    : 'Reemplazar',
            primaryAction: !has || rejected,
            onAction: !has
                ? (saving ? null : () => _pickDocument(requirement, spec.$1))
                : _slotReplaceBlocked(draft, state)
                    ? null
                    : () => _pickDocument(requirement, spec.$1),
            onView: has
                ? () => _openDocumentPreview(source, id, spec.$1)
                : null,
          );
        }(),
    ];
    final code = _text(requirement['code']).toLowerCase();
    final policy = code.contains('soat') ||
        code.contains('soa') ||
        code.contains('insurance') ||
        code.contains('seguro');
    return DriverDocumentForm(
      key: ValueKey('document-form-$id'),
      title: _text(requirement['label'], 'Documento'),
      description: _text(requirement['description']),
      required: requirement['required'] == true,
      statusLabel: driverDocStateLabel(overall),
      statusColor: tone,
      icon: locked
          ? Icons.verified_rounded
          : overall == DriverDocState.rejected
              ? Icons.error_outline_rounded
              : Icons.badge_outlined,
      slots: slots,
      numberController:
          requirement['require_number'] == true ? draft.number : null,
      numberLabel: policy ? 'Número de póliza' : 'Número del documento',
      numberReadOnly: locked,
      onNumberChanged: (_) {
        setState(() => draft.dirty = true);
        _persistDraftSoon();
      },
      showExpiry: showExpiry,
      expiry: draft.expiryDate,
      onPickExpiry:
          saving || locked ? null : () => _chooseDocumentExpiry(draft),
      docReason: draft.rejected && !perSlotReason ? draft.rejectionReason : null,
      lockedNote: locked
          ? 'Este documento ya fue aprobado. No necesitas volver a cargarlo.'
          : null,
      borderColor: overall == DriverDocState.rejected
          ? scheme.error.withValues(alpha: .55)
          : locked
              ? scheme.primary.withValues(alpha: .5)
              : null,
      fillColor: locked
          ? scheme.primaryContainer.withValues(alpha: .28)
          : overall == DriverDocState.rejected
              ? scheme.errorContainer.withValues(alpha: .25)
              : null,
      extra: [
        if (draft.approved &&
            _mayRenew(draft, requirement) &&
            !draft.renewalRequested) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Renovar documento'),
            onPressed: saving
                ? null
                : () => setState(() {
                      draft.renewalRequested = true;
                      draft.dirty = true;
                    }),
          ),
        ],
        if (draft.renewalRequested) ...[
          const SizedBox(height: 6),
          const Text(
            'Para renovar, elige la nueva fecha y reemplaza al '
            'menos una fotografía. La renovación quedará en revisión.',
          ),
        ],
      ],
    );
  }

  Widget _documentsStep({
    List<Map<String, dynamic>>? only,
    bool focused = false,
  }) {
    final source = only ?? requirements;
    if (source.isEmpty) {
      return const _HintCard(
        icon: Icons.description_outlined,
        title: 'Sin documentos configurados',
        text: 'Por ahora no necesitas adjuntar documentos.',
      );
    }

    final approvedCount = source
        .where((r) => (_documents[r['id']?.toString() ?? '']?.approved) == true)
        .length;

    return Column(
      children: [
        if (documentReviewEnabled)
          const Padding(
            key: Key('document-review-consent'),
            padding: EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 18),
                SizedBox(width: 8),
                Expanded(child: Text(documentReviewConsentText)),
              ],
            ),
          ),
        if (!focused)
          DriverDocumentsSummaryBar(
            approved: approvedCount,
            total: source.length,
          ),
        ...source.map(
          (requirement) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _documentForm(requirement, source),
          ),
        ),
      ],
    );
  }

  Widget _reviewStep() {
    final serviceNames = services
        .where((e) => selectedServices.contains(e['service_key']?.toString()))
        .map((e) => _text(e['name']))
        .where((e) => e.isNotEmpty)
        .join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _HintCard(
          icon: Icons.fact_check_outlined,
          title: 'Revisa antes de enviar',
          text:
              'Al enviar tu solicitud, podrás consultar el estado de revisión de tu cuenta.',
        ),
        const SizedBox(height: 14),
        _ReviewRow(
          'País',
          countryCode == null ? '—' : _countryName(countryCode!),
        ),
        _ReviewRow('Ciudad', zoneId == null ? '—' : _zoneName(zoneId!)),
        _ReviewRow('Servicios', serviceNames.isEmpty ? '—' : serviceNames),
        if (_licenseRequirementEnabled)
          _ReviewRow(
            'Licencia',
            _documentNumberForCode('driver_license').isEmpty
                ? '—'
                : _documentNumberForCode('driver_license'),
          ),
        if (_vehicleStepEnabled) ...[
          _ReviewRow(
            'Vehículo',
            (brand.text.trim() + ' ' + model.text.trim()).trim(),
          ),
          _ReviewRow(
            'Placa',
            plate.text.trim().isEmpty ? '—' : plate.text.trim(),
          ),
        ],
        if (_documentsStepEnabled)
          _ReviewRow(
            'Documentos',
            requirements.length.toString() + ' requisito(s)',
          ),
        const SizedBox(height: 12),
        CheckboxListTile(
          value: true,
          onChanged: null,
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Confirmo que la información entregada es correcta.',
          ),
          subtitle: const Text(
            'La aprobación puede rechazarse si los datos no coinciden.',
          ),
        ),
      ],
    );
  }

  String _flowStepShortLabel(String flowStep) {
    switch (flowStep) {
      case 'location':
        return 'Zona';
      case 'profile':
        return 'Perfil';
      case 'vehicle':
        return 'Vehículo';
      case 'documents':
        return 'Documentos';
      default:
        return 'Revisión';
    }
  }

  Widget _flowMotionHeader(List<String> flowSteps, int safeStep) {
    final total = flowSteps.length;
    final progress = total == 0 ? 0.0 : (safeStep + 1) / total;
    final currentLabel = total == 0
        ? 'Preparando registro'
        : _flowStepShortLabel(flowSteps[safeStep]);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Theme.of(context).dividerColor.withValues(alpha: .55),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: ExpressMotionSwap(
                  alignment: Alignment.centerLeft,
                  duration: ExpressMotion.fast,
                  incomingOffset: const Offset(.025, 0),
                  child: Text(
                    currentLabel,
                    key: ValueKey('driver-flow-label-' +
                        safeStep.toString() +
                        '-' +
                        currentLabel),
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
              Text(
                'Paso ' + (safeStep + 1).toString() + ' de ' + total.toString(),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ExpressMotionProgress(
            value: progress,
            height: 7,
            color: const Color(0xFF0B57D0),
          ),
        ],
      ),
    );
  }

  Step _buildFlowStep(String flowStep, int index) {
    final completed = step > index;
    switch (flowStep) {
      case 'location':
        return Step(
          title: const Text('País, ciudad y servicios'),
          subtitle: const Text('GPS + disponibilidad local'),
          isActive: step >= index,
          state: completed ? StepState.complete : StepState.indexed,
          content: _locationStep(),
        );
      case 'profile':
        return Step(
          title: const Text('Perfil'),
          subtitle: const Text('Foto personal'),
          isActive: step >= index,
          state: completed ? StepState.complete : StepState.indexed,
          content: _profileStep(),
        );
      case 'vehicle':
        return Step(
          title: const Text('Vehículo'),
          subtitle: Text(
            vehicleType == 'motorcycle'
                ? 'Datos y fotografías de la moto'
                : 'Datos y fotografías',
          ),
          isActive: step >= index,
          state: completed ? StepState.complete : StepState.indexed,
          content: _vehicleStep(),
        );
      case 'documents':
        return Step(
          title: const Text('Documentos'),
          subtitle: const Text('Requisitos activos de tu ciudad'),
          isActive: step >= index,
          state: completed ? StepState.complete : StepState.indexed,
          content: _documentsStep(),
        );
      default:
        return Step(
          title: const Text('Revisar y enviar'),
          subtitle: const Text('Solicitud de aprobación'),
          isActive: step >= index,
          content: _reviewStep(),
        );
    }
  }

  IconData _vehicleIcon(String type) {
    switch (type) {
      case 'car':
        return Icons.directions_car_filled_rounded;
      case 'van':
      case 'truck':
        return Icons.local_shipping_rounded;
      default:
        return Icons.two_wheeler_rounded;
    }
  }

  Future<void> _saveFocusedLocation() async {
    if (zoneId == null || zoneId!.isEmpty) {
      _snack('Selecciona país y zona.');
      return;
    }
    setState(() => saving = true);
    try {
      final result = await supabase.rpc(
        'request_my_driver_zone_change',
        params: {'p_zone_id': zoneId},
      );
      if (!mounted) return;
      setState(() => approval = 'pending');
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.hourglass_top_rounded),
          title: const Text('Cambio enviado a revisión'),
          content: Text(
            'Actualizamos tu zona a ' +
                _zoneName(zoneId!) +
                '. Tu cuenta quedará en revisión antes de volver a recibir solicitudes.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Entendido'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      _snack(
        ExpressRuntimeChannel.userSafeError(
          e,
          fallback: 'No se pudo cambiar la zona. Intenta nuevamente.',
        ),
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _saveFocusedProfilePhoto() async {
    if (profilePhotoPath == null || profilePhotoPath!.isEmpty) {
      _snack('Sube una foto de perfil.');
      return;
    }
    setState(() => saving = true);
    try {
      final result = await supabase.rpc(
        'update_my_driver_profile_photo_for_review',
        params: {'p_profile_photo_path': profilePhotoPath},
      );
      if (!mounted) return;
      setState(() => approval = 'pending');
      Navigator.pop(context, result);
    } catch (e) {
      _snack(
        ExpressRuntimeChannel.userSafeError(
          e,
          fallback: 'No se pudo guardar la foto de perfil.',
        ),
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _saveFocusedVehicle() async {
    if (!_flowStepValid('vehicle')) return;
    final vehicleYear =
        year.text.trim().isEmpty ? null : int.tryParse(year.text.trim());
    if (year.text.trim().isNotEmpty && vehicleYear == null) {
      _snack('El año del vehículo no es válido.');
      return;
    }
    setState(() => saving = true);
    try {
      final result = await supabase.rpc(
        'update_my_driver_vehicle_services_for_review',
        params: {
          'p_vehicle_type': vehicleType,
          'p_vehicle_brand': brand.text.trim(),
          'p_vehicle_model': model.text.trim(),
          'p_vehicle_color': color.text.trim(),
          'p_vehicle_plate': plate.text.trim(),
          'p_vehicle_year': vehicleYear,
          'p_vehicle_photo_paths': vehiclePhotoPaths,
          'p_service_keys': selectedServices.toList()..sort(),
        },
      );
      if (!mounted) return;
      setState(() => approval = 'pending');
      Navigator.pop(context, result);
    } catch (e) {
      _snack(
        ExpressRuntimeChannel.userSafeError(
          e,
          fallback: 'No se pudieron guardar los datos del vehículo.',
        ),
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _saveFocusedDocuments() async {
    final extra = _focusedTargets();
    final docs = <Map<String, dynamic>>[];
    String? profileMirror;

    for (final requirement in extra) {
      final id = requirement['id']?.toString();
      if (id == null || id.isEmpty) continue;
      final draft = _documents[id] ?? _DocumentDraft(id);
      final label = _text(requirement['label'], 'Documento');

      // Approved documents are immutable from the driver's correction flow.
      if (draft.approved && !draft.renewalRequested) continue;

      if (draft.rejected && !draft.dirty) {
        _snack('Corrige únicamente $label. Los documentos aprobados no se vuelven a cargar.');
        return;
      }

      // A document already pending review does not need to be resubmitted
      // unless the driver actually changed it.
      if (draft.pending && !draft.dirty) continue;

      if (draft.renewalRequested &&
          draft.frontPath == draft.originalFrontPath &&
          draft.backPath == draft.originalBackPath &&
          draft.selfiePath == draft.originalSelfiePath) {
        _snack('Renueva al menos una fotografía de $label para enviar.');
        return;
      }
      if (!_requirementComplete(requirement, draft)) {
        _snack('Completa todos los datos y fotos de ' + label + '.');
        return;
      }
      if (_identityRequirement(requirement) &&
          draft.profileMirrorPath?.isNotEmpty == true) {
        profileMirror = draft.profileMirrorPath;
      }

      docs.add({
        'requirement_id': id,
        'document_type': _text(requirement['code'], 'document'),
        'document_number': draft.number.text.trim(),
        'front_object_path': draft.frontPath,
        'back_object_path': draft.backPath,
        'selfie_object_path': draft.selfiePath,
        'expires_at': draft.expiryDate == null ? null
            : '${draft.expiryDate!.year.toString().padLeft(4, '0')}-'
              '${draft.expiryDate!.month.toString().padLeft(2, '0')}-'
              '${draft.expiryDate!.day.toString().padLeft(2, '0')}',
      });
    }

    if (docs.isEmpty) {
      _snack('No hay documentos nuevos o rechazados para enviar.');
      return;
    }

    setState(() => saving = true);
    try {
      if (profileMirror != null) {
        // La foto de perfil es la misma imagen del carné: se guarda primero en
        // su lugar para que el expediente no la deje como foto de perfil.
        await supabase.rpc(
          'update_my_driver_profile_photo_for_review',
          params: {'p_profile_photo_path': profileMirror},
        );
      }
      final result = await supabase.rpc(
        'update_my_driver_documents_for_review',
        params: {'p_documents': docs},
      );
      kickDocumentReview();
      await _clearDraft();
      if (!mounted) return;
      setState(() => approval = 'pending');
      Navigator.pop(context, result);
    } catch (e) {
      _snack(
        ExpressRuntimeChannel.userSafeError(
          e,
          fallback: 'No se pudieron guardar los documentos.',
        ),
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  String _focusedTitle() {
    switch (widget.focusSection) {
      case 'location':
        return 'País y zona';
      case 'identity':
        return 'Documento de identidad';
      case 'profile':
        return 'Foto de perfil';
      case 'vehicle':
        return 'Datos del vehículo';
      case 'documents':
        final targets = _focusedTargets();
        return targets.length == 1
            ? _text(targets.first['label'], 'Documento')
            : 'Vehículo y documentos';
      default:
        return 'Vehículo y documentos';
    }
  }

  Widget _focusedContent() {
    switch (widget.focusSection) {
      case 'location':
        return _focusedLocationStep();
      case 'identity':
        return _focusedIdentityStep();
      case 'profile':
        return _focusedProfilePhotoStep();
      case 'vehicle':
        return _vehicleStep();
      case 'documents':
        return _focusedDocumentsStep();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget? _focusedFooter() {
    VoidCallback? action;
    String label = 'Guardar';
    var enabled = true;
    switch (widget.focusSection) {
      case 'location':
        action = _saveFocusedLocation;
        label = 'Guardar y enviar a revisión';
        break;
      case 'identity':
      case 'documents':
        final targets = _focusedTargets();
        if (targets.isEmpty) return null;
        var editable = false;
        var complete = true;
        var changed = false;
        for (final requirement in targets) {
          final id = requirement['id']?.toString() ?? '';
          final draft = _documents[id] ?? _DocumentDraft(id);
          if (draft.approved && !draft.renewalRequested) continue;
          editable = true;
          if (!_requirementComplete(requirement, draft)) complete = false;
          if (draft.dirty) changed = true;
        }
        final pendingOnly = targets.every((requirement) {
          final draft = _documents[requirement['id']?.toString() ?? ''];
          return draft != null &&
              (draft.approved || draft.pending) &&
              !draft.dirty &&
              !draft.renewalRequested;
        });
        if (!editable || pendingOnly) return null;
        action = _saveFocusedDocuments;
        label = 'Guardar documentos';
        enabled = complete && changed;
        break;
      case 'profile':
        action = _saveFocusedProfilePhoto;
        label = 'Guardar foto de perfil';
        break;
      case 'vehicle':
        action = _saveFocusedVehicle;
        label = 'Guardar vehículo';
        break;
      default:
        return null;
    }

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border(
            top: BorderSide(
              color: Theme.of(context).dividerColor.withValues(alpha: .55),
            ),
          ),
        ),
        child: FilledButton.icon(
          onPressed: saving || !enabled ? null : action,
          icon: saving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.save_rounded),
          label: Text(label),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            backgroundColor: const Color(0xFF0B57D0),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _flushDraft();
    _draftTimer?.cancel();
    brand.dispose();
    model.dispose();
    color.dispose();
    plate.dispose();
    year.dispose();
    for (final draft in _documents.values) {
      draft.dispose();
    }
    _approvalWatcher.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_focusedEdit) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text(_focusedTitle()),
          backgroundColor: Theme.of(context).colorScheme.surface,
          surfaceTintColor: Theme.of(context).colorScheme.surface,
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            ExpressMotionEntrance(
              duration: ExpressMotion.emphasis,
              child: _focusedContent(),
            ),
          ],
        ),
        bottomNavigationBar: _focusedFooter(),
      );
    }

    final flowSteps = _flowSteps;
    final safeStep = step.clamp(0, flowSteps.length - 1).toInt();
    final isReviewStep = flowSteps[safeStep] == 'review';

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          widget.editExisting ? 'Vehículo y documentos' : 'Registro de conductor',
        ),
        backgroundColor: Theme.of(context).colorScheme.surface,
        surfaceTintColor: Theme.of(context).colorScheme.surface,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                children: [
                  ExpressMotionEntrance(
                    duration: ExpressMotion.emphasis,
                    child: _statusCard(),
                  ),
                  const SizedBox(height: 12),
                  _flowMotionHeader(flowSteps, safeStep),
                  const SizedBox(height: 12),
                  ExpressMotionSwap(
                    alignment: Alignment.topCenter,
                    duration: ExpressMotion.emphasis,
                    incomingOffset: const Offset(.045, 0),
                    child: Stepper(
                      key: ValueKey(
                        'driver-step-' +
                            safeStep.toString() +
                            '-' +
                            flowSteps[safeStep],
                      ),
                      currentStep: safeStep,
                      onStepTapped: saving
                          ? null
                          : (value) => setState(() => step = value),
                      controlsBuilder: (_, __) => const SizedBox.shrink(),
                      physics: const NeverScrollableScrollPhysics(),
                      steps: [
                        for (var i = 0; i < flowSteps.length; i++)
                          _buildFlowStep(flowSteps[i], i),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  top: BorderSide(
                    color:
                        Theme.of(context).dividerColor.withValues(alpha: .55),
                  ),
                ),
              ),
              child: Row(
                children: [
                  if (safeStep > 0)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: saving ? null : _back,
                        icon: const Icon(Icons.arrow_back_rounded),
                        label: const Text('Atrás'),
                      ),
                    ),
                  if (safeStep > 0) const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed:
                          saving ? null : (isReviewStep ? _submit : _continue),
                      icon: ExpressMotionSwap(
                        duration: ExpressMotion.fast,
                        child: saving
                            ? const SizedBox.square(
                                key: ValueKey('driver-footer-saving'),
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(
                                isReviewStep
                                    ? Icons.send_rounded
                                    : Icons.arrow_forward_rounded,
                                key: ValueKey(
                                  isReviewStep
                                      ? 'driver-footer-send-icon'
                                      : 'driver-footer-next-icon',
                                ),
                              ),
                      ),
                      label: ExpressMotionSwap(
                        duration: ExpressMotion.fast,
                        child: Text(
                          isReviewStep
                              ? 'Enviar para aprobación'
                              : 'Continuar',
                          key: ValueKey(
                            isReviewStep
                                ? 'driver-footer-send-label'
                                : 'driver-footer-next-label',
                          ),
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        backgroundColor: const Color(0xFF0B57D0),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}


class DriverVehicleDocumentsPage extends StatefulWidget {
  final ExpressService service;
  final bool webReviewMode;

  const DriverVehicleDocumentsPage({
    super.key,
    required this.service,
    this.webReviewMode = false,
  });

  @override
  State<DriverVehicleDocumentsPage> createState() =>
      _DriverVehicleDocumentsPageState();
}

class _DriverVehicleDocumentsPageState
    extends State<DriverVehicleDocumentsPage> {
  late Future<Map<String, dynamic>> _future;
  late final DriverRegistrationStatusWatcher _statusWatcher;
  bool _returningToWebPortal = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _returnToPortalIfApproved(_future);
    _statusWatcher = DriverRegistrationStatusWatcher(
      userId: widget.service.userId,
      onChanged: _reload,
      // Document rows are intentionally absent from Realtime. Keep the shared
      // mobile review interval, and refresh the web review page every 5s.
      fallbackEvery: Duration(seconds: widget.webReviewMode ? 5 : 60),
    )..start();
  }

  @override
  void dispose() {
    _statusWatcher.dispose();
    super.dispose();
  }

  Map<String, dynamic> _asMap(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  List<Map<String, dynamic>> _asList(dynamic value) => value is List
      ? value
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList()
      : <Map<String, dynamic>>[];

  String _value(dynamic value) => value?.toString().trim() ?? '';

  Future<Map<String, dynamic>> _load() async {
    final state = _asMap(await supabase.rpc('my_driver_onboarding_state'));
    final profile = _asMap(state['profile']);
    final countryCode = _value(profile['country_code']);
    final zoneId = _value(profile['zone_id']);

    Map<String, dynamic> catalog = <String, dynamic>{};
    Map<String, dynamic> manualKyc = <String, dynamic>{};
    try {
      catalog = _asMap(
        await supabase.rpc(
          'driver_onboarding_catalog',
          params: {
            'p_country_code':
                countryCode.isEmpty ? null : countryCode.toUpperCase(),
            'p_zone_id': zoneId.isEmpty ? null : zoneId,
            'p_lat': null,
            'p_lng': null,
          },
        ),
      );
    } catch (_) {}
    try {
      manualKyc = _asMap(
        await supabase.rpc('driver_kyc_bolivia_review_state'),
      );
    } catch (_) {}

    List<Map<String, dynamic>> expiryNotices = const [];
    try {
      expiryNotices = _asList(await supabase.rpc('my_driver_expiration_notices'));
    } catch (_) {
      // Before the migration, the existing driver page must still work.
    }
    final profilePhotoPath = _value(profile['profile_photo_path']);
    return <String, dynamic>{
      'state': state,
      'catalog': catalog,
      'manual_kyc': manualKyc,
      'profile_photo_path': profilePhotoPath,
      'expiry_notices': expiryNotices,
    };
  }

  void _reload() {
    final next = _load();
    setState(() => _future = next);
    _returnToPortalIfApproved(next);
  }

  void _returnToPortalIfApproved(Future<Map<String, dynamic>> future) async {
    if (!widget.webReviewMode || _returningToWebPortal) return;
    try {
      final data = await future;
      final state = _asMap(data['state']);
      final profile = _asMap(state['profile']);
      if (_value(profile['approval_status']).toLowerCase() != 'approved' ||
          _returningToWebPortal) {
        return;
      }
      _returningToWebPortal = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
    } catch (_) {
      // Keep the checklist visible if a status refresh fails temporarily.
    }
  }

  Future<void> _openSection(
    String section, {
    int step = 0,
    String? requirementId,
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DriverSetupPage(
          service: widget.service,
          editExisting: true,
          webRegistrationMode: widget.webReviewMode,
          initialStep: step,
          focusSection: section,
          focusRequirementId: requirementId,
        ),
      ),
    );
    if (mounted) _reload();
  }

  bool _isIdentityRequirement(Map<String, dynamic> requirement) {
    final code = _value(requirement['code']).toLowerCase();
    final label = _value(requirement['label']).toLowerCase();
    // Persisted driver_documents have document_type, not catalog code/label.
    final type = _value(requirement['document_type']).toLowerCase();
    const identityTokens = <String>[
      'identity',
      'national_id',
      'id_card',
      'carnet',
      'cedula',
      'cédula',
      'documento de identidad',
    ];
    return identityTokens.any(
      (token) => code.contains(token) || label.contains(token) || type.contains(token),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Vehículo y documentos',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData &&
              snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded, size: 42),
                    const SizedBox(height: 10),
                    const Text(
                      'No pudimos cargar tus datos de conductor.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _reload,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            );
          }

          final data = snapshot.data ?? const <String, dynamic>{};
          final state = _asMap(data['state']);
          final profile = _asMap(state['profile']);
          final vehicle = _asMap(state['vehicle']);
          final catalog = _asMap(data['catalog']);
          final requirements = _asList(catalog['document_requirements']);
          final documents = _asList(state['documents']);
          final profilePhotoPath = _value(data['profile_photo_path']);
          final manualKyc = _asMap(data['manual_kyc']);
          final expiryNotices = _asList(data['expiry_notices']);
          final reviewParts = _asMap(manualKyc['review_parts']);
          final manualDocument = documents.where((row) =>
              _isIdentityRequirement(row) &&
              _value(row['verification_method']).toLowerCase() == 'manual'
            ).toList();
          final manualStatus = manualDocument.isEmpty
              ? 'not_uploaded'
              : _value(manualDocument.first['status']).toLowerCase();

          String partStatus(String slot) =>
              _value(_asMap(reviewParts[slot])['status']).toLowerCase();

          // La foto de perfil y la fotografía facial son la misma foto: un
          // solo estado.
          final faceState = manualDocument.isEmpty
              ? DriverDocState.missing
              : driverFaceReviewState(
                  selfieStatus: partStatus('selfie').isEmpty
                      ? 'pending'
                      : partStatus('selfie'),
                  profilePart: reviewParts['profile'],
                  currentProfilePath: profilePhotoPath,
                );
          final frontState = partStatus('front');
          final backState = partStatus('back');
          final identityRejected = <String>[
            if (frontState == 'rejected') 'frente',
            if (backState == 'rejected') 'reverso',
            if (faceState == DriverDocState.rejected) 'foto de perfil',
          ];
          final identityVerified = manualStatus == 'verified' &&
              (reviewParts.isEmpty ||
                  (frontState == 'approved' &&
                      backState == 'approved' &&
                      faceState == DriverDocState.approved));
          final identityState = manualDocument.isEmpty
              ? DriverDocState.missing
              : identityRejected.isNotEmpty
                  ? DriverDocState.rejected
                  : identityVerified
                      ? DriverDocState.approved
                      : DriverDocState.pending;
          final identityStatus = identityState == DriverDocState.missing
              ? 'Falta enviar documentos'
              : identityState == DriverDocState.rejected
                  ? 'Rechazado: ${identityRejected.join(', ')}'
                  : identityState == DriverDocState.approved
                      ? 'Identidad aprobada'
                      : 'En revisión';

          final vehicleBrand = _value(vehicle['brand']);
          final vehicleModel = _value(vehicle['model']);
          final vehiclePlate = _value(vehicle['plate']);
          final vehicleColor = _value(vehicle['color']);
          final vehicleYear = _value(vehicle['year']);
          final hasVehicle = vehicleBrand.isNotEmpty ||
              vehicleModel.isNotEmpty ||
              vehiclePlate.isNotEmpty;
          final vehicleComplete = vehicleBrand.isNotEmpty &&
              vehicleModel.isNotEmpty &&
              vehiclePlate.isNotEmpty;
          final vehicleDescription = hasVehicle
              ? <String>[
                  [vehicleBrand, vehicleModel]
                      .where((e) => e.isNotEmpty)
                      .join(' '),
                  if (vehiclePlate.isNotEmpty) 'Placa $vehiclePlate',
                  if (vehicleColor.isNotEmpty) vehicleColor,
                  if (vehicleYear.isNotEmpty) vehicleYear,
                ].where((e) => e.isNotEmpty).join(' · ')
              : 'No tenemos datos de tu vehículo. Rellénalo ahora.';

          final zoneRequirements = requirements
              .where((row) => !_isIdentityRequirement(row))
              .toList();
          final documentsByRequirement = <String, Map<String, dynamic>>{
            for (final row in documents)
              if (_value(row['requirement_id']).isNotEmpty)
                _value(row['requirement_id']): row,
          };

          final zoneLabel = [
            _value(profile['city']),
            _value(profile['country_code']).toUpperCase(),
          ].where((e) => e.isNotEmpty).join(' · ');

          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 30),
              children: [
                Text(
                  'Tus datos de conductor',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  zoneLabel.isEmpty
                      ? 'Aquí puedes revisar lo que ya está registrado y completar solo lo que falta.'
                      : '$zoneLabel · Revisa lo registrado y completa solo lo que falta.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                for (final notice in expiryNotices) ...[
                  _HintCard(
                    icon: notice['expired'] == true
                        ? Icons.error_outline_rounded
                        : Icons.event_busy_outlined,
                    title: notice['expired'] == true
                        ? 'Documento vencido'
                        : 'Tu documento se vencerá pronto',
                    text: _value(notice['label']) +
                        (notice['expired'] == true
                          ? ': actualízalo para volver a recibir viajes.'
                          : ': faltan ${notice['days_left']} días. Puedes renovarlo en esta pantalla.'),
                  ),
                  const SizedBox(height: 10),
                ],
                if (_value(profile['approval_status']).toLowerCase() == 'pending' &&
                    _value(profile['onboarding_completed_at']).isNotEmpty) ...[
                  const _HintCard(
                    icon: Icons.hourglass_top_rounded,
                    title: 'Tus documentos siguen en revisión',
                    text: 'Puedes consultar el estado de cada documento aquí. '
                        'Express te avisará si alguno necesita corrección.',
                  ),
                  const SizedBox(height: 12),
                ],
                DriverSummaryCard(
                  icon: Icons.public_rounded,
                  title: 'País y zona',
                  subtitle: zoneLabel.isEmpty
                      ? 'Selecciona el país y la zona donde trabajarás como conductor.'
                      : 'Actualmente: ' + zoneLabel + '.',
                  status:
                      _value(profile['approval_status']).toLowerCase() == 'pending'
                          ? 'Los cambios de zona requieren revisión'
                          : 'Zona registrada',
                  statusColor: Theme.of(context).colorScheme.primary,
                  actionLabel: 'Cambiar',
                  onTap: () => _openSection('location', step: 0),
                ),
                DriverSummaryCard(
                  key: const ValueKey('identity-card'),
                  icon: Icons.badge_outlined,
                  title: 'Documento de identidad',
                  subtitle: 'Frente, reverso y foto de perfil.',
                  status: identityStatus,
                  statusColor: driverDocStateColor(identityState),
                  actionLabel: driverDocActionLabel(identityState),
                  onTap: () => _openSection('identity', step: 1),
                ),
                DriverSummaryCard(
                  icon: Icons.directions_car_outlined,
                  title: 'Datos del vehículo',
                  subtitle: vehicleDescription,
                  status: vehicleComplete
                      ? 'Vehículo registrado'
                      : hasVehicle
                          ? 'Faltan datos del vehículo'
                          : 'Sin vehículo registrado',
                  statusColor: vehicleComplete
                      ? const Color(0xFF067647)
                      : Theme.of(context).colorScheme.primary,
                  actionLabel: hasVehicle ? 'Editar' : 'Rellenar ahora',
                  onTap: () => _openSection('vehicle', step: 2),
                ),
                DriverZoneDocumentCards(
                  requirements: zoneRequirements,
                  documentsByRequirement: documentsByRequirement,
                  onOpen: (requirement) => _openSection(
                    'documents',
                    step: 3,
                    requirementId: _value(requirement['id']),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DocumentDraft {
  final String requirementId;
  final TextEditingController number = TextEditingController();
  String? frontPath;
  String? backPath;
  String? selfiePath;
  String status = 'not_started';
  String rejectionReason = '';
  Map<String, dynamic> reviewParts = <String, dynamic>{};
  bool dirty = false;
  bool renewalRequested = false;
  String? originalFrontPath;
  String? originalBackPath;
  String? originalSelfiePath;
  // Misma imagen de la foto de perfil, subida a la carpeta de perfil.
  String? profileMirrorPath;
  DateTime? expiryDate;

  // Una foto cargada no equivale a una foto aprobada.
  String slotStatus(String slot) {
    final path = switch (slot) {
      'front' => frontPath,
      'back' => backPath,
      'selfie' => selfiePath,
      _ => null,
    };
    if (path == null || path.isEmpty) return 'missing';
    final raw = reviewParts[slot];
    if (raw is Map) {
      final reviewedPath = raw['path']?.toString();
      if (reviewedPath == path) {
        final state = raw['status']?.toString().toLowerCase();
        if (state == 'approved' || state == 'rejected' || state == 'pending') {
          return state!;
        }
      }
      // Al reemplazar una foto rechazada, el nuevo archivo espera guardado.
      return 'ready';
    }
    if (approved) return 'approved';
    if (rejected) return 'rejected';
    if (pending) return 'pending';
    return 'ready';
  }

  bool get approved => status == 'verified' || status == 'approved';
  bool get rejected => status == 'rejected';
  bool get pending => status == 'pending';

  _DocumentDraft(this.requirementId);

  void dispose() => number.dispose();
}

class _HintCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

  const _HintCard({
    required this.icon,
    required this.title,
    required this.text,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: dark
            ? scheme.primary.withValues(alpha: .12)
            : const Color(0xFFEAF2FF),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
                const SizedBox(height: 3),
                Text(
                  text,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
                if (action != null) ...[
                  const SizedBox(height: 4),
                  action!,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UploadTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool complete;
  final VoidCallback? onTap;

  const _UploadTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.complete,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: complete
          ? (dark
              ? const Color(0xFF067647).withValues(alpha: .14)
              : const Color(0xFFECFDF3))
          : scheme.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: complete
                  ? const Color(0xFF067647).withValues(alpha: .45)
                  : Theme.of(context).dividerColor.withValues(alpha: .55),
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: complete
                    ? const Color(0xFF067647).withValues(alpha: .16)
                    : scheme.primary.withValues(alpha: .12),
                child: Icon(
                  complete ? Icons.check_rounded : icon,
                  color: complete ? const Color(0xFF067647) : scheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  final IconData icon;
  final String text;

  const _InfoLine({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      children: [
        Icon(icon, size: 18, color: muted),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(color: muted))),
      ],
    );
  }
}

class _ReviewRow extends StatelessWidget {
  final String label;
  final String value;

  const _ReviewRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).dividerColor.withValues(alpha: .55),
          ),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 105,
            child: Text(
              label,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}
