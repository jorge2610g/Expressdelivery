import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'design/express_skeleton.dart';
import 'friendly_app_error.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'document_review_service.dart';
import 'driver_document_preview.dart';
import 'driver_guided_capture.dart';
import 'design/passenger_palette.dart';
import 'driver_document_cards.dart';
import 'driver_documents_view.dart';
import 'socure_verification_page.dart';
import 'driver_photo_check.dart';
import 'driver_photo_reupload_banner.dart';
import 'driver_notice_sheet.dart';
import 'driver_photo_verification.dart';
import 'driver_page_kit.dart';
import 'driver_photo_upload.dart';
import 'driver_registration_kit.dart';
import 'driver_registration_status_watcher.dart';
import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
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

  /// «Antes de empezar» ya visto.
  late bool _started = widget.editExisting || widget.initialStep > 0;

  /// Se llegó con «Editar» desde Revisión: al guardar vuelve ahí.
  bool _editing = false;
  bool _confirmed = false;

  /// Registro enviado: lo que respondió el servidor.
  bool _sent = false;
  dynamic _sentResult;

  /// Selfie que Socure aprobó: cambiar la foto de perfil no la reemplaza.
  String? _socureSelfie;
  bool loading = true;
  bool saving = false;
  bool detecting = false;
  String approval = 'pending';
  bool registrationAllowed = false;
  String? availabilityMessage;
  double? detectedLatitude;
  double? detectedLongitude;
  bool manualLocationSelected = false;

  bool get _vehicleStepEnabled => services.any((service) {
        final type = _text(service['vehicle_type']).toLowerCase();
        return type.isNotEmpty && type != 'none';
      });

  /// El carné va en Perfil; aquí solo lo demás que pide la ciudad.
  List<Map<String, dynamic>> get _extraRequirements =>
      requirements.where((row) => !_identityRequirement(row)).toList();

  Map<String, dynamic>? get _identity {
    for (final row in requirements) {
      if (_identityRequirement(row)) return _effectiveRequirement(row);
    }
    return null;
  }

  bool get _documentsStepEnabled => _extraRequirements.isNotEmpty;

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

  /// La foto de perfil que ya tiene guardada: solo se envía si se tomó otra.
  String? _savedProfilePhoto;
  bool get _newProfilePhoto =>
      profilePhotoPath?.isNotEmpty == true &&
      profilePhotoPath != _savedProfilePhoto;

  /// Pidieron otra foto de perfil: la guardada no vale.
  DriverPhotoRequest? _photoRequest;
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

  /// Con Socure delante, el botón de guardar fotos no se muestra.
  bool _manualIdentityShown = false;

  /// Chile con Socure: mientras no verifique, los campos del carné no se muestran.
  bool get _identityHidden =>
      countryCode?.toUpperCase() == 'CL' &&
      approval != 'approved' &&
      !_manualIdentityShown;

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
      _savedProfilePhoto = profilePhotoPath;
      if (widget.editExisting && widget.focusSection == 'profile') {
        _photoRequest = (await fetchDriverPhotoRequests())
            .where((photo) => photo.kind == 'profile')
            .firstOrNull;
      }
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
        draft.originalNumber = draft.number.text.trim();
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
      if (!widget.editExisting) await _recoverIdentityPhotos();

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
    final options = driverServiceOptions(services);
    if (selectedServices.isEmpty && options.length == 1) {
      selectedServices.add(options.first.key);
    }
    if (!_focusedEdit) _syncVehicleType();
  }

  /// En el registro el servicio elegido ya dice qué vehículo es.
  void _syncVehicleType() {
    final types = {
      for (final option in driverServiceOptions(services))
        if (option.selectedIn(selectedServices) &&
            option.vehicleType.isNotEmpty &&
            option.vehicleType != 'none')
          option.vehicleType,
    };
    if (types.length == 1) vehicleType = types.first;
  }

  void _toggleOption(DriverServiceOption option) {
    setState(() {
      if (option.selectedIn(selectedServices)) {
        selectedServices.removeAll(option.keys);
      } else {
        // Un solo tipo de vehículo a la vez.
        for (final other in driverServiceOptions(services)) {
          if (other.vehicleType != option.vehicleType) {
            selectedServices.removeAll(other.keys);
          }
        }
        selectedServices.add(option.key);
      }
      _syncVehicleType();
    });
    _persistDraftSoon();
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
    final checked = _checkedPhoto;
    // La foto de la cara ya se subió para revisarla: no se sube otra vez.
    final ready = checked != null &&
            identical(checked.$1, image) &&
            checked.$2.startsWith('${widget.service.userId}/$folder/$slot-')
        ? checked.$2
        : null;
    if (ready != null) _checkedPhoto = null;
    return _uploads.run<String?>(() async {
      final format = driverPhotoFormat(image.name);
      final stamp = DateTime.now().millisecondsSinceEpoch.toString();
      final path = ready ??
          '${widget.service.userId}/$folder/$slot-$stamp.${format.ext}';
      final storage = supabase.storage.from('driver-onboarding');
      final options = FileOptions(
        upsert: true,
        contentType: format.contentType,
        cacheControl: '3600',
      );

      // Los bytes (ya reducidos) viven solo dentro de este bloque.
      if (ready == null) {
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
      if (!widget.editExisting)
        'vehicle': <String, dynamic>{
          'brand': brand.text.trim(),
          'model': model.text.trim(),
          'color': color.text.trim(),
          'plate': plate.text.trim(),
          'year': year.text.trim(),
          'photos': vehiclePhotoPaths.toList(),
          'services': selectedServices.toList(),
        },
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
    final vehicle = saved['vehicle'];
    if (widget.editExisting || vehicle is! Map) return;
    for (final (field, key) in [
      (brand, 'brand'),
      (model, 'model'),
      (color, 'color'),
      (plate, 'plate'),
      (year, 'year'),
    ]) {
      if (field.text.trim().isEmpty) field.text = _text(vehicle[key]);
    }
    if (vehiclePhotoPaths.isEmpty && vehicle['photos'] is List) {
      vehiclePhotoPaths.addAll((vehicle['photos'] as List).cast<String>().take(4));
    }
    if (selectedServices.isEmpty && vehicle['services'] is List) {
      selectedServices.addAll((vehicle['services'] as List).cast<String>());
      _syncServiceSelection();
    }
  }

  /// Un intento interrumpido pudo dejar subidos el frente y el reverso de este conductor.
  /// La foto de la cara no se recupera: pudo quedar rechazada.
  Future<void> _recoverIdentityPhotos() async {
    final id = _text(_identity?['id']);
    final draft = _documents[id];
    if (draft == null ||
        draft.status != 'not_started' ||
        (draft.frontPath != null && draft.backPath != null)) {
      return;
    }
    try {
      final prefix = '${widget.service.userId}/documents/$id';
      final staged = await supabase.storage.from('driver-onboarding').list(
          path: prefix, searchOptions: const SearchOptions(limit: 100));
      String? latest(String slot) {
        final names = staged
            .map((photo) => photo.name)
            .where((name) =>
                name.startsWith('$slot-') && isDriverDocumentImagePath(name))
            .toList()
          ..sort();
        return names.isEmpty ? null : '$prefix/${names.last}';
      }

      draft.frontPath ??= latest('front');
      draft.backPath ??= latest('back');
      if (draft.frontPath != null || draft.backPath != null) draft.dirty = true;
    } catch (_) {
      // Sin conexión se toman de nuevo.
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

  // Los documentos y la foto de perfil se toman en el momento con la cámara; no se sube desde la galería.
  Future<ImageSource?> _sourceSheet(String title) async => ImageSource.camera;

  /// Foto de la cara ya subida y revisada, con su ruta.
  (XFile, String)? _checkedPhoto;

  /// La selfie de Socure no sirvió como foto de perfil: por qué se pide otra.
  String? _profilePhotoProblem;

  /// Sube la foto de la cara y pregunta si está bien sacada.
  Future<DriverPhotoVerdict> _checkFacePhoto(
      XFile photo, String folder, String slot) async {
    final path = await _uploadPicked(photo, folder: folder, slot: slot);
    if (path == null) return const DriverPhotoVerdict.accepted();
    final verdict = await checkDriverPhoto(path);
    if (verdict.accepted) _checkedPhoto = (photo, path);
    return verdict;
  }

  /// Registro nuevo: la selfie de Socure queda como foto de perfil solo si
  /// está bien sacada; si no, se pide esa foto aparte.
  Future<void> _checkSocureSelfie(String path) async {
    final verdict = await checkDriverPhoto(path);
    if (!mounted || verdict.accepted || profilePhotoPath != path) return;
    setState(() {
      profilePhotoPath = null;
      _profilePhotoProblem = verdict.message;
    });
    _flushDraft();
  }

  /// Registro: una sola foto, la del carné y la de perfil. Si la selfie vino de Socure, se
  /// conserva para comparar y aquí solo cambia la de perfil.
  Future<void> _pickFacePhoto() async {
    final identity = _identity;
    final id = _text(identity?['id']);
    final draft = _documents[id];
    if (identity == null || draft == null || _socureSelfie != null) {
      return _pickProfilePhoto();
    }
    final photo = await _guidedCapture(identity, 'selfie', draft);
    if (photo == null) return;
    setState(() => saving = true);
    try {
      final path =
          await _uploadPicked(photo, folder: 'documents/$id', slot: 'selfie');
      if (path == null || !mounted) return;
      setState(() {
        draft.selfiePath = path;
        draft.dirty = true;
        profilePhotoPath = path;
        _profilePhotoProblem = null;
      });
      _flushDraft();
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

  Future<void> _pickProfilePhoto() async {
    // La foto se toma con la captura guiada (cámara con marco y revisión), en
    // la web y en la app.
    final guidedPhoto = await _guidedCaptureFor(
      slot: 'profile',
      folder: 'profile',
      label: 'Foto de perfil',
      identity: true,
      hasBack: false,
      hasPhoto: _photoRequest == null && profilePhotoPath?.isNotEmpty == true,
    );
    if (guidedPhoto == null) return;
    setState(() => saving = true);
    try {
      final path =
          await _uploadPicked(guidedPhoto, folder: 'profile', slot: 'profile');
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
    // Si se la pidieron, se envía sola: no hay que tocar «Guardar».
    if (mounted && _photoRequest != null && _newProfilePhoto) {
      await _saveFocusedProfilePhoto();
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
      if (path != null && mounted) {
        setState(() => vehiclePhotoPaths.add(path));
        _persistDraftSoon();
      }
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
      folder: 'documents/${requirement['id']}',
      label: _text(requirement['label'], 'Documento'),
      identity: _identityRequirement(requirement),
      hasBack: requirement['require_back'] == true,
      hasPhoto: path != null && path.isNotEmpty,
    );
  }

  Future<XFile?> _guidedCaptureFor({
    required String slot,
    required String folder,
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
      check: kind == DriverCaptureKind.face && identity
          ? (photo) => _checkFacePhoto(photo, folder, slot)
          : null,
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

    // La foto se toma con la captura guiada (cámara con marco y revisión), en
    // la web y en la app.
    final guidedPhoto = await _guidedCapture(requirement, slot, draft);
    if (guidedPhoto == null) return;

    setState(() => saving = true);
    try {
      String? mirror;
      final path = await _uploadPicked(
        guidedPhoto,
        folder: 'documents/$id',
        slot: slot,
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

  /// Lo primero que falta en un documento, o `null` si está completo.
  String? _requirementMessage(Map<String, dynamic> requirement) {
    final id = requirement['id']?.toString();
    if (id == null) return null;
    final draft = _documents[id] ?? _DocumentDraft(id);
    final label = _text(requirement['label'], 'Documento');
    if (requirement['require_number'] == true &&
        draft.number.text.trim().isEmpty) {
      return 'Completa el número de $label.';
    }
    if (requirement['require_front'] == true &&
        draft.frontPath?.isNotEmpty != true) {
      return 'Sube el frente de $label.';
    }
    if (requirement['require_back'] == true &&
        draft.backPath?.isNotEmpty != true) {
      return 'Sube el reverso de $label.';
    }
    if (requirement['require_selfie'] == true &&
        draft.selfiePath?.isNotEmpty != true) {
      return _identityRequirement(requirement)
          ? 'Carga tu foto de perfil.'
          : 'Toma la selfie solicitada para $label.';
    }
    final expiry = draft.expiryDate;
    if (expiry == null) {
      return _needsExpiry(requirement) && !draft.approved
          ? 'Indica el vencimiento de $label.'
          : null;
    }
    final now = DateTime.now();
    return DateTime(expiry.year, expiry.month, expiry.day)
            .isBefore(DateTime(now.year, now.month, now.day))
        ? 'El documento $label está vencido.'
        : null;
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
      final identity = _identity;
      message = identity == null ? null : _requirementMessage(identity);
      if (message != null && _identityHidden) {
        message = 'Primero verifica tu identidad.';
      }
      if (message == null && profilePhotoPath?.isNotEmpty != true) {
        message = 'Carga tu foto de perfil.';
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
      } else if (year.text.trim().isNotEmpty &&
          !RegExp(r'^\d{4}$').hasMatch(year.text.trim())) {
        message = 'El año del vehículo no es válido.';
      } else if (vehiclePhotoPaths.isEmpty) {
        message = 'Sube al menos una foto del vehículo.';
      }
    } else if (flowStep == 'documents' && _documentsStepEnabled) {
      for (final requirement in _extraRequirements) {
        if (requirement['required'] != true) continue;
        message = _requirementMessage(requirement);
        if (message != null) break;
      }
    }

    if (message != null && showMessage) _snack(message);
    return message == null;
  }

  void _next() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!_started) return setState(() => _started = true);
    final flow = _flowSteps;
    final current = step.clamp(0, flow.length - 1).toInt();
    if (flow[current] == 'review') {
      unawaited(_submit());
      return;
    }
    if (!_flowStepValid(flow[current])) return;
    _flushDraft();
    setState(() {
      step = _editing ? flow.length - 1 : current + 1;
      _editing = false;
    });
  }

  bool get _canLeave => !_sent && (!_started || (step == 0 && widget.editExisting));

  void _back() {
    if (saving) return;
    if (_sent) return Navigator.of(context).pop(_sentResult);
    if (_canLeave) return Navigator.of(context).pop();
    setState(() {
      if (_editing) {
        _editing = false;
        step = _flowSteps.length - 1;
      } else if (step > 0) {
        step = step.clamp(0, _flowSteps.length - 1).toInt() - 1;
      } else {
        _started = false;
      }
    });
  }

  void _edit(String flowStep) {
    final index = _flowSteps.indexOf(flowStep);
    if (index < 0) return;
    setState(() {
      step = index;
      _editing = true;
    });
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
      _edit('location');
      return;
    }
    final flow = _flowSteps;
    for (var i = 0; i < flow.length; i++) {
      final flowStep = flow[i];
      if (flowStep == 'review') continue;
      if (!_flowStepValid(flowStep)) {
        _edit(flowStep);
        return;
      }
    }
    if (!_confirmed) {
      _snack('Confirma que la información es correcta.');
      return;
    }

    final vehicleYear = int.tryParse(year.text.trim());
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
      setState(() {
        approval = 'pending';
        _sent = true;
        _sentResult = result;
      });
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

  Widget _locationStep() {
    final options = driverServiceOptions(services);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DriverStepTitle(
          '¿Dónde vas a conducir?',
          widget.webRegistrationMode
              ? 'Buscamos tu ciudad con el GPS, solo para este registro. Si no es la correcta, cámbiala.'
              : 'Buscamos tu ciudad con el GPS. Si no es la correcta, cámbiala.',
        ),
        DropdownButtonFormField<String>(
          key: ValueKey('driver-country-$countryCode'),
          value: countryCode,
          isExpanded: true,
          decoration: _field('País', Icons.public_rounded),
          items: [
            for (final row in countries)
              DropdownMenuItem<String>(
                value: row['code']?.toString(),
                child: Text(row['name']?.toString() ?? row['code'].toString()),
              ),
          ],
          onChanged: saving ? null : _selectCountry,
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          key: ValueKey('driver-zone-$zoneId'),
          value: zoneId,
          isExpanded: true,
          decoration: _field('Ciudad', Icons.location_city_rounded),
          hint: const Text('Elige tu ciudad'),
          items: [
            for (final row in zones)
              DropdownMenuItem<String>(
                value: row['id']?.toString(),
                child: Text(row['city']?.toString() ?? row['name'].toString()),
              ),
          ],
          onChanged: countryCode == null || saving ? null : _selectZone,
        ),
        TextButton.icon(
          onPressed: detecting || saving ? null : () => _detectLocation(),
          style: TextButton.styleFrom(
              foregroundColor: PassengerPalette.accent(context)),
          icon: detecting
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.my_location_rounded, size: 18),
          label: Text(detecting ? 'Detectando…' : 'Detectar de nuevo'),
        ),
        if (!widget.editExisting && zoneId != null && !registrationAllowed)
          _HintCard(
            icon: Icons.location_off_rounded,
            title: 'Zona todavía no disponible',
            text: availabilityMessage ??
                'Express todavía no está disponible para conductores en esta zona.',
          ),
        const DriverStepHeading('¿Qué servicios quieres ofrecer?'),
        if (options.isEmpty)
          Text(
            zoneId == null
                ? 'Selecciona una ciudad para ver sus servicios.'
                : 'No hay servicios de conductor activos en esta ciudad.',
            style: TextStyle(color: PassengerPalette.muted(context)),
          ),
        for (final option in options)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: DriverOptionCard(
              key: ValueKey('driver-service-${option.key}'),
              option: option,
              selected: option.selectedIn(selectedServices),
              onTap: saving ? null : () => _toggleOption(option),
            ),
          ),
      ],
    );
  }

  InputDecoration _field(String label, IconData icon) =>
      driverFieldDecoration(context, label).copyWith(
        prefixIcon: Icon(icon, color: PassengerPalette.accent(context)),
      );

  /// En Chile, sin aprobar y con la función activa, primero va Socure y las fotos a mano quedan de respaldo.
  Widget _withSocure(Widget manual, {bool showManual = false}) =>
      countryCode?.toUpperCase() == 'CL' && approval != 'approved'
          ? SocureVerificationEntry(
              zoneId: zoneId,
              manual: manual,
              showManual: showManual,
              onPhotos: _useSocurePhotos,
              onManual: (shown) {
                if (mounted && shown != _manualIdentityShown) {
                  setState(() => _manualIdentityShown = shown);
                }
              },
            )
          : manual;

  /// El RUT que leyó Socure ya está guardado: se muestra sin que lo escriba otra vez.
  Future<void> _fillSocureNumber(String id, _DocumentDraft draft) async {
    if (draft.number.text.trim().isNotEmpty) return;
    try {
      final state = _map(await supabase.rpc('my_driver_onboarding_state'));
      for (final row in _list(state['documents'])) {
        if (row['requirement_id']?.toString() != id) continue;
        final number = _text(row['document_number']);
        if (!mounted || number.isEmpty || draft.number.text.trim().isNotEmpty) {
          return;
        }
        setState(() => draft.number.text = number);
      }
    } catch (_) {
      // Lo escribe el conductor.
    }
  }

  /// Las fotos que tomó en Socure quedan como si las hubiera subido: solo falta revisar el RUT y guardar.
  void _useSocurePhotos(SocurePhotos photos, bool accepted) {
    final identity = requirements.where(_identityRequirement).toList();
    final id = identity.isEmpty ? '' : _text(identity.first['id']);
    if (!mounted || id.isEmpty) return;
    final draft = _documents.putIfAbsent(id, () => _DocumentDraft(id));
    _socureSelfie = accepted ? photos.selfie : null;
    unawaited(_fillSocureNumber(id, draft));
    if (draft.approved || draft.frontPath == photos.front) return;
    setState(() {
      draft.frontPath = photos.front;
      draft.backPath = photos.back;
      draft.selfiePath = photos.selfie;
      final expires = photos.expiresOn;
      if (expires != null && expires.isAfter(DateTime.now())) draft.expiryDate = expires;
      draft.dirty = true;
      if (profilePhotoPath?.isNotEmpty != true && _profilePhotoProblem == null) {
        profilePhotoPath = photos.selfie;
        _checkSocureSelfie(photos.selfie);
      }
    });
    _persistDraftSoon();
  }

  Widget _profileStep() {
    final identity = _identity;
    final id = _text(identity?['id']);
    final draft = id.isEmpty ? null : _documents[id];
    // La misma foto sirve para el carné y para el perfil: faltando una, falta la foto.
    final done = profilePhotoPath?.isNotEmpty == true &&
        (draft == null || draft.selfiePath?.isNotEmpty == true);
    final state = identity == null || draft == null
        ? ''
        : _slotState(identity, draft, 'selfie');
    final rejected = done && state == 'rejected' && _socureSelfie == null;
    final face = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const DriverStepHeading(
          'Tu foto de perfil',
          text:
              'Es una sola foto: con ella verificamos que eres tú y es la que ven los pasajeros.',
        ),
        DriverPhotoTile(
          key: const ValueKey('driver-photo-selfie'),
          label: 'Foto de perfil',
          icon: Icons.face_rounded,
          path: done ? profilePhotoPath : null,
          problem: rejected
              ? _text(_slotReason(identity!, draft!, 'selfie'),
                  'Rechazada. Toma otra foto.')
              : done
                  ? null
                  : _profilePhotoProblem,
          onTap: saving ||
                  (done &&
                      _socureSelfie == null &&
                      draft != null &&
                      _slotReplaceBlocked(draft, state))
              ? null
              : _pickFacePhoto,
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DriverStepTitle(
          'Confirma quién eres',
          _identityHidden
              ? 'Verifica tu carnet y tu cara para continuar.'
              : 'Carga tu documento por los dos lados y tu foto de perfil.',
        ),
        _withSocure(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (identity != null && draft != null)
                _registrationDocument(identity, draft),
              face,
            ],
          ),
        ),
      ],
    );
  }

  /// Un documento del registro: número, fotos y vencimiento.
  Widget _registrationDocument(
      Map<String, dynamic> requirement, _DocumentDraft draft) {
    final identity = _identityRequirement(requirement);
    final optional = requirement['required'] != true && !identity;
    final description = _text(requirement['description']);
    final locked = draft.approved;
    final needsExpiry = _needsExpiry(requirement);
    final expiry = draft.expiryDate;
    final tiles = [
      for (final spec in _slotSpecs(requirement))
        if (!identity || spec.$1 != 'selfie')
          _registrationTile(requirement, draft, spec.$1, spec.$2, spec.$3),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DriverStepHeading(
          '${_text(requirement['label'], 'Documento')}${optional ? ' (opcional)' : ''}',
          text: locked
              ? 'Ya fue aprobado. No necesitas volver a cargarlo.'
              : identity || description.isEmpty
                  ? null
                  : description,
        ),
        if (documentReviewEnabled) ...[
          const _InfoLine(
            key: Key('document-review-consent'),
            icon: Icons.info_outline,
            text: documentReviewConsentText,
          ),
          const SizedBox(height: 10),
        ],
        if (requirement['require_number'] == true) ...[
          TextField(
            controller: draft.number,
            readOnly: locked || saving,
            decoration: _field(
                driverDocNumberLabel(_text(requirement['code']), countryCode),
                Icons.badge_rounded),
            onChanged: (_) {
              draft.dirty = true;
              _persistDraftSoon();
            },
          ),
          const SizedBox(height: 10),
        ],
        for (var i = 0; i < tiles.length; i += 2) ...[
          DriverPair(tiles[i], i + 1 < tiles.length ? tiles[i + 1] : null),
          const SizedBox(height: 10),
        ],
        InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: saving || locked ? null : () => _chooseDocumentExpiry(draft),
          child: InputDecorator(
            decoration: _field(
                needsExpiry ? 'Vencimiento' : 'Vencimiento (opcional)',
                Icons.event_rounded),
            child: Text(
              expiry == null
                  ? 'Elige la fecha'
                  : '${expiry.day.toString().padLeft(2, '0')}/'
                      '${expiry.month.toString().padLeft(2, '0')}/${expiry.year}',
            ),
          ),
        ),
      ],
    );
  }

  Widget _registrationTile(Map<String, dynamic> requirement,
      _DocumentDraft draft, String slot, String label, IconData icon) {
    final state = _slotState(requirement, draft, slot);
    final reason = _slotReason(requirement, draft, slot);
    return DriverPhotoTile(
      key: ValueKey('driver-photo-$slot'),
      label: label,
      icon: icon,
      path: _shownSlotPath(requirement, draft, slot),
      status: switch (state) {
        'approved' => 'Aprobado',
        'pending' => 'En revisión',
        _ => null,
      },
      problem: state == 'rejected'
          ? (reason.isEmpty ? 'Rechazada. Toma otra foto.' : reason)
          : null,
      onTap: _slotReplaceBlocked(draft, state)
          ? null
          : () => _pickDocument(requirement, slot),
    );
  }

  Widget _registrationDocumentsStep() {
    final identity = _identity;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const DriverStepTitle('Tus documentos', 'Los que pide tu ciudad.'),
        if (identity != null)
          DriverSheetCard(children: [
            DriverRow(
              icon: Icons.check_circle_rounded,
              tone: DriverTone.ok,
              title: _text(identity['label'], 'Documento de identidad'),
              value: 'Ya la cargaste',
            ),
          ]),
        for (final requirement in _extraRequirements)
          _registrationDocument(
            requirement,
            _documents.putIfAbsent(_text(requirement['id']),
                () => _DocumentDraft(_text(requirement['id']))),
          ),
      ],
    );
  }

  Widget _focusedIdentityStep() {
    final targets = _focusedTargets();
    if (targets.isEmpty) return _focusedDocumentsStep();
    // Socure ya se ofreció antes de abrir este formulario (`openDriverIdentity`).
    return _withSocure(_documentsStep(targets), showManual: true);
  }

  // Profile photographs have their own upload and save flow. They must not
  // reopen the three-step identity/carnet capture.
  Widget _focusedProfilePhotoStep() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DriverPhotoTile(
            label: 'Foto de perfil',
            icon: Icons.face_rounded,
            path: _photoRequest == null || _newProfilePhoto
                ? profilePhotoPath
                : null,
            problem: _photoRequest == null || _newProfilePhoto
                ? null
                : _text(_photoRequest!.reason, 'Necesitamos otra foto.'),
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
    return _documentsStep(targets);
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
        _vehicleFields(),
      ],
    );
  }

  Widget _registrationVehicleStep() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const DriverStepTitle(
              'Tu vehículo', 'Con estos datos te reconocen los pasajeros.'),
          DriverSheetCard(children: [
            DriverRow(
              icon: _vehicleIcon(vehicleType),
              title: driverVehicleTypeLabel(vehicleType),
              value: _selectedServicesText,
            ),
          ]),
          const SizedBox(height: 12),
          _vehicleFields(),
        ],
      );

  String get _selectedServicesText => driverServiceOptions(services)
      .where((option) => option.selectedIn(selectedServices))
      .map((option) => option.title)
      .join(', ');

  /// Marca, modelo, placa, año, color y fotos: igual al registrarse y al editar.
  Widget _vehicleFields() {
    void changed([String? _]) => _persistDraftSoon();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DriverPair(
          DriverField(
              controller: brand,
              label: 'Marca',
              capitalization: TextCapitalization.words,
              onChanged: changed),
          DriverField(
              controller: model,
              label: 'Modelo',
              capitalization: TextCapitalization.words,
              onChanged: changed),
        ),
        const SizedBox(height: 10),
        DriverPair(
          DriverField(
              controller: plate,
              label: 'Placa',
              capitalization: TextCapitalization.characters,
              onChanged: changed),
          DriverField(
              controller: year,
              label: 'Año (opcional)',
              keyboardType: TextInputType.number,
              maxLength: 4,
              onChanged: changed),
        ),
        const DriverStepHeading('Color (opcional)'),
        DriverColorPicker(controller: color, onChanged: changed),
        const DriverStepHeading('Fotos del vehículo',
            text: 'Agrega al menos una foto. Puedes subir hasta 4.'),
        LayoutBuilder(
          builder: (context, box) => Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (var i = 0; i < vehiclePhotoPaths.length; i++)
                SizedBox(
                  width: (box.maxWidth - 10) / 2,
                  child: Stack(children: [
                    DriverDocumentThumbnail(
                      path: vehiclePhotoPaths[i],
                      emptyIcon: Icons.image_outlined,
                      size: (box.maxWidth - 10) / 2,
                    ),
                    Positioned(
                      right: 2,
                      top: 2,
                      child: IconButton.filled(
                        tooltip: 'Quitar foto ${i + 1}',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: PassengerPalette.ink,
                        ),
                        onPressed: saving
                            ? null
                            : () {
                                setState(() => vehiclePhotoPaths.removeAt(i));
                                _persistDraftSoon();
                              },
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                    ),
                  ]),
                ),
              if (vehiclePhotoPaths.length < 4)
                SizedBox(
                  width: vehiclePhotoPaths.isEmpty
                      ? box.maxWidth
                      : (box.maxWidth - 10) / 2,
                  child: DriverPhotoTile(
                    label: 'Agregar foto',
                    icon: Icons.add_a_photo_outlined,
                    path: null,
                    onTap: saving ? null : _addVehiclePhoto,
                  ),
                ),
            ],
          ),
        ),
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

  /// Foto que se muestra en la fila. «Foto de perfil» del carné es siempre la foto
  /// de perfil actual, no la selfie que quedó guardada de un registro anterior.
  String? _shownSlotPath(
      Map<String, dynamic> requirement, _DocumentDraft draft, String slot) {
    final path = _slotPath(draft, slot);
    if (slot != 'selfie' || !_identityRequirement(requirement)) return path;
    return driverFaceShownPath(
      selfiePath: path,
      savedSelfiePath: draft.originalSelfiePath,
      profilePath: profilePhotoPath,
    );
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
    final base = draft.numberFix(slot) ? 'pending' : draft.slotStatus(slot);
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
    if (draft.numberFix(slot)) return ''; // sale junto al número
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
        final path = _shownSlotPath(requirement, draft, spec.$1);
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

  Future<void> _openProfilePhoto() async {
    final saved = await Navigator.of(context).push<Object?>(MaterialPageRoute(
        builder: (_) => DriverSetupPage(
            service: widget.service,
            editExisting: true,
            focusSection: 'profile')));
    if (saved != null && mounted) Navigator.pop(context, saved);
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
    // Carnet aprobado y solo la foto de perfil rechazada: el carnet sigue
    // aprobado y la foto se cambia en su propia pantalla, que sí la guarda.
    final onlyPhoto = locked && identity && states['selfie'] == 'rejected';
    final anyRejected = states.entries
        .any((e) => e.value == 'rejected' && !(onlyPhoto && e.key == 'selfie'));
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
        (identity && !locked);
    final perSlotReason = reasons.values.any((r) => r.isNotEmpty);
    final slots = <DriverDocumentFormSlot>[
      for (final spec in specs)
        () {
          final path = _shownSlotPath(requirement, draft, spec.$1);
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
                : _slotReplaceBlocked(draft, state) &&
                        !(draft.numberFix(spec.$1) && !saving)
                    ? null
                    : onlyPhoto && spec.$1 == 'selfie'
                        ? _openProfilePhoto
                        : () => _pickDocument(requirement, spec.$1),
            onView: has
                ? () => _openDocumentPreview(source, id, spec.$1)
                : null,
          );
        }(),
    ];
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
      numberLabel: driverDocNumberLabel(_text(requirement['code']), countryCode),
      numberReadOnly: locked,
      numberError: draft.numberError,
      onNumberChanged: (_) {
        setState(() => draft.dirty = true);
        _persistDraftSoon();
      },
      showExpiry: showExpiry,
      expiry: draft.expiryDate,
      expiryRequired: _needsExpiry(requirement),
      onPickExpiry:
          saving || locked ? null : () => _chooseDocumentExpiry(draft),
      docReason: draft.rejected && !perSlotReason && !specs.any((s) => draft.numberFix(s.$1))
          ? draft.rejectionReason
          : null,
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

  Widget _documentsStep(List<Map<String, dynamic>> source) {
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
    final identity = _identity;
    final draft = _documents[_text(identity?['id'])];
    final identityPhotos = [
      draft?.frontPath,
      draft?.backPath,
      profilePhotoPath,
    ].where((path) => path?.isNotEmpty == true).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const DriverStepTitle('Revisa antes de enviar',
            'Al enviar tu solicitud, podrás consultar el estado de revisión de tu cuenta.'),
        DriverReviewBlock(
          icon: Icons.location_on_rounded,
          title: 'Zona',
          onEdit: saving ? null : () => _edit('location'),
          rows: [
            ('País', countryCode == null ? '' : _countryName(countryCode!)),
            ('Ciudad', zoneId == null ? '' : _zoneName(zoneId!)),
            ('Servicios', _selectedServicesText),
          ],
        ),
        DriverReviewBlock(
          icon: Icons.badge_rounded,
          title: 'Perfil',
          onEdit: saving ? null : () => _edit('profile'),
          rows: [
            if (identity != null)
              (
                _text(identity['label'], 'Documento'),
                draft?.number.text.trim() ?? ''
              ),
            ('Fotos', identity == null ? '$identityPhotos' : '$identityPhotos de 3'),
          ],
        ),
        if (_vehicleStepEnabled)
          DriverReviewBlock(
            icon: _vehicleIcon(vehicleType),
            title: 'Vehículo',
            onEdit: saving ? null : () => _edit('vehicle'),
            rows: [
              (
                'Vehículo',
                [brand.text, model.text, year.text]
                    .map((e) => e.trim())
                    .where((e) => e.isNotEmpty)
                    .join(' ')
              ),
              ('Placa', plate.text.trim()),
              ('Color', color.text.trim()),
              ('Fotos', '${vehiclePhotoPaths.length}'),
            ],
          ),
        if (_documentsStepEnabled)
          DriverReviewBlock(
            icon: Icons.description_rounded,
            title: 'Documentos',
            onEdit: saving ? null : () => _edit('documents'),
            rows: [
              for (final requirement in _extraRequirements)
                (
                  _text(requirement['label'], 'Documento'),
                  () {
                    final doc = _documents[_text(requirement['id'])];
                    final d = doc?.expiryDate;
                    return [
                      if (doc?.number.text.trim().isNotEmpty == true)
                        doc!.number.text.trim(),
                      if (d != null)
                        'vence ${d.day.toString().padLeft(2, '0')}/'
                            '${d.month.toString().padLeft(2, '0')}/${d.year}',
                    ].join(' · ');
                  }()
                ),
            ],
          ),
        CheckboxListTile(
          key: const Key('driver-confirm'),
          value: _confirmed,
          onChanged: saving
              ? null
              : (value) => setState(() => _confirmed = value == true),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text(
            'Confirmo que la información entregada es correcta.',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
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
      await showDriverSheet<void>(
        context,
        builder: (sheetContext) => [
          DriverBadgeMessage(
            icon: Icons.hourglass_top_rounded,
            tone: DriverTone.wait,
            title: 'Cambio enviado a revisión',
            text: 'Actualizamos tu zona a ${_zoneName(zoneId!)}. Tu cuenta '
                'quedará en revisión antes de volver a recibir solicitudes.',
          ),
          const SizedBox(height: 8),
          DriverSheetButton(
            label: 'Entendido',
            onPressed: () => Navigator.pop(sheetContext),
          ),
        ],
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
    if (!_newProfilePhoto) {
      _snack('Toma una foto nueva.');
      return;
    }
    setState(() => saving = true);
    try {
      final result = await supabase.rpc(
        'update_my_driver_profile_photo_for_review',
        params: {'p_profile_photo_path': profilePhotoPath},
      );
      kickDocumentReview();
      if (!mounted) return;
      final keeps = driverKeepsOnline(result);
      if (!keeps) setState(() => approval = 'pending');
      if (driverAutoVerification(result)) {
        await showDriverVerification(context,
            userId: widget.service.userId,
            message: driverPhotoVerifyingText,
            renewal: keeps ? DriverRenewalKind.photo : null);
        if (!mounted) return;
      }
      Navigator.pop(context, result);
    } catch (e) {
      _snack(
        driverRenewalRejection(e) ??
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

      if (draft.numberError != null &&
          draft.frontPath == draft.originalFrontPath) {
        _snack('Escribe el número tal como sale en $label.');
        return;
      }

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
      final keeps = driverKeepsOnline(result);
      if (!keeps) setState(() => approval = 'pending');
      if (driverAutoVerification(result)) {
        await showDriverVerification(context,
            userId: widget.service.userId,
            message: driverDocumentsVerifyingText,
            renewal: keeps ? DriverRenewalKind.documents : null);
        if (!mounted) return;
      }
      Navigator.pop(context, result);
    } catch (e) {
      _snack(
        driverRenewalRejection(e) ??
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
        if (widget.focusSection == 'identity' &&
            countryCode?.toUpperCase() == 'CL' &&
            approval != 'approved' &&
            !_manualIdentityShown) {
          return null;
        }
        action = _saveFocusedDocuments;
        label = 'Guardar documentos';
        enabled = complete && changed;
        break;
      case 'profile':
        // Sin foto nueva no hay nada que guardar: el botón abre la cámara.
        action = _newProfilePhoto ? _saveFocusedProfilePhoto : _pickProfilePhoto;
        label = _newProfilePhoto
            ? 'Guardar foto de perfil'
            : profilePhotoPath?.isNotEmpty == true
                ? 'Tomar otra foto'
                : 'Tomar foto';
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
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
        child: DriverSheetButton(
          label: saving ? 'Guardando…' : label,
          onPressed: saving || !enabled ? null : action,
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
      return const Scaffold(body: ExpressSkeleton(ExpressSkeletonKind.form));
    }

    if (_focusedEdit) {
      return DriverFormTheme(
        child: DriverPage(
          title: _focusedTitle(),
          tabBar: false,
          bottom: _focusedFooter(),
          children: [Builder(builder: (_) => _focusedContent())],
        ),
      );
    }

    if (_sent) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _back();
        },
        child: DriverRegistrationDone(onClose: _back),
      );
    }

    final flow = _flowSteps;
    final current = step.clamp(0, flow.length - 1).toInt();
    final name = flow[current];
    return PopScope(
      canPop: _canLeave && !saving,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: DriverRegistrationFrame(
        title: _started ? _flowStepShortLabel(name) : 'Registro de conductor',
        index: _started ? current : null,
        total: flow.length,
        busy: saving,
        onBack: saving ? null : _back,
        onNext: _next,
        button: !_started
            ? 'Empezar'
            : name == 'review'
                ? 'Enviar para aprobación'
                : _editing
                    ? 'Guardar'
                    : 'Continuar',
        child: !_started
            ? const DriverRegistrationIntro()
            : Builder(
                builder: (_) => switch (name) {
                  'location' => _locationStep(),
                  'profile' => _profileStep(),
                  'vehicle' => _registrationVehicleStep(),
                  'documents' => _registrationDocumentsStep(),
                  _ => _reviewStep(),
                },
              ),
      ),
    );
  }
}


/// Carnet del conductor: directo a Socure si está activo; si no, el formulario de siempre.
Future<void> openDriverIdentity(BuildContext context, ExpressService service) async {
  final state = await loadSocureState(null);
  if (!context.mounted || !await socureFirst(context, state) || !context.mounted) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => DriverSetupPage(
        service: service,
        editExisting: true,
        focusSection: 'identity',
      ),
    ),
  );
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
    // Se pide ya, en paralelo: al tocar el carnet se sabe adónde ir sin esperar.
    final socure = loadSocureState(null);
    final photoRequests = fetchDriverPhotoRequests();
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
      'socure': await socure,
      'photo_requests': await photoRequests,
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

  /// Falta o está rechazado: primero Socure (si está activo). En revisión o aprobado: solo se consulta.
  Future<void> _openIdentity(Map<String, dynamic> data) async {
    final (identity, _) = driverIdentityStateOf(data);
    final ask = identity == DriverDocState.missing || identity == DriverDocState.rejected;
    final openForm = !ask || await socureFirst(context, data['socure'] as SocureState?);
    if (!mounted) return;
    openForm ? await _openSection('identity', step: 1) : _reload();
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

  @override
  Widget build(BuildContext context) => DriverFuturePage<Map<String, dynamic>>(
        title: 'Vehículo y documentos',
        future: _future,
        onReload: _reload,
        skeleton: ExpressSkeletonKind.list,
        errorTitle: 'No pudimos cargar tus datos de conductor',
        builder: (context, data) => [
          DriverPhotoReuploadBanner(key: ObjectKey(data), service: widget.service),
          ...driverDocumentsContent(
            data,
            onOpen: (section, {int step = 0, String? requirementId}) => section == 'identity'
                ? _openIdentity(data)
                : _openSection(section, step: step, requirementId: requirementId),
            onPhoto: (photo) async {
              await openDriverPhotoRequest(context, widget.service, photo);
              if (mounted) _reload();
            },
          ),
        ],
      );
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
  String originalNumber = '';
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

  // Solo falta corregir el número: las fotos ya subidas sirven.
  bool numberFix(String slot) {
    final part = reviewParts[slot];
    return driverNumberFix(part) && slotStatus(slot) == 'rejected';
  }

  String? get numberError {
    if (number.text.trim() != originalNumber) return null;
    for (final slot in const ['front', 'back']) {
      if (numberFix(slot)) return (reviewParts[slot] as Map)['reason']?.toString();
    }
    return null;
  }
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
    final accent = PassengerPalette.accent(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PassengerPalette.accentSoft(context),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        color: accent, fontWeight: FontWeight.w900)),
                const SizedBox(height: 3),
                Text(
                  text,
                  style: TextStyle(
                    color: PassengerPalette.text(context),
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

class _InfoLine extends StatelessWidget {
  final IconData icon;
  final String text;

  const _InfoLine({super.key, required this.icon, required this.text});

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
