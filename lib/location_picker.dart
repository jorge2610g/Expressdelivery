import 'parcel_wording.dart';
import 'pasted_location.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'design/passenger_palette.dart';
import 'location_service.dart';
import 'map_motion_fade.dart';
import 'map_provider.dart';
import 'map_vehicle_marker.dart' show mapMeDotMarker;
import 'passenger_nearby.dart';
import 'street_corners.dart';
import 'location_permission_disclosure.dart';

const Color _expressBlue = Color(0xFF0B57D0);
const Color _expressDarkSurface = Color(0xFF141414);
const Color _expressDarkBorder = Color(0xFF343434);


// Tope de espera para la dirección del pin: el botón nunca queda bloqueado más tiempo.
const Duration _kAddressWait = Duration(seconds: 2);

class PickedLocation {
  final String label;
  final double latitude;
  final double longitude;

  const PickedLocation({
    required this.label,
    required this.latitude,
    required this.longitude,
  });
}

/// Punto de recogida confirmado, con lo que el servidor usa para comprobarlo.
class ConfirmedPickup extends PickedLocation {
  /// corner, mid_block, manual o place (origen elegido por dirección).
  final String pointKind;

  /// Ubicación del teléfono; solo si el origen salió del GPS.
  final double? deviceLatitude;
  final double? deviceLongitude;

  const ConfirmedPickup({
    required super.label,
    required super.latitude,
    required super.longitude,
    required this.pointKind,
    this.deviceLatitude,
    this.deviceLongitude,
  });
}

/// Campo activo de la hoja «Planifica tu viaje».
enum LocationPlanField { origin, destination }

class _PlaceSuggestion {
  final String label;
  final double latitude;
  final double longitude;

  const _PlaceSuggestion({
    required this.label,
    required this.latitude,
    required this.longitude,
  });
}

class LocationPickerPage extends StatefulWidget {
  final String title;
  final String? initialLabel;
  final double? initialLatitude;
  final double? initialLongitude;
  final double? forbiddenLatitude;
  final double? forbiddenLongitude;
  final String forbiddenMessage;
  /// País de operación (ISO 2, p. ej. BO). Si viene, solo se muestran lugares de ese país.
  final String? countryCode;
  /// Centro y radio (km) de la zona de servicio del pasajero. Si vienen, el
  /// buscador solo muestra lugares dentro de ese radio.
  final LatLng? zoneCenter;
  final double? zoneRadiusKm;

  /// Envío: cambian los textos («Fija la dirección de entrega»…).
  final bool parcel;

  /// Punto de recogida de un envío: cambia los textos, no el mapa.
  final bool parcelPickup;

  /// Origen del viaje: con [onPlanOrigin], la hoja para escribir muestra
  /// origen y destino y permite cambiar o intercambiar los dos.
  final PickedLocation? planOrigin;

  /// Calle del origen automático («Mi ubicación actual»), solo para mostrar.
  final String? planOriginLabel;
  final ValueChanged<PickedLocation>? onPlanOrigin;

  /// Abre directo la hoja para escribir con ese campo activo.
  final LocationPlanField? openPlan;

  /// Conductores en vivo sobre el mapa.
  final NearbyDriversController? nearby;

  /// Se pregunta una sola vez, ya sobre el mapa y antes de poder usarlo (las
  /// condiciones de Envíos). Con false la pantalla se cierra sin resultado.
  /// Recibe el contexto de esta pantalla.
  final Future<bool> Function(BuildContext context)? beforeUse;

  const LocationPickerPage({
    super.key,
    required this.title,
    this.countryCode,
    this.zoneCenter,
    this.zoneRadiusKm,
    this.parcel = false,
    this.parcelPickup = false,
    this.planOrigin,
    this.planOriginLabel,
    this.onPlanOrigin,
    this.openPlan,
    this.nearby,
    this.beforeUse,
    this.initialLabel,
    this.initialLatitude,
    this.initialLongitude,
    this.forbiddenLatitude,
    this.forbiddenLongitude,
    this.forbiddenMessage =
        'No puedes usar la misma ubicación. Selecciona otro punto.',
  });

  @override
  State<LocationPickerPage> createState() => _LocationPickerPageState();
}

class _LocationPickerPageState extends State<LocationPickerPage> {
  final mapController = MapController();
  final locationService = const ExpressLocationService();
  late final TextEditingController labelController;

  LatLng? selected;
  bool locating = false;
  bool reverseGeocoding = false;
  // Evita dos confirmaciones seguidas (dos pop dejan la pantalla en negro).
  bool confirming = false;
  bool draggingPin = false;
  bool mapMoving = false;
  bool guidedMoveInProgress = false;
  bool showMoveTutorial = false;
  /// Origen elegido en la hoja (null = sigue el de la pantalla anterior).
  PickedLocation? _newOrigin;
  PickedLocation? get _planOrigin => _newOrigin ?? widget.planOrigin;
  String? error;
  LatLng? dragOrigin;
  LatLng? centerHint;

  Timer? mapSettleDebounce;
  int reverseSerial = 0;

  @override
  void initState() {
    super.initState();
    labelController = TextEditingController(text: widget.initialLabel ?? '');
    var locateOnStart = false;
    if (widget.initialLatitude != null && widget.initialLongitude != null) {
      selected = LatLng(widget.initialLatitude!, widget.initialLongitude!);
      centerHint = selected;
    } else if (widget.forbiddenLatitude != null &&
        widget.forbiddenLongitude != null) {
      // El destino comienza visualmente en la ubicación de origen/actual.
      // La validación de "mismo origen y destino" ocurre únicamente
      // cuando el usuario confirma con "Usar esta ubicación".
      selected = LatLng(
        widget.forbiddenLatitude!,
        widget.forbiddenLongitude!,
      );
      centerHint = selected;
      // Sin mover el mapa todavía no hay destino elegido.
      if (_destinationMode) {
        labelController.clear();
      } else if (labelController.text.trim().isEmpty) {
        labelController.text = 'Mi ubicación actual';
      }
    } else {
      locateOnStart = true;
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(_start(locate: locateOnStart)),
    );
  }

  /// Lo que se abre solo al entrar espera a [LocationPickerPage.beforeUse].
  Future<void> _start({required bool locate}) async {
    if (!mounted) return;
    final gate = widget.beforeUse;
    if (gate != null) {
      final accepted = await gate(context);
      if (!mounted) return;
      if (!accepted) {
        final route = ModalRoute.of(context);
        if (route == null) return;
        if (route.isCurrent) {
          Navigator.pop(context);
        } else if (route.isActive) {
          Navigator.removeRoute(context, route);
        }
        return;
      }
    }
    final plan = widget.openPlan;
    if (plan != null) unawaited(_openPlan(plan, closesPicker: true));
    if (locate) unawaited(_useCurrentLocation(silent: true));
  }

  bool get _destinationMode =>
      widget.parcel ||
      widget.title.contains('dónde') ||
      widget.title.contains('destino');

  Future<void> _useCurrentLocation({bool silent = false}) async {
    if (locating) return;

    if (silent) {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }
    } else {
      final accepted = await confirmExpressLocationUse(
        context,
        continuousDriverTracking: false,
      );
      if (!accepted || !mounted) return;
    }

    setState(() {
      locating = true;
      if (!silent) error = null;
    });

    try {
      final position = await locationService.currentPosition();
      final point = LatLng(position.latitude, position.longitude);
      if (!mounted) return;

      setState(() {
        selected = point;
        centerHint = point;
        // En destino, volver a tu ubicación deja el campo vacío.
        labelController.text = _destinationMode ? '' : 'Mi ubicación actual';
        error = null;
      });
      mapController.move(point, 16);
    } catch (e) {
      if (!mounted) return;
      setState(() => error = _friendlyLocationError(e));
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  bool _isForbidden(LatLng point) {
    final lat = _newOrigin?.latitude ?? widget.forbiddenLatitude;
    final lng = _newOrigin?.longitude ?? widget.forbiddenLongitude;
    if (lat == null || lng == null) return false;

    final meters = const Distance().as(
      LengthUnit.Meter,
      LatLng(lat, lng),
      point,
    );
    return meters < 25;
  }

  void _showForbiddenError() {
    if (!mounted) return;
    setState(() {
      error = widget.forbiddenMessage;
    });
    unawaited(_runMoveTutorial());
  }

  Future<void> _runMoveTutorial() async {
    final origin = selected;
    if (origin == null || guidedMoveInProgress) return;

    double zoom = 16;
    try {
      zoom = mapController.camera.zoom;
    } catch (_) {}

    guidedMoveInProgress = true;
    mapSettleDebounce?.cancel();
    if (mounted) setState(() => showMoveTutorial = true);

    final target = LatLng(
      origin.latitude + .00075,
      origin.longitude + .00105,
    );

    try {
      for (var step = 1; step <= 8; step++) {
        if (!mounted) return;
        final t = step / 8;
        mapController.move(
          LatLng(
            origin.latitude + (target.latitude - origin.latitude) * t,
            origin.longitude + (target.longitude - origin.longitude) * t,
          ),
          zoom,
        );
        await Future<void>.delayed(const Duration(milliseconds: 28));
      }
      await Future<void>.delayed(const Duration(milliseconds: 120));
      for (var step = 1; step <= 8; step++) {
        if (!mounted) return;
        final t = step / 8;
        mapController.move(
          LatLng(
            target.latitude + (origin.latitude - target.latitude) * t,
            target.longitude + (origin.longitude - target.longitude) * t,
          ),
          zoom,
        );
        await Future<void>.delayed(const Duration(milliseconds: 28));
      }
      mapController.move(origin, zoom);
    } finally {
      guidedMoveInProgress = false;
      if (mounted) {
        setState(() {
          selected = origin;
          showMoveTutorial = false;
        });
      }
    }
  }

  // En OpenStreetMap casi no hay números de casa: «Fresia 2039» no existe y no
  // devolvía nada. Si no hay resultados con el número, se busca la calle sola y
  // se le deja el número que escribió el usuario.
  Future<List<_PlaceSuggestion>> _fetchSuggestions(String query) async {
    // Plus Code, coordenadas o enlace: un solo punto, y si no está en la zona se dice.
    if (parsePastedLocation(query, reference: selected ?? widget.zoneCenter) !=
        null) {
      final found = await _mapboxSuggestions(query);
      if (found.isEmpty) throw const _PastedOutsideZone();
      return found;
    }
    final direct = await _photonSuggestions(query);
    if (direct.isNotEmpty) return direct;
    final match = RegExp(
      r'^(.*?[A-Za-zÁÉÍÓÚÜÑáéíóúüñ].*?)[\s,#]+(\d{1,6})\s*$',
    ).firstMatch(query.trim());
    final street = match?.group(1)?.trim();
    if (street == null || street.length < 3) return direct;
    return _photonSuggestions(street, typedNumber: match!.group(2));
  }

  // Mapbox (Search Box / Geocoding). Photon queda apagado (osmEnabled).
  Future<List<_PlaceSuggestion>> _mapboxSuggestions(
    String query, {
    String? typedNumber,
  }) async {
    final country = (widget.countryCode ?? 'BO').trim();
    final bias = selected ?? widget.zoneCenter ?? const LatLng(-14.8333, -64.9);
    final found = await ExpressMapProvider.searchAddress(
      query: query,
      countryCode: country.length == 2 ? country : 'BO',
      proximity: bias,
    );
    final results = <_PlaceSuggestion>[];
    final seen = <String>{};
    for (final item in found) {
      final zoneCenter = widget.zoneCenter;
      final zoneRadiusKm = widget.zoneRadiusKm;
      if (zoneCenter != null &&
          zoneRadiusKm != null &&
          !expressInsideZone(
            latitude: item.latitude,
            longitude: item.longitude,
            center: zoneCenter,
            radiusKm: zoneRadiusKm,
          )) {
        continue;
      }
      var label = item.label;
      if (typedNumber != null && !label.contains(typedNumber)) {
        final parts = label.split(', ');
        parts[0] = '${parts[0]} $typedNumber';
        label = parts.join(', ');
      }
      if (!seen.add(label.toLowerCase())) continue;
      results.add(
        _PlaceSuggestion(
          label: label,
          latitude: item.latitude,
          longitude: item.longitude,
        ),
      );
    }
    return results;
  }

  // Respaldo anterior con Photon: apagado, se conserva sin borrar.
  Future<List<_PlaceSuggestion>> _photonSuggestionsLegacy(
    String query, {
    String? typedNumber,
  }) async {
    final bias = selected;
    final params = <String, String>{
      'q': query,
      // Con zona se piden más resultados: el filtro por radio descarta muchos.
      'limit': widget.zoneCenter == null ? '10' : '40',
    };
    if (bias != null) {
      params['lat'] = bias.latitude.toString();
      params['lon'] = bias.longitude.toString();
      params['zoom'] = '14';
      params['location_bias_scale'] = '0.25';
    }

    // Photon supports search-as-you-type. The previous implementation used
    // public Nominatim as an autocomplete endpoint, which can be throttled or
    // rejected because that use is not supported by the public service.
    final uri = Uri.https('photon.komoot.io', '/api', params);
    final response = await http
        .get(
          uri,
          headers: const {
            'Accept': 'application/json',
            'Accept-Language': 'es',
            // Browser transports forbid custom User-Agent; native requests
            // identify the app to the public geocoder.
            if (!kIsWeb) 'User-Agent': 'ExpressDelivery/1.5 (https://expressviajes.online)',
          },
        )
        .timeout(const Duration(seconds: 6));

    if (response.statusCode != 200) {
      throw Exception('No se pudo buscar la dirección. Intenta nuevamente.');
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map || decoded['features'] is! List) return const [];

    final results = <_PlaceSuggestion>[];
    final seen = <String>{};
    final seenLabels = <String>{};
    for (final raw in decoded['features'] as List) {
      if (raw is! Map) continue;
      final feature = Map<String, dynamic>.from(raw);
      final geometry = feature['geometry'];
      final properties = feature['properties'];
      if (geometry is! Map || properties is! Map) continue;
      if (!expressPhotonInCountry(
        Map<String, dynamic>.from(properties),
        widget.countryCode,
      )) {
        continue;
      }
      final coordinates = geometry['coordinates'];
      if (coordinates is! List || coordinates.length < 2) continue;
      final longitude = (coordinates[0] as num?)?.toDouble();
      final latitude = (coordinates[1] as num?)?.toDouble();
      if (latitude == null || longitude == null) continue;
      final zoneCenter = widget.zoneCenter;
      final zoneRadiusKm = widget.zoneRadiusKm;
      if (zoneCenter != null &&
          zoneRadiusKm != null &&
          !expressInsideZone(
            latitude: latitude,
            longitude: longitude,
            center: zoneCenter,
            radiusKm: zoneRadiusKm,
          )) {
        continue;
      }

      final props = Map<String, dynamic>.from(properties);
      final street = props['street']?.toString().trim() ?? '';
      final house = props['housenumber']?.toString().trim() ?? '';
      final streetLine = [
        if (street.isNotEmpty) street,
        if (house.isNotEmpty) house,
      ].join(' ');
      final parts = <String>[
        props['name']?.toString().trim() ?? '',
        streetLine,
        props['district']?.toString().trim() ?? '',
        props['city']?.toString().trim() ??
            props['town']?.toString().trim() ??
            props['village']?.toString().trim() ??
            '',
        props['state']?.toString().trim() ?? '',
        props['country']?.toString().trim() ?? '',
      ].where((part) => part.isNotEmpty).toList();
      if (typedNumber != null &&
          house.isEmpty &&
          props['osm_key']?.toString() == 'highway' &&
          parts.isNotEmpty) {
        parts[0] = '${parts[0]} $typedNumber';
      }

      final uniqueParts = <String>[];
      for (final part in parts) {
        if (!uniqueParts.any(
          (current) => current.toLowerCase() == part.toLowerCase(),
        )) {
          uniqueParts.add(part);
        }
      }
      final label = uniqueParts.join(', ');
      if (label.isEmpty) continue;
      final key =
          '${latitude.toStringAsFixed(6)}:${longitude.toStringAsFixed(6)}';
      // The same place often comes back with slightly different coordinates;
      // de-duplicate by visible label too so the list never repeats a row.
      if (!seen.add(key) || !seenLabels.add(label.toLowerCase())) continue;
      results.add(
        _PlaceSuggestion(
          label: label,
          latitude: latitude,
          longitude: longitude,
        ),
      );
    }
    return results;
  }

  Future<List<_PlaceSuggestion>> _photonSuggestions(
    String query, {
    String? typedNumber,
  }) =>
      ExpressMapProvider.osmEnabled
          ? _photonSuggestionsLegacy(query, typedNumber: typedNumber)
          : _mapboxSuggestions(query, typedNumber: typedNumber);

  String _friendlyLocationError(Object error) {
    if (error is _PastedOutsideZone) {
      return 'Ese punto está fuera de la zona de servicio.';
    }
    final raw = error.toString().replaceFirst('Exception: ', '').trim();
    if (raw.contains('TimeoutException')) {
      return 'La búsqueda de direcciones tardó demasiado. Intenta otra vez.';
    }
    if (raw.toLowerCase().contains('socket') ||
        raw.toLowerCase().contains('clientexception')) {
      return 'No pudimos conectar con el servicio de direcciones. Revisa tu conexión e intenta nuevamente.';
    }
    if (raw.toLowerCase().contains('no se pudo buscar la dirección') ||
        raw.toLowerCase().contains('bad state')) {
      return 'No se pudo buscar la dirección ahora. Puedes mover el mapa y confirmar el punto igualmente.';
    }
    return 'No se pudo obtener la dirección. Intenta nuevamente.';
  }

  /// Hoja «Planifica tu viaje». Con origen (viaje o envío) el resultado vuelve
  /// listo a la pantalla anterior; si no, se marca en este mapa.
  Future<void> _openPlan(
    LocationPlanField field, {
    bool closesPicker = false,
  }) async {
    final withOrigin = widget.onPlanOrigin != null;
    final typed = labelController.text.trim();
    final point = selected;
    final hasPoint = point != null &&
        typed.isNotEmpty &&
        typed != 'Buscando dirección…';
    final current = hasPoint
        ? PickedLocation(
            label: typed,
            latitude: point.latitude,
            longitude: point.longitude,
          )
        : null;
    final result = await Navigator.push<_PlanResult>(
      context,
      _SlideUpRoute<_PlanResult>(
        builder: (_) => _PlanTripSheet(
          field: withOrigin
              ? field
              : _destinationMode
                  ? LocationPlanField.destination
                  : LocationPlanField.origin,
          singleField: !withOrigin,
          parcel: widget.parcel,
          origin: withOrigin
              ? _planOrigin
              : _destinationMode
                  ? null
                  : current,
          originLabel: _newOrigin == null ? widget.planOriginLabel : null,
          pickOrigin: _pickOriginOnMap,
          destination: _destinationMode ? current : null,
          search: _fetchSuggestions,
          describeError: _friendlyLocationError,
        ),
      ),
    );
    if (!mounted) return;
    if (result == null) {
      if (closesPicker) Navigator.maybePop(context);
      return;
    }
    if (result.originChanged && result.origin != null) {
      _newOrigin = result.origin;
      widget.onPlanOrigin?.call(result.origin!);
    }
    if (result.fixOnMap) return;
    final place = _destinationMode ? result.destination : result.origin;
    if (place == null) return;
    if (!withOrigin) {
      _showPlace(place);
      return;
    }
    final origin = result.origin;
    if (origin != null &&
        const Distance()(
              LatLng(origin.latitude, origin.longitude),
              LatLng(place.latitude, place.longitude),
            ) <
            25) {
      _showPlace(place);
      setState(() => error = widget.forbiddenMessage);
      return;
    }
    Navigator.pop(context, place);
  }

  /// «Fijar en el mapa» con el origen activo.
  Future<PickedLocation?> _pickOriginOnMap(PickedLocation? origin) =>
      Navigator.push<PickedLocation>(
        context,
        MaterialPageRoute(
          builder: (_) => LocationPickerPage(
            title: 'Seleccionar origen',
            parcelPickup: widget.parcel,
            countryCode: widget.countryCode,
            zoneCenter: widget.zoneCenter,
            zoneRadiusKm: widget.zoneRadiusKm,
            initialLabel: origin?.label,
            initialLatitude: origin?.latitude,
            initialLongitude: origin?.longitude,
          ),
        ),
      );

  void _showPlace(PickedLocation place) {
    final point = LatLng(place.latitude, place.longitude);
    setState(() {
      selected = point;
      labelController.text = place.label;
      error = null;
    });
    mapController.move(point, 17);
  }

  Future<void> _reverseGeocode(LatLng point) async {
    final requestSerial = ++reverseSerial;
    if (mounted) {
      setState(() {
        reverseGeocoding = true;
        error = null;
      });
    }

    try {
      final lookup = ExpressMapProvider.reverseGeocodeLocationLabelCached(
        point: point,
      );
      String? label;
      try {
        label = await lookup.timeout(_kAddressWait);
      } on TimeoutException {
        // Sin esperar más: el punto queda marcado y el botón se habilita.
        // Si el nombre llega después y el pin no se movió, se completa solo.
        if (mounted && requestSerial == reverseSerial) {
          setState(() {
            labelController.text = 'Punto marcado en el mapa';
            reverseGeocoding = false;
          });
        }
        unawaited(lookup.then((late) {
          if (!mounted || requestSerial != reverseSerial) return;
          if (isExpressPlaceholderAddress(late)) return;
          setState(() => labelController.text = late!.trim());
        }).catchError((_) {}));
        return;
      }
      if (mounted && requestSerial == reverseSerial) {
        setState(() {
          labelController.text = isExpressPlaceholderAddress(label)
              ? 'Punto marcado en el mapa'
              : label!.trim();
          error = null;
        });
      }
    } catch (_) {
      if (mounted && requestSerial == reverseSerial) {
        setState(() {
          labelController.text = 'Punto marcado en el mapa';
          error = null;
        });
      }
    } finally {
      if (mounted && requestSerial == reverseSerial) {
        setState(() => reverseGeocoding = false);
      }
    }
  }

  void _onMapPositionChanged(MapCamera camera, bool hasGesture) {
    // Programmatic camera moves happen after GPS/search/tap selections.
    // Those flows already own the selected point and label; treating them as
    // a manual drag used to overwrite a valid address with "Buscando…" and
    // start a second reverse-geocode request.
    if (guidedMoveInProgress || !hasGesture) return;

    selected = camera.center;
    mapSettleDebounce?.cancel();

    if (!mapMoving) {
      reverseSerial++;
      setState(() {
        mapMoving = true;
        reverseGeocoding = false;
        labelController.text = 'Buscando dirección…';
        error = null;
      });
    }

    mapSettleDebounce = Timer(
      const Duration(milliseconds: 200),
      _finishMapMovement,
    );
  }

  void _finishMapMovement() {
    if (!mounted) return;

    LatLng point;
    try {
      point = mapController.camera.center;
    } catch (_) {
      final current = selected;
      if (current == null) return;
      point = current;
    }

    setState(() {
      selected = point;
      mapMoving = false;
      labelController.text = 'Buscando dirección…';
    });

    _reverseGeocode(point);
  }


  void _selectMapPoint(LatLng point) {
    setState(() {
      selected = point;
      labelController.text = 'Buscando dirección…';
      error = null;
    });

    double zoom = 16;
    try {
      zoom = mapController.camera.zoom;
    } catch (_) {}
    mapController.move(point, zoom);
    unawaited(_reverseGeocode(point));
  }

  // Mientras el pin se mueve o se busca la dirección, no se puede confirmar.
  bool get _addressBusy =>
      mapMoving ||
      reverseGeocoding ||
      labelController.text.trim() == 'Buscando dirección…';

  Future<void> _confirm() async {
    if (confirming || _addressBusy) return;
    final point = selected;
    if (point == null) {
      setState(() => error = 'Selecciona un punto en el mapa.');
      return;
    }

    if (_isForbidden(point)) {
      _showForbiddenError();
      return;
    }

    confirming = true;
    var label = labelController.text.trim();
    if (isExpressPlaceholderAddress(label)) {
      setState(() {
        reverseGeocoding = true;
        error = null;
      });
      final resolved = await ExpressMapProvider
          .reverseGeocodeLocationLabelCached(point: point)
          .timeout(_kAddressWait, onTimeout: () => null);
      if (!mounted) return;
      setState(() => reverseGeocoding = false);
      if (!isExpressPlaceholderAddress(resolved)) {
        label = resolved!.trim();
        labelController.text = label;
      } else {
        // El punto del mapa es la selección. Si el geocodificador no conoce
        // el nombre, confirma igualmente las coordenadas exactas y permite
        // que las pantallas siguientes vuelvan a resolver la dirección.
        label = 'Punto marcado en el mapa';
        labelController.text = label;
      }
    }

    if (!mounted) return;
    Navigator.pop(
      context,
      PickedLocation(
        label: label,
        latitude: point.latitude,
        longitude: point.longitude,
      ),
    );
  }

  @override
  void dispose() {
    mapSettleDebounce?.cancel();
    labelController.dispose();
    mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final initialCenter =
        selected ??
        centerHint ??
        widget.zoneCenter ??
        const LatLng(-14.8333, -64.9000);
    final inheritedBrightness = Theme.of(context).brightness;
    final darkMap = inheritedBrightness == Brightness.dark ||
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final surface = darkMap ? const Color(0xFF141414) : Colors.white;
    final textColor = darkMap ? Colors.white : PassengerPalette.ink;
    final mutedColor =
        darkMap ? const Color(0xFFAAB0BA) : PassengerPalette.inkSoft;
    final borderColor =
        darkMap ? const Color(0xFF3B3B3B) : PassengerPalette.line;
    final destinationMode = _destinationMode;
    final bottomTitle = widget.parcel
        ? 'Fija la dirección de entrega'
        : destinationMode
            ? 'Fija tu destino'
            : widget.parcelPickup
                ? 'Fija el punto de recogida'
                : 'Fija el punto de encuentro';
    final emptyText = widget.parcel
        ? parcelWhereTo()
        : destinationMode
            ? '¿A dónde vas?'
            : widget.parcelPickup
                ? '¿Dónde retiramos?'
                : '¿Dónde te recogemos?';
    final addressText = labelController.text.trim();
    final hasAddress = selected != null &&
        addressText.isNotEmpty &&
        addressText != 'Buscando dirección…';
    // Sin punto/dirección válida el botón principal abre la búsqueda.
    final needsSearch = !hasAddress && !_addressBusy;
    final confirmLabel = needsSearch
        ? (destinationMode && !widget.parcel
            ? 'Buscar destino'
            : 'Buscar dirección')
        : widget.parcel
            ? 'Confirmar entrega'
            : destinationMode
                ? 'Confirmar destino'
                : widget.parcelPickup
                    ? 'Confirmar punto de recogida'
                    : 'Confirmar punto de encuentro';
    void focusSearch() => unawaited(_openPlan(destinationMode
        ? LocationPlanField.destination
        : LocationPlanField.origin));

    return Scaffold(
      backgroundColor: surface,
      body: Stack(
        children: [
          Positioned.fill(
            child: FlutterMap(
              mapController: mapController,
              options: MapOptions(
                initialCenter: initialCenter,
                initialZoom: selected == null ? 12 : 16,
                minZoom: 9,
                maxZoom: 19.5,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
                onTap: (_, point) => _selectMapPoint(point),
                onPositionChanged: (camera, hasGesture) =>
                    _onMapPositionChanged(camera, hasGesture),
              ),
              children: [
                ExpressBaseTileLayer(
                  key: ValueKey<String>(
                    darkMap ? 'picker-map-dark' : 'picker-map-light',
                  ),
                  tileBuilder: darkMap ? darkModeTileBuilder : null,
                ),
                // Conductores reales cerca y tu punto azul, hasta mover el mapa.
                if (widget.nearby != null)
                  NearbyWatch(
                    controller: widget.nearby!,
                    child: MapMotionFade(
                      child: NearbyMarkersLayer(controller: widget.nearby!),
                    ),
                  )
                else if (_planOrigin != null)
                  MapMotionFade(
                    child: MarkerLayer(
                      markers: [
                        mapMeDotMarker(
                          point: LatLng(
                            _planOrigin!.latitude,
                            _planOrigin!.longitude,
                          ),
                        ),
                      ],
                    ),
                  ),
                const ExpressMapAttribution(),
              ],
            ),
          ),
          if (selected != null)
            Positioned.fill(
              child: IgnorePointer(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Transform.translate(
                      offset: const Offset(0, 3),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: mapMoving ? 12 : 20,
                        height: mapMoving ? 4 : 7,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(
                            alpha: mapMoving ? .16 : .28,
                          ),
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    Transform.translate(
                      offset: const Offset(0, -30),
                      child: AnimatedSlide(
                        offset:
                            mapMoving ? const Offset(0, -.18) : Offset.zero,
                        duration: Duration(
                          milliseconds: mapMoving ? 140 : 340,
                        ),
                        curve:
                            mapMoving ? Curves.easeOutCubic : Curves.bounceOut,
                        child: AnimatedScale(
                          scale: mapMoving ? 1.07 : 1,
                          duration: const Duration(milliseconds: 150),
                          child: const _CenterPin(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 16,
              top: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(
                    button: true,
                    label: 'Volver',
                    child: Material(
                      color: surface,
                      elevation: 4,
                      shadowColor: const Color(0x33000000),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => Navigator.maybePop(context),
                        child: Tooltip(
                          message: 'Volver',
                          child: SizedBox(
                            width: 56,
                            height: 56,
                            child: Icon(
                              Icons.arrow_back_rounded,
                              color: textColor,
                              size: 26,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (showMoveTutorial)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 84,
              left: 42,
              right: 42,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: showMoveTutorial ? 1 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: darkMap
                          ? const Color(0xEE202020)
                          : const Color(0xF2FFFFFF),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: borderColor),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x22000000),
                          blurRadius: 16,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.swipe_rounded,
                          color: _expressBlue,
                          size: 22,
                        ),
                        const SizedBox(width: 9),
                        Flexible(
                          child: Text(
                            'Desliza el mapa para elegir otro punto',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: textColor,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 16, bottom: 14),
                      child: Semantics(
                        button: true,
                        label: 'Mi ubicación',
                        child: Material(
                          color: surface,
                          elevation: 4,
                          shadowColor: const Color(0x33000000),
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: locating ? null : () => _useCurrentLocation(),
                            child: Tooltip(
                              message: 'Mi ubicación',
                              child: SizedBox(
                                width: 48,
                                height: 48,
                                child: locating
                                    ? const Padding(
                                        padding: EdgeInsets.all(14),
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Icon(
                                        Icons.my_location_rounded,
                                        color: textColor,
                                        size: 24,
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Material(
                    elevation: 18,
                    color: Colors.transparent,
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(28),
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x22000000),
                            blurRadius: 30,
                            offset: Offset(0, -8),
                          ),
                        ],
                      ),
                      child: SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(22, 10, 22, 18),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Align(
                                alignment: Alignment.center,
                                child: Container(
                                  width: 44,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: borderColor,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 18),
                              Text(
                                bottomTitle,
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Arrastra el mapa para mover el marcador',
                                style: TextStyle(
                                  color: mutedColor,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Semantics(
                                button: true,
                                label: 'Buscar dirección',
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: focusSearch,
                                  child: Container(
                                    constraints:
                                        const BoxConstraints(minHeight: 52),
                                    padding:
                                        const EdgeInsets.symmetric(horizontal: 14),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: darkMap
                                            ? borderColor
                                            : PassengerPalette.fieldLine,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 14,
                                          height: 14,
                                          decoration: BoxDecoration(
                                            color: _expressBlue,
                                            borderRadius:
                                                BorderRadius.circular(2),
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Text(
                                            hasAddress
                                                ? addressText
                                                : _addressBusy &&
                                                        selected != null
                                                    ? 'Buscando dirección…'
                                                    : emptyText,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: hasAddress
                                                  ? textColor
                                                  : mutedColor,
                                              fontSize: 16,
                                              fontWeight: hasAddress
                                                  ? FontWeight.w600
                                                  : FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Tooltip(
                                          message: 'Buscar dirección',
                                          child: Icon(
                                            Icons.search_rounded,
                                            color: textColor,
                                            size: 24,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              if (error != null) ...[
                                const SizedBox(height: 8),
                                Text(
                                  error!,
                                  style: const TextStyle(
                                    color: Color(0xFFD92D20),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 16),
                              SizedBox(
                                width: double.infinity,
                                height: 56,
                                child: FilledButton(
                                  onPressed: confirming ||
                                          (!needsSearch && _addressBusy)
                                      ? null
                                      : needsSearch
                                          ? focusSearch
                                          : _confirm,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: _expressBlue,
                                    foregroundColor: Colors.white,
                                    disabledBackgroundColor:
                                        _expressBlue.withValues(alpha: .45),
                                    disabledForegroundColor: Colors.white70,
                                    shape: const StadiumBorder(),
                                  ),
                                  child: Text(
                                    confirmLabel,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Marcador del centro: cabeza circular de marca con un cuadradito blanco y un
/// palito fino debajo que marca el punto exacto.
class _CenterPin extends StatelessWidget {
  const _CenterPin();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _expressBlue,
            shape: BoxShape.circle,
            boxShadow: const [
              BoxShadow(
                color: Color(0x44000000),
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        Container(width: 3, height: 22, color: _expressBlue),
      ],
    );
  }
}

class PickupConfirmationPage extends StatefulWidget {
  final PickedLocation initial;

  /// Último paso antes de buscar conductor (p. ej. verificar el documento). Si devuelve false, el
  /// pasajero se queda en esta pantalla.
  final Future<bool> Function(BuildContext context)? beforeConfirm;

  /// Envío: textos de recogida del paquete.
  final bool parcel;

  /// El punto inicial es la ubicación del teléfono (no una dirección elegida).
  final bool fromDevice;

  /// Conductores en vivo sobre el mapa.
  final NearbyDriversController? nearby;

  /// Va entre la dirección y el botón («Pedir sin destino»: servicios y nota).
  final Widget? extra;

  /// Texto del botón; sin él, el del viaje o el envío.
  final String? confirmText;

  /// La lupa acepta cualquier dirección de la zona y los puntos pasan a ser
  /// los de ese lugar. Para quien no eligió antes el origen.
  final bool searchAnywhere;
  final String? countryCode;
  final LatLng? zoneCenter;
  final double? zoneRadiusKm;

  const PickupConfirmationPage({
    super.key,
    required this.initial,
    this.beforeConfirm,
    this.parcel = false,
    this.fromDevice = false,
    this.nearby,
    this.extra,
    this.confirmText,
    this.searchAnywhere = false,
    this.countryCode,
    this.zoneCenter,
    this.zoneRadiusKm,
  });

  @override
  State<PickupConfirmationPage> createState() =>
      _PickupConfirmationPageState();
}

class _PickupConfirmationPageState extends State<PickupConfirmationPage> {
  final mapController = MapController();
  final locationService = const ExpressLocationService();
  late PickedLocation pickup;
  late LatLng pickupAnchor;
  // El punto de abordaje solo puede estar a 200 m de tu ubicación.
  static const double _pickupLimitMeters = 200;
  late LatLng limitCenter;
  /// [limitCenter] es la ubicación del teléfono.
  late bool limitFromDevice = widget.fromDevice;
  /// Puntos fijos de recogida sobre la calle; vacío si no hay calles cerca.
  List<StreetPoint> streetPoints = const [];
  StreetPoint? selectedPoint;
  bool loadingPoints = true;
  String? limitMessage;
  Timer? limitMessageTimer;
  Timer? pickupSettleDebounce;
  bool resolvingPickup = false;
  bool pickupMapMoving = false;
  bool locatingPickup = false;
  int pickupReverseSerial = 0;

  @override
  void initState() {
    super.initState();
    pickup = widget.initial;
    pickupAnchor = LatLng(pickup.latitude, pickup.longitude);
    limitCenter = pickupAnchor;
    // Al reintentar, el punto ya confirmado trae la ubicación del teléfono.
    final previous = widget.initial;
    if (previous is ConfirmedPickup) {
      final lat = previous.deviceLatitude;
      final lng = previous.deviceLongitude;
      limitFromDevice = lat != null && lng != null;
      if (lat != null && lng != null) limitCenter = LatLng(lat, lng);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _snapToNearest(pickupAnchor);
    });
  }

  Future<void> _resolvePickupAddress({
    LatLng? point,
    bool force = false,
  }) async {
    final target = point ?? LatLng(pickup.latitude, pickup.longitude);
    if (!force && !isExpressPlaceholderAddress(pickup.label)) return;

    final requestId = ++pickupReverseSerial;
    if (mounted) setState(() => resolvingPickup = true);
    try {
      final label = await ExpressMapProvider.reverseGeocodeLocationLabelCached(
        point: target,
      );
      if (!mounted ||
          requestId != pickupReverseSerial ||
          isExpressPlaceholderAddress(label)) {
        return;
      }
      setState(() {
        pickup = PickedLocation(
          label: label!.trim(),
          latitude: target.latitude,
          longitude: target.longitude,
        );
        pickupMapMoving = false;
      });
    } catch (_) {
      // Las coordenadas del pin siguen siendo la selección válida.
    } finally {
      if (mounted && requestId == pickupReverseSerial) {
        setState(() {
          resolvingPickup = false;
          pickupMapMoving = false;
        });
      }
    }
  }

  void _onPickupMapPositionChanged(
    MapCamera camera,
    bool hasGesture,
  ) {
    if (!hasGesture) return;

    final center = camera.center;
    pickupSettleDebounce?.cancel();

    if (!pickupMapMoving) {
      pickupReverseSerial++;
      setState(() {
        pickupMapMoving = true;
        selectedPoint = null;
        resolvingPickup = false;
        pickup = PickedLocation(
          label: 'Punto seleccionado',
          latitude: center.latitude,
          longitude: center.longitude,
        );
      });
    } else {
      pickup = PickedLocation(
        label: pickup.label == 'Buscando dirección…'
            ? 'Punto seleccionado'
            : pickup.label,
        latitude: center.latitude,
        longitude: center.longitude,
      );
    }

    pickupSettleDebounce = Timer(const Duration(milliseconds: 420), () {
      if (!mounted) return;
      LatLng target;
      try {
        target = mapController.camera.center;
      } catch (_) {
        target = LatLng(pickup.latitude, pickup.longitude);
      }
      setState(() {
        pickup = PickedLocation(
          label: 'Punto seleccionado',
          latitude: target.latitude,
          longitude: target.longitude,
        );
        pickupMapMoving = false;
      });
      unawaited(_snapToNearest(target));
    });
  }

  Future<void> _loadStreetPoints() async {
    final center = limitCenter;
    if (mounted) setState(() => loadingPoints = true);
    final all = await StreetCorners.around(center);
    if (!mounted || center != limitCenter) return;
    const distance = Distance();
    setState(() {
      loadingPoints = false;
      streetPoints = [
        for (final p in all)
          if (distance(center, p.point) <= _pickupLimitMeters) p,
      ];
    });
  }

  void _showLimitMessage() {
    limitMessageTimer?.cancel();
    setState(() {
      limitMessage =
          'Puedes mover el punto hasta 200 m de tu ubicación.';
    });
    limitMessageTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => limitMessage = null);
    });
  }

  // El punto de partida nunca queda dentro de un edificio: al soltar salta al
  // punto fijo más cercano sobre la calle, siempre a 200 m o menos de ti. Si el
  // mapa no tiene calles cerca, la persona lo pone a mano.
  Future<void> _snapToNearest(LatLng target) async {
    final serial = pickupReverseSerial;
    const distance = Distance();
    var point = target;
    if (distance(limitCenter, point) > _pickupLimitMeters) {
      final bearing = distance.bearing(limitCenter, point);
      point = distance.offset(limitCenter, _pickupLimitMeters - 5, bearing);
      _showLimitMessage();
    }
    if (streetPoints.isEmpty) await _loadStreetPoints();
    if (!mounted || serial != pickupReverseSerial || pickupMapMoving) return;
    final nearest = StreetCorners.nearest(point, streetPoints);
    if (nearest != null) {
      _selectPoint(nearest);
      return;
    }
    if (point != target) _moveMap(point);
    final known = LatLng(pickup.latitude, pickup.longitude) == point &&
        !isExpressPlaceholderAddress(pickup.label);
    if (known) return;
    setState(() {
      pickup = PickedLocation(
        label: 'Punto seleccionado',
        latitude: point.latitude,
        longitude: point.longitude,
      );
    });
    unawaited(_resolvePickupAddress(point: point, force: true));
  }

  void _moveMap(LatLng point) {
    var zoom = 17.0;
    try {
      zoom = mapController.camera.zoom;
    } catch (_) {}
    mapController.move(point, zoom);
  }

  void _selectPoint(StreetPoint point) {
    pickupSettleDebounce?.cancel();
    pickupReverseSerial++;
    _moveMap(point.point);
    final address = point.address;
    setState(() {
      selectedPoint = point;
      pickupMapMoving = false;
      resolvingPickup = false;
      pickup = PickedLocation(
        label: address ?? 'Punto seleccionado',
        latitude: point.point.latitude,
        longitude: point.point.longitude,
      );
    });
    // Mapbox no tiene el nombre de esa calle: se busca la dirección.
    if (address == null) {
      unawaited(_resolvePickupAddress(point: point.point, force: true));
    }
  }

  ConfirmedPickup _confirmed() => ConfirmedPickup(
        label: pickup.label,
        latitude: pickup.latitude,
        longitude: pickup.longitude,
        pointKind: !limitFromDevice
            ? 'place'
            : selectedPoint == null
                ? 'manual'
                : selectedPoint!.corner
                    ? 'corner'
                    : 'mid_block',
        deviceLatitude: limitFromDevice ? limitCenter.latitude : null,
        deviceLongitude: limitFromDevice ? limitCenter.longitude : null,
      );

  @override
  void dispose() {
    pickupSettleDebounce?.cancel();
    limitMessageTimer?.cancel();
    mapController.dispose();
    super.dispose();
  }

  Future<void> _changePickup() async {
    final result = await Navigator.push<PickedLocation>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          title: widget.parcel ? 'Punto de recogida' : 'Punto de encuentro',
          parcelPickup: widget.parcel,
          countryCode: widget.countryCode,
          zoneCenter: widget.zoneCenter,
          zoneRadiusKm: widget.zoneRadiusKm,
          initialLabel: pickup.label,
          initialLatitude: pickup.latitude,
          initialLongitude: pickup.longitude,
        ),
      ),
    );
    if (result == null || !mounted) return;
    final chosen = LatLng(result.latitude, result.longitude);
    if (const Distance()(limitCenter, chosen) > _pickupLimitMeters) {
      if (!widget.searchAnywhere) {
        _showLimitMessage();
        return;
      }
      limitCenter = chosen;
      limitFromDevice = false;
      streetPoints = const [];
    }
    setState(() {
      pickup = result;
      pickupAnchor = chosen;
      selectedPoint = null;
      pickupMapMoving = false;
    });
    mapController.move(pickupAnchor, 17);
    unawaited(_snapToNearest(pickupAnchor));
  }

  Future<void> _centerPickupOnCurrentLocation() async {
    if (locatingPickup) return;
    setState(() => locatingPickup = true);

    try {
      final position = await locationService.currentPosition();
      final point = LatLng(position.latitude, position.longitude);
      if (!mounted) return;

      setState(() {
        pickup = PickedLocation(
          label: 'Mi ubicación actual',
          latitude: position.latitude,
          longitude: position.longitude,
        );
        pickupAnchor = point;
        limitCenter = point;
        limitFromDevice = true;
        streetPoints = const [];
        selectedPoint = null;
        pickupMapMoving = false;
        resolvingPickup = false;
      });

      mapController.move(point, 17);
      await _snapToNearest(point);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo obtener tu ubicación actual. Revisa el GPS y el permiso de ubicación.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => locatingPickup = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final point = LatLng(pickup.latitude, pickup.longitude);
    final dark = Theme.of(context).brightness == Brightness.dark ||
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final surface = dark ? _expressDarkSurface : Colors.white;
    final meters = const Distance()(limitCenter, point).round();
    final parcel = widget.parcel;
    final busy = pickupMapMoving || resolvingPickup || loadingPoints;
    final kind = selectedPoint?.kind;
    final borderColor =
        dark ? _expressDarkBorder : PassengerPalette.line;
    final textColor = dark ? Colors.white : PassengerPalette.ink;
    final muted = PassengerPalette.muted(context);
    // Con más contenido la hoja es más alta: el centro del mapa sube para que
    // no tape el marcador.
    final mapBottom = widget.extra == null ? 0.0 : 240.0;

    return Scaffold(
      backgroundColor: surface,
      body: Stack(
        children: [
          Positioned.fill(
            bottom: mapBottom,
            child: FlutterMap(
              mapController: mapController,
              options: MapOptions(
                initialCenter: point,
                initialZoom: 17,
                // Más allá no hay más detalle en el mapa: solo se vería borroso.
                maxZoom: 19.5,
                onPositionChanged: (camera, hasGesture) =>
                    _onPickupMapPositionChanged(camera, hasGesture),
              ),
              children: [
                ExpressBaseTileLayer(
                  key: ValueKey<String>(
                    dark ? 'pickup-map-dark' : 'pickup-map-light',
                  ),
                  tileBuilder: dark ? darkModeTileBuilder : null,
                ),
                if (widget.nearby != null)
                  NearbyWatch(
                    controller: widget.nearby!,
                    child: NearbyMarkersLayer(
                      controller: widget.nearby!,
                      showMe: false,
                    ),
                  ),
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: limitCenter,
                      radius: _pickupLimitMeters,
                      useRadiusInMeter: true,
                      color: _expressBlue.withValues(alpha: .06),
                      borderColor: _expressBlue.withValues(alpha: .55),
                      borderStrokeWidth: 2,
                    ),
                  ],
                ),
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: [limitCenter, point],
                      color: _expressBlue,
                      strokeWidth: 2.5,
                      pattern: StrokePattern.dashed(segments: const [3, 5]),
                    ),
                  ],
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: limitCenter,
                      width: 22,
                      height: 22,
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _expressBlue,
                          border: Border.all(
                            color: _expressBlue.withValues(alpha: .25),
                            width: 5,
                            strokeAlign: BorderSide.strokeAlignOutside,
                          ),
                        ),
                      ),
                    ),
                    for (final (i, p) in streetPoints.indexed)
                      Marker(
                        point: p.point,
                        width: 36,
                        height: 36,
                        child: Semantics(
                          button: true,
                          label: '${p.kind}. ${p.address ?? ''}',
                          child: GestureDetector(
                            key: ValueKey('pickup-point-$i'),
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _selectPoint(p),
                            child: Center(
                              child: Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white,
                                  border: Border.all(
                                    color: _expressBlue,
                                    width: 2.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const ExpressMapAttribution(),
              ],
            ),
          ),
          if (limitMessage != null)
            Positioned(
              left: 18,
              right: 18,
              top: 84,
              child: SafeArea(
                bottom: false,
                child: Material(
                  color: PassengerPalette.blueDark,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      limitMessage!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Positioned.fill(
            bottom: mapBottom,
            child: IgnorePointer(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // La punta del marcador queda en el centro exacto.
                  Transform.translate(
                    offset: Offset(0, pickupMapMoving ? -34 : -27),
                    child: const _CenterPin(),
                  ),
                  if (!busy)
                    Transform.translate(
                      offset: const Offset(0, -76),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: PassengerPalette.blueDark,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          [
                            parcel ? 'Recogida' : 'Inicio de viaje',
                            if (kind != null) kind,
                          ].join(' · '),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 18,
            top: 18,
            child: SafeArea(
              bottom: false,
              child: Material(
                color: surface,
                elevation: 6,
                shape: const CircleBorder(),
                child: IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.arrow_back_rounded, color: textColor),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 14, bottom: 14),
                  child: FloatingActionButton.small(
                    heroTag: 'pickup-center',
                    tooltip: 'Mi ubicación',
                    shape: const CircleBorder(),
                    backgroundColor: surface,
                    foregroundColor: textColor,
                    elevation: 4,
                    onPressed: locatingPickup
                        ? null
                        : _centerPickupOnCurrentLocation,
                    child: locatingPickup
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location_rounded),
                  ),
                ),
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(20)),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x26000000),
                        blurRadius: 24,
                        offset: Offset(0, -6),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              const SizedBox(width: 48),
                              Expanded(
                                child: Text(
                                  parcel
                                      ? 'Confirma el punto de recogida'
                                      : 'Confirma el punto de partida',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              IconButton(
                                key: const ValueKey('pickup-search'),
                                tooltip: 'Buscar dirección',
                                onPressed: busy ? null : _changePickup,
                                icon: Icon(Icons.search_rounded,
                                    color: textColor),
                              ),
                            ],
                          ),
                          Text(
                            parcel
                                ? 'El repartidor recoge el paquete en la calle'
                                : 'El conductor te espera en la calle',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: muted, fontSize: 13),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: borderColor),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  busy ? 'Buscando dirección…' : pickup.label,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: textColor, fontSize: 15),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  kind == null
                                      ? 'A $meters m de ti'
                                      : '$kind · a $meters m de ti',
                                  style:
                                      TextStyle(color: muted, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          if (widget.extra != null) widget.extra!,
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            height: 56,
                            child: FilledButton(
                              key: const ValueKey('pickup-confirm'),
                              onPressed: busy
                                  ? null
                                  : () async {
                                      final check = widget.beforeConfirm;
                                      if (check != null &&
                                          !await check(context)) return;
                                      if (!context.mounted) return;
                                      Navigator.pop(context, _confirmed());
                                    },
                              style: FilledButton.styleFrom(
                                backgroundColor: _expressBlue,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(28),
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              child: Text(widget.confirmText ??
                                  (parcel
                                      ? 'Solicitar ${parcelNoun()}'
                                      : 'Confirma el inicio de viaje')),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// True si el lugar de Photon está en el país indicado. Sin país, no filtra.
/// Photon devuelve `countrycode` en ISO 2 (BO, CL...), en mayúsculas.
bool expressPhotonInCountry(Map<String, dynamic> properties, String? countryCode) {
  final wanted = countryCode?.trim().toUpperCase() ?? '';
  if (wanted.isEmpty) return true;
  final resultCountry = properties['countrycode']?.toString().trim().toUpperCase() ?? '';
  // Sin código de país en el resultado no se puede probar: se descarta.
  return resultCountry == wanted;
}

/// True si el punto está dentro del radio (km) de la zona de servicio.
bool expressInsideZone({
  required double latitude,
  required double longitude,
  required LatLng center,
  required double radiusKm,
}) {
  final meters = Distance().as(
    LengthUnit.Meter,
    center,
    LatLng(latitude, longitude),
  );
  return meters <= radiusKm * 1000;
}

class _PlanResult {
  final PickedLocation? origin;
  final PickedLocation? destination;
  final bool originChanged;
  final bool fixOnMap;
  const _PlanResult({
    this.origin,
    this.destination,
    this.originChanged = false,
    this.fixOnMap = false,
  });
}

/// Sube desde abajo en 0,35 s.
class _SlideUpRoute<T> extends PageRouteBuilder<T> {
  _SlideUpRoute({required WidgetBuilder builder})
      : super(
          pageBuilder: (context, _, __) => builder(context),
          transitionDuration: const Duration(milliseconds: 350),
          reverseTransitionDuration: const Duration(milliseconds: 250),
          transitionsBuilder: (context, animation, _, child) =>
              MediaQuery.disableAnimationsOf(context)
                  ? child
                  : SlideTransition(
                      position: Tween(
                        begin: const Offset(0, 1),
                        end: Offset.zero,
                      ).animate(CurvedAnimation(
                        parent: animation,
                        curve: Curves.easeOutCubic,
                      )),
                      child: child,
                    ),
        );
}

class _PlanTripSheet extends StatefulWidget {
  final LocationPlanField field;
  final bool singleField;
  final bool parcel;
  final PickedLocation? origin;
  final String? originLabel;
  final Future<PickedLocation?> Function(PickedLocation? origin) pickOrigin;
  final PickedLocation? destination;
  final Future<List<_PlaceSuggestion>> Function(String query) search;
  final String Function(Object error) describeError;

  const _PlanTripSheet({
    required this.field,
    required this.singleField,
    required this.parcel,
    required this.origin,
    required this.originLabel,
    required this.pickOrigin,
    required this.destination,
    required this.search,
    required this.describeError,
  });

  @override
  State<_PlanTripSheet> createState() => _PlanTripSheetState();
}

class _PlanTripSheetState extends State<_PlanTripSheet> {
  late LocationPlanField _field = widget.field;
  late PickedLocation? _origin = widget.origin;
  late PickedLocation? _destination = widget.destination;
  late String? _originLabel = widget.originLabel;
  bool _originChanged = false;
  final _originText = TextEditingController();
  final _destinationText = TextEditingController();
  final _originFocus = FocusNode();
  final _destinationFocus = FocusNode();
  Timer? _debounce;
  int _serial = 0;
  bool _searching = false;
  bool _searched = false;
  String? _error;
  List<_PlaceSuggestion> _results = const [];

  bool get _editingOrigin => _field == LocationPlanField.origin;

  @override
  void initState() {
    super.initState();
    _fillTexts();
    _originFocus.addListener(() => _onFocus(LocationPlanField.origin));
    _destinationFocus
        .addListener(() => _onFocus(LocationPlanField.destination));
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus(_field));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _originText.dispose();
    _destinationText.dispose();
    _originFocus.dispose();
    _destinationFocus.dispose();
    super.dispose();
  }

  void _fillTexts() {
    _originText.text = _originLabel ?? _origin?.label ?? '';
    _destinationText.text = _destination?.label ?? '';
  }

  void _focus(LocationPlanField field) {
    if (!mounted) return;
    final origin = field == LocationPlanField.origin;
    final text = origin ? _originText : _destinationText;
    text.selection =
        TextSelection(baseOffset: 0, extentOffset: text.text.length);
    (origin ? _originFocus : _destinationFocus).requestFocus();
  }

  void _onFocus(LocationPlanField field) {
    final node = field == LocationPlanField.origin
        ? _originFocus
        : _destinationFocus;
    if (!node.hasFocus || field == _field) return;
    setState(() {
      _field = field;
      _resetResults();
    });
  }

  void _resetResults() {
    _debounce?.cancel();
    _serial++;
    _results = const [];
    _searching = false;
    _searched = false;
    _error = null;
  }

  void _changed(String value) {
    final query = value.trim();
    setState(_resetResults);
    if (query.length < 2) return;
    _debounce = Timer(
      const Duration(milliseconds: 850),
      () => unawaited(_search(query)),
    );
  }

  Future<void> _search(String query) async {
    if (query.length < 2) return;
    _debounce?.cancel();
    final serial = ++_serial;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final found = await widget.search(query);
      if (!mounted || serial != _serial) return;
      setState(() {
        _results = found;
        _searched = true;
        _searching = false;
      });
    } catch (error) {
      if (!mounted || serial != _serial) return;
      setState(() {
        _error = widget.describeError(error);
        _searching = false;
      });
    }
  }

  Future<void> _fixOnMap() async {
    if (widget.singleField || !_editingOrigin) {
      _close(fixOnMap: true);
      return;
    }
    final picked = await widget.pickOrigin(_origin);
    if (picked != null && mounted) _apply(picked);
  }

  void _select(_PlaceSuggestion place) => _apply(PickedLocation(
        label: place.label,
        latitude: place.latitude,
        longitude: place.longitude,
      ));

  void _apply(PickedLocation picked) {
    if (_editingOrigin) {
      _origin = picked;
      _originLabel = null;
      _originChanged = true;
    } else {
      _destination = picked;
    }
    _finishOrContinue();
  }

  /// Con origen y destino se sigue; si falta uno, el foco pasa a ese campo.
  void _finishOrContinue() {
    if (widget.singleField || (_origin != null && _destination != null)) {
      _close();
      return;
    }
    setState(() {
      _resetResults();
      _fillTexts();
      _field = _origin == null
          ? LocationPlanField.origin
          : LocationPlanField.destination;
    });
    _focus(_field);
  }

  void _close({bool fixOnMap = false}) => Navigator.pop(
        context,
        _PlanResult(
          origin: _origin,
          destination: _destination,
          originChanged: _originChanged,
          fixOnMap: fixOnMap,
        ),
      );

  void _swap() {
    final origin = _origin;
    setState(() {
      _origin = _destination;
      _destination = origin == null
          ? null
          : PickedLocation(
              label: _originLabel ?? origin.label,
              latitude: origin.latitude,
              longitude: origin.longitude,
            );
      _originLabel = null;
      _originChanged = _origin != null;
      _resetResults();
      _fillTexts();
    });
    if (_origin == null) _focus(LocationPlanField.origin);
  }

  Widget _input(LocationPlanField field) {
    final origin = field == LocationPlanField.origin;
    final active = field == _field;
    return TextField(
      controller: origin ? _originText : _destinationText,
      focusNode: origin ? _originFocus : _destinationFocus,
      onChanged: _changed,
      onSubmitted: (value) => unawaited(_search(value.trim())),
      textInputAction: TextInputAction.search,
      style: TextStyle(
        fontSize: 16,
        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
        color: PassengerPalette.text(context),
      ),
      decoration: InputDecoration(
        hintText: origin
            ? (widget.parcel ? '¿Dónde retiramos?' : '¿Dónde te recogemos?')
            : (widget.parcel ? parcelWhereTo() : '¿A dónde vas?'),
        hintStyle: TextStyle(color: PassengerPalette.muted(context)),
        isDense: true,
        filled: true,
        fillColor: active
            ? PassengerPalette.accentSoft(context)
            : Colors.transparent,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _box(BuildContext context) {
    final accent = PassengerPalette.accent(context);
    final both = !widget.singleField;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(
        color: PassengerPalette.surface(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent, width: 2),
      ),
      child: Row(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (both || _editingOrigin)
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: accent, width: 3),
                  ),
                ),
              if (both)
                Container(
                  width: 2,
                  height: 34,
                  margin: const EdgeInsets.symmetric(vertical: 3),
                  color: accent,
                ),
              if (both || !_editingOrigin)
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (both || _editingOrigin) _input(LocationPlanField.origin),
                if (both)
                  Divider(
                      height: 7,
                      thickness: 1,
                      color: PassengerPalette.border(context)),
                if (both || !_editingOrigin)
                  _input(LocationPlanField.destination),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row({
    required IconData icon,
    required String title,
    String? subtitle,
    bool action = false,
    required VoidCallback onTap,
  }) {
    final accent = PassengerPalette.accent(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        child: Row(
          children: [
            CircleAvatar(
              radius: 19,
              backgroundColor: action
                  ? PassengerPalette.accentSoft(context)
                  : PassengerPalette.soft(context),
              child: Icon(icon,
                  size: 20,
                  color: action ? accent : PassengerPalette.text(context)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: action ? FontWeight.w700 : FontWeight.w600,
                      color: action ? accent : PassengerPalette.text(context),
                    ),
                  ),
                  if (subtitle != null && subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13, color: PassengerPalette.muted(context)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = PassengerPalette.accent(context);
    final changing = widget.parcel
        ? (_editingOrigin
            ? 'Cambiando dónde retiramos'
            : 'Cambiando dónde entregamos')
        : (_editingOrigin ? 'Cambiando el origen' : 'Cambiando el destino');
    return Scaffold(
      backgroundColor: PassengerPalette.surface(context),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 18, 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Cerrar',
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 44),
                    onPressed: () => Navigator.maybePop(context),
                    icon: Icon(Icons.arrow_back_rounded,
                        color: PassengerPalette.text(context)),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      widget.singleField
                          ? 'Buscar dirección'
                          : widget.parcel
                              ? 'Planifica tu ${parcelNoun()}'
                              : 'Planifica tu viaje',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: PassengerPalette.text(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 10, 0),
              child: Row(
                children: [
                  Expanded(child: _box(context)),
                  if (!widget.singleField) ...[
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Intercambiar origen y destino',
                      constraints:
                          const BoxConstraints(minWidth: 44, minHeight: 44),
                      style: IconButton.styleFrom(
                        backgroundColor: PassengerPalette.soft(context),
                        foregroundColor: PassengerPalette.text(context),
                      ),
                      onPressed: _swap,
                      icon: const Icon(Icons.swap_vert_rounded, size: 22),
                    ),
                  ],
                ],
              ),
            ),
            if (!widget.singleField)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                child: Text(
                  changing,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            const SizedBox(height: 6),
            SizedBox(
              height: 2,
              child: _searching
                  ? LinearProgressIndicator(minHeight: 2, color: accent)
                  : null,
            ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  for (final place in _results)
                    _row(
                      icon: Icons.location_on_outlined,
                      title: place.label.split(', ').first,
                      subtitle: place.label.split(', ').skip(1).join(', '),
                      onTap: () => _select(place),
                    ),
                  if (_error != null || (_searched && _results.isEmpty))
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
                      child: Text(
                        _error ??
                            'Sin resultados. Prueba con otra dirección o fíjala en el mapa.',
                        style: TextStyle(
                            fontSize: 14,
                            color: PassengerPalette.muted(context)),
                      ),
                    ),
                  if (_origin != null && _destination != null &&
                      _originChanged && _results.isEmpty && !_searching)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
                      child: SizedBox(
                        height: 52,
                        child: FilledButton(
                          onPressed: _close,
                          style: FilledButton.styleFrom(
                            backgroundColor: _expressBlue,
                            foregroundColor: Colors.white,
                            shape: const StadiumBorder(),
                          ),
                          child: const Text('Continuar'),
                        ),
                      ),
                    ),
                  _row(
                    icon: Icons.my_location_rounded,
                    title: 'Fijar en el mapa',
                    action: true,
                    onTap: () => unawaited(_fixOnMap()),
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

/// Se pegó un punto (código o coordenadas) que cae fuera de la zona.
class _PastedOutsideZone implements Exception {
  const _PastedOutsideZone();
}
