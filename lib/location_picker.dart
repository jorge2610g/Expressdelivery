import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'location_service.dart';
import 'map_provider.dart';
import 'map_vehicle_marker.dart' show SquarePointPin;
import 'street_corners.dart';
import 'location_permission_disclosure.dart';

const Color _expressBlue = Color(0xFF0B57D0);
const Color _expressDarkSurface = Color(0xFF141414);
const Color _expressDarkSoft = Color(0xFF1E1E1E);
const Color _expressDarkBorder = Color(0xFF343434);
const Color _expressMutedDark = Color(0xFFAAB0BA);
const Color _expressMutedLight = Color(0xFF667085);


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

  const LocationPickerPage({
    super.key,
    required this.title,
    this.countryCode,
    this.zoneCenter,
    this.zoneRadiusKm,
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
  final searchController = TextEditingController();
  final searchFocus = FocusNode();

  LatLng? selected;
  bool locating = false;
  bool searching = false;
  bool reverseGeocoding = false;
  // Evita dos confirmaciones seguidas (dos pop dejan la pantalla en negro).
  bool confirming = false;
  bool draggingPin = false;
  bool mapMoving = false;
  bool guidedMoveInProgress = false;
  bool showMoveTutorial = false;
  // La búsqueda se abre al tocar el campo de dirección de la hoja inferior.
  bool searchOpen = false;
  String? error;
  LatLng? dragOrigin;
  LatLng? centerHint;

  Timer? searchDebounce;
  Timer? mapSettleDebounce;
  int searchSerial = 0;
  int reverseSerial = 0;
  List<_PlaceSuggestion> suggestions = const [];

  @override
  void initState() {
    super.initState();
    labelController = TextEditingController(text: widget.initialLabel ?? '');
    searchFocus.addListener(_handleSearchFocus);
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
      if (labelController.text.trim().isEmpty) {
        labelController.text = 'Mi ubicación actual';
      }
    } else {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _useCurrentLocation(silent: true),
      );
    }
  }

  void _handleSearchFocus() {
    if (!searchFocus.hasFocus) return;
    final query = searchController.text.trim();
    if (query.length >= 2) _queueSuggestions(query);
  }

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
        labelController.text = 'Mi ubicación actual';
        suggestions = const [];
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
    final lat = widget.forbiddenLatitude;
    final lng = widget.forbiddenLongitude;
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
      suggestions = const [];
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

  void _queueSuggestions(String value) {
    searchDebounce?.cancel();
    final query = value.trim();

    if (mounted) {
      setState(() {
        if (error != null && query.isNotEmpty) error = null;
      });
    }

    if (query.length < 2) {
      if (suggestions.isNotEmpty) {
        setState(() => suggestions = const []);
      }
      return;
    }

    searchDebounce = Timer(const Duration(milliseconds: 850), () {
      _loadSuggestions(query);
    });
  }

  // En OpenStreetMap casi no hay números de casa: «Fresia 2039» no existe y no
  // devolvía nada. Si no hay resultados con el número, se busca la calle sola y
  // se le deja el número que escribió el usuario.
  Future<List<_PlaceSuggestion>> _fetchSuggestions(String query) async {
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

  Future<void> _loadSuggestions(String query) async {
    final requestId = ++searchSerial;
    if (mounted) {
      setState(() {
        searching = true;
        error = null;
      });
    }

    try {
      final results = await _fetchSuggestions(query);
      if (!mounted || requestId != searchSerial) return;
      setState(() {
        suggestions = results;
        if (results.isEmpty) {
          error = 'No encontramos coincidencias para esa búsqueda.';
        }
      });
    } catch (e) {
      if (!mounted || requestId != searchSerial) return;
      setState(() => error = _friendlyLocationError(e));
    } finally {
      if (mounted && requestId == searchSerial) {
        setState(() => searching = false);
      }
    }
  }

  Future<void> _searchAddress() async {
    final query = searchController.text.trim();
    if (query.isEmpty || searching) return;

    setState(() {
      searching = true;
      error = null;
    });

    try {
      final results = await _fetchSuggestions(query);
      if (!mounted) return;

      setState(() {
        suggestions = results;
        if (results.isEmpty) {
          error = 'No encontramos esa dirección.';
        }
      });
      if (results.isNotEmpty) {
        searchFocus.requestFocus();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => error = _friendlyLocationError(e));
    } finally {
      if (mounted) setState(() => searching = false);
    }
  }

  void _selectSuggestion(_PlaceSuggestion place) {
    final point = LatLng(place.latitude, place.longitude);
    setState(() {
      selected = point;
      labelController.text = place.label;
      // La dirección elegida queda en la tarjeta de abajo. El campo se limpia
      // para que la siguiente búsqueda no se mezcle con el texto anterior: si
      // no, Photon devuelve de nuevo la misma calle y el mapa no cambia.
      searchController.clear();
      suggestions = const [];
      searchOpen = false;
      error = null;
    });
    mapController.move(point, 17);
    FocusScope.of(context).unfocus();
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
    // En cuanto se mueve el mapa, manda el pin del centro; no dejes el teclado
    // de búsqueda capturando el gesto ni exijas escribir una dirección.
    if (hasGesture && searchFocus.hasFocus) {
      searchFocus.unfocus();
    }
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
        suggestions = const [];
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
      suggestions = const [];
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
    searchDebounce?.cancel();
    mapSettleDebounce?.cancel();
    searchFocus.removeListener(_handleSearchFocus);
    labelController.dispose();
    searchController.dispose();
    searchFocus.dispose();
    mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final initialCenter =
        selected ?? centerHint ?? const LatLng(-14.8333, -64.9000);
    final inheritedBrightness = Theme.of(context).brightness;
    final darkMap = inheritedBrightness == Brightness.dark ||
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final surface = darkMap ? const Color(0xFF141414) : Colors.white;
    final textColor = darkMap ? Colors.white : const Color(0xFF0F172A);
    final mutedColor =
        darkMap ? const Color(0xFFAAB0BA) : const Color(0xFF667085);
    final borderColor =
        darkMap ? const Color(0xFF3B3B3B) : const Color(0xFFE2E7EE);
    final destinationMode =
        widget.title.contains('dónde') || widget.title.contains('destino');
    // La lista no depende del foco: en el teléfono, al tocar una sugerencia el
    // teclado se cierra y el campo pierde el foco antes de que termine el
    // toque, y la lista desaparecía sin seleccionar nada.
    final addressSearchActive =
        (searchFocus.hasFocus && MediaQuery.viewInsetsOf(context).bottom > 0) ||
            suggestions.isNotEmpty ||
            searching;
    final bottomTitle =
        destinationMode ? 'Fija tu destino' : 'Fija el punto de encuentro';
    final addressText = labelController.text.trim();
    final hasAddress = selected != null &&
        addressText.isNotEmpty &&
        addressText != 'Buscando dirección…';
    // Sin punto/dirección válida el botón principal abre la búsqueda.
    final needsSearch = !hasAddress && !_addressBusy;
    final confirmLabel = needsSearch
        ? (destinationMode ? 'Buscar destino' : 'Buscar dirección')
        : destinationMode
            ? 'Confirmar destino'
            : 'Confirmar punto de encuentro';
    final showSearchBar = searchOpen || suggestions.isNotEmpty || searching;

    void focusSearch() {
      setState(() => searchOpen = true);
      searchController.text = labelController.text;
      searchController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: searchController.text.length,
      );
      searchFocus.requestFocus();
    }

    void closeSearch() {
      searchDebounce?.cancel();
      searchFocus.unfocus();
      searchController.clear();
      setState(() {
        searchOpen = false;
        suggestions = const [];
        searching = false;
        searchSerial++;
      });
    }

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
          if (!showSearchBar)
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
          if (showSearchBar)
          Positioned(
            left: 18,
            right: 18,
            top: 14,
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Material(
                    elevation: 4,
                    shadowColor: const Color(0x1F000000),
                    borderRadius: BorderRadius.circular(20),
                    color: surface,
                    child: Container(
                      height: 60,
                      padding: const EdgeInsets.fromLTRB(9, 6, 7, 6),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Volver',
                            onPressed: closeSearch,
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            icon: Icon(
                              Icons.arrow_back_rounded,
                              color: textColor,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              focusNode: searchFocus,
                              autofocus: true,
                              controller: searchController,
                              textInputAction: TextInputAction.search,
                              style: TextStyle(
                                color: textColor,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                              onChanged: _queueSuggestions,
                              onSubmitted: (_) => _searchAddress(),
                              decoration: InputDecoration(
                                hintText: 'Buscar dirección o lugar',
                                hintStyle: TextStyle(
                                  color: mutedColor,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                ),
                                border: InputBorder.none,
                                filled: false,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton.filled(
                            tooltip: 'Buscar',
                            onPressed: searching ? null : _searchAddress,
                            style: IconButton.styleFrom(
                              backgroundColor: _expressBlue,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor:
                                  _expressBlue.withValues(alpha: .55),
                              disabledForegroundColor: Colors.white,
                            ),
                            icon: searching
                                ? const SizedBox.square(
                                    dimension: 17,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.search_rounded,
                                    size: 22,
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (suggestions.isNotEmpty || searching)
                    Container(
                      margin: const EdgeInsets.only(top: 8),
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: borderColor),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1A000000),
                            blurRadius: 18,
                            offset: Offset(0, 8),
                          ),
                        ],
                      ),
                      constraints: const BoxConstraints(maxHeight: 260),
                      child: searching && suggestions.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(18),
                              child: Row(
                                children: [
                                  const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    'Buscando lugares cercanos…',
                                    style: TextStyle(
                                      color: mutedColor,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              itemCount: suggestions.length,
                              separatorBuilder: (_, __) =>
                                  Divider(height: 1, color: borderColor),
                              itemBuilder: (context, index) {
                                final place = suggestions[index];
                                return ListTile(
                                  dense: true,
                                  leading: Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color:
                                          _expressBlue.withValues(alpha: .10),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(
                                      Icons.location_on_outlined,
                                      color: _expressBlue,
                                      size: 20,
                                    ),
                                  ),
                                  title: Text(
                                    place.label,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: textColor,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  onTap: () => _selectSuggestion(place),
                                );
                              },
                            ),
                    ),
                ],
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
          if (!addressSearchActive && !showSearchBar)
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
                                width: 52,
                                height: 52,
                                child: locating
                                    ? const Padding(
                                        padding: EdgeInsets.all(16),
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
                                  fontSize: 22,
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
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: focusSearch,
                                  child: Container(
                                    height: 56,
                                    padding:
                                        const EdgeInsets.symmetric(horizontal: 14),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: borderColor),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 12,
                                          height: 12,
                                          decoration: BoxDecoration(
                                            color: textColor,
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
                                                    : destinationMode
                                                        ? '¿A dónde vas?'
                                                        : '¿Dónde te recogemos?',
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
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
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
          width: 40,
          height: 40,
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
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        Container(width: 3, height: 20, color: _expressBlue),
      ],
    );
  }
}

class PickupConfirmationPage extends StatefulWidget {
  final PickedLocation initial;

  /// Último paso antes de buscar conductor (p. ej. verificar el documento). Si devuelve false, el
  /// pasajero se queda en esta pantalla.
  final Future<bool> Function(BuildContext context)? beforeConfirm;

  const PickupConfirmationPage({
    super.key,
    required this.initial,
    this.beforeConfirm,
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
  List<LatLng> cornerDots = const [];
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
    unawaited(_loadCornerDots());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _resolvePickupAddress();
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
      unawaited(_snapPickupToCorner(target));
    });
  }

  Future<void> _loadCornerDots() async {
    final center = limitCenter;
    final all = await StreetCorners.around(center);
    if (!mounted || center != limitCenter) return;
    const distance = Distance();
    setState(() {
      cornerDots = all
          .where((c) => distance(center, c) <= _pickupLimitMeters)
          .toList();
    });
  }

  void _showLimitMessage() {
    limitMessageTimer?.cancel();
    setState(() {
      limitMessage =
          'Tu punto de abordaje no puede estar a más de 200 metros de tu ubicación.';
    });
    limitMessageTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => limitMessage = null);
    });
  }

  // El vehículo no puede entrar a media cuadra: al soltar, el punto se pega a
  // la esquina más cercana (hasta 70 m). Sin datos de calles queda donde está.
  // Además nunca queda a más de 200 m de tu ubicación.
  Future<void> _snapPickupToCorner(LatLng target) async {
    final serial = pickupReverseSerial;
    const distance = Distance();
    var point = target;
    var clamped = false;
    if (distance(limitCenter, point) > _pickupLimitMeters) {
      final bearing = distance.bearing(limitCenter, point);
      point = distance.offset(limitCenter, _pickupLimitMeters - 5, bearing);
      clamped = true;
      _showLimitMessage();
    }
    if (cornerDots.isEmpty) await _loadCornerDots();
    if (!mounted || serial != pickupReverseSerial || pickupMapMoving) return;
    final corner = StreetCorners.nearest(point, cornerDots);
    final dest = corner ?? (clamped ? point : null);
    if (dest == null) {
      _resolvePickupAddress(point: target, force: true);
      return;
    }
    var zoom = 17.0;
    try {
      zoom = mapController.camera.zoom;
    } catch (_) {}
    mapController.move(dest, zoom);
    setState(() {
      pickup = PickedLocation(
        label: 'Punto seleccionado',
        latitude: dest.latitude,
        longitude: dest.longitude,
      );
    });
    _resolvePickupAddress(point: dest, force: true);
  }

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
          title: 'Punto de encuentro',
          initialLabel: pickup.label,
          initialLatitude: pickup.latitude,
          initialLongitude: pickup.longitude,
        ),
      ),
    );
    if (result == null || !mounted) return;
    if (const Distance()(limitCenter, LatLng(result.latitude, result.longitude)) >
        _pickupLimitMeters) {
      _showLimitMessage();
      return;
    }
    setState(() {
      pickup = result;
      pickupAnchor = LatLng(result.latitude, result.longitude);
      pickupMapMoving = false;
    });
    mapController.move(pickupAnchor, 17);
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
        cornerDots = const [];
        pickupMapMoving = false;
        resolvingPickup = false;
      });
      unawaited(_loadCornerDots());

      mapController.move(point, 17);
      await _resolvePickupAddress(point: point, force: true);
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
    final softSurface =
        dark ? _expressDarkSoft : const Color(0xFFF7F9FC);
    final borderColor =
        dark ? _expressDarkBorder : const Color(0xFFE2E7EE);
    final textColor = dark ? Colors.white : const Color(0xFF101828);
    final muted = dark ? _expressMutedDark : _expressMutedLight;

    return Scaffold(
      backgroundColor: surface,
      body: Stack(
        children: [
          Positioned.fill(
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
                MarkerLayer(
                  markers: [
                    for (final c in cornerDots)
                      Marker(
                        point: c,
                        width: 16,
                        height: 16,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFFD5D8E0),
                            border: Border.all(
                              color: const Color(0xFF8B91A0),
                              width: 2,
                            ),
                          ),
                          child: Center(
                            child: Container(
                              width: 5,
                              height: 5,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Color(0xFF111111),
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
                  color: const Color(0xFF111111),
                  borderRadius: BorderRadius.circular(14),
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
            child: IgnorePointer(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Transform.translate(
                    offset: const Offset(0, 4),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: pickupMapMoving ? 12 : 20,
                      height: pickupMapMoving ? 4 : 7,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(
                          alpha: pickupMapMoving ? .16 : .30,
                        ),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  Transform.translate(
                    offset: const Offset(0, -34),
                    child: AnimatedSlide(
                      offset: pickupMapMoving
                          ? const Offset(0, -.14)
                          : Offset.zero,
                      duration: const Duration(milliseconds: 170),
                      curve: Curves.easeOutCubic,
                      child: AnimatedScale(
                        scale: pickupMapMoving ? 1.06 : 1,
                        duration: const Duration(milliseconds: 150),
                        child: SquarePointPin(
                          icon: Icons.person_rounded,
                          dark: dark,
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
          // La dirección ya aparece en la tarjeta de abajo: la burbuja solo se
          // muestra mientras se ajusta el punto.
          if (pickupMapMoving || resolvingPickup)
          Align(
            // Más arriba del pin: antes el texto tapaba la punta del marcador.
            alignment: const Alignment(0, -.24),
            child: IgnorePointer(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 290),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x22000000),
                      blurRadius: 18,
                      offset: Offset(0, 7),
                    ),
                  ],
                ),
                child: Text(
                  pickupMapMoving || resolvingPickup
                      ? 'Ajustando punto de encuentro…'
                      : 'Aborda en ' + pickup.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 18,
            bottom: 290,
            child: FloatingActionButton.small(
              heroTag: 'pickup-center',
              backgroundColor: surface,
              foregroundColor: _expressBlue,
              elevation: 7,
              onPressed:
                  locatingPickup ? null : _centerPickupOnCurrentLocation,
              child: locatingPickup
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location_rounded),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: surface,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(30)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x26000000),
                    blurRadius: 32,
                    offset: Offset(0, -8),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 11, 24, 20),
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
                            color: dark
                                ? _expressDarkBorder
                                : const Color(0xFFD7DCE3),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                      const SizedBox(height: 17),
                      Text(
                        'Selecciona un punto de encuentro',
                        style: TextStyle(
                          color: textColor,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
                        decoration: BoxDecoration(
                          color: softSurface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: borderColor),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.my_location_rounded,
                              color: _expressBlue,
                              size: 22,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                pickupMapMoving || resolvingPickup
                                    ? 'Buscando dirección…'
                                    : pickup.label,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            TextButton(
                              onPressed:
                                  pickupMapMoving || resolvingPickup
                                      ? null
                                      : _changePickup,
                              style: TextButton.styleFrom(
                                foregroundColor:
                                    dark ? Colors.white : _expressBlue,
                                backgroundColor: dark
                                    ? const Color(0xFF262626)
                                    : const Color(0xFFEAF2FF),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: BorderSide(color: borderColor),
                                ),
                              ),
                              child: const Text(
                                'Cambiar',
                                style: TextStyle(fontWeight: FontWeight.w900),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Confirma dónde quieres que el conductor te recoja.',
                        style: TextStyle(
                          color: muted,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        height: 58,
                        child: FilledButton(
                          onPressed: pickupMapMoving || resolvingPickup
                              ? null
                              : () async {
                                  final check = widget.beforeConfirm;
                                  if (check != null && !await check(context)) return;
                                  if (!context.mounted) return;
                                  Navigator.pop(context, pickup);
                                },
                          style: FilledButton.styleFrom(
                            backgroundColor: _expressBlue,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                            ),
                          ),
                          child: const Text(
                            'Solicitar',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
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
