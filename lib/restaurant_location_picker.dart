import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'design/express_tokens.dart';
import 'map_provider.dart';
import 'restaurant_ui.dart';

typedef RestaurantLocationSaved = void Function(
    String address, double latitude, double longitude);

/// Buscador de dirección con sugerencias + mapa para fijar la ubicación real
/// (dirección, latitud y longitud) del local con `marketplace_merchant_set_location`.
class RestaurantLocationPicker extends StatefulWidget {
  const RestaurantLocationPicker({
    super.key,
    required this.merchantId,
    required this.countryCode,
    required this.canEdit,
    this.initialAddress,
    this.initialLatitude,
    this.initialLongitude,
    this.buttonLabel = 'Aceptar',
    this.successMessage = 'Ubicación actualizada',
    this.onSaved,
    this.placeholderMap = false,
  });

  final String merchantId;
  final String countryCode;
  final bool canEdit;
  final String? initialAddress;
  final double? initialLatitude;
  final double? initialLongitude;
  final String buttonLabel;
  final String successMessage;
  final RestaurantLocationSaved? onSaved;

  /// Solo pruebas y capturas: muestra un marcador de posición en vez del mapa.
  final bool placeholderMap;

  @override
  State<RestaurantLocationPicker> createState() =>
      _RestaurantLocationPickerState();
}

class _RestaurantLocationPickerState extends State<RestaurantLocationPicker> {
  final _address = TextEditingController();
  final _map = MapController();
  LatLng? _point;
  bool _saving = false;
  bool _changed = false;
  List<({String label, double latitude, double longitude})> _suggestions =
      const [];
  Timer? _searchTimer;
  int _searchRevision = 0;
  bool _searching = false;
  String? _searchNote;

  String get _country => widget.countryCode.toLowerCase();

  LatLng get _fallbackCenter => _country == 'cl'
      ? const LatLng(-20.2307, -70.1357)
      : const LatLng(-16.5, -68.15);

  @override
  void initState() {
    super.initState();
    _address.text = widget.initialAddress ?? '';
    final lat = widget.initialLatitude;
    final lng = widget.initialLongitude;
    _point = (lat != null && lng != null) ? LatLng(lat, lng) : null;
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _address.dispose();
    super.dispose();
  }

  void _onAddressChanged(String text) {
    if (!widget.canEdit) return;
    _searchTimer?.cancel();
    final query = text.trim();
    if (query.length < 3) {
      _searchRevision++;
      setState(() {
        _suggestions = const [];
        _searching = false;
        _searchNote = null;
      });
      return;
    }
    final revision = ++_searchRevision;
    setState(() {
      _searching = true;
      _searchNote = null;
    });
    _searchTimer = Timer(const Duration(milliseconds: 350), () async {
      List<({String label, double latitude, double longitude})> results =
          const [];
      try {
        results = await ExpressMapProvider.searchAddress(
            query: query,
            countryCode: _country,
            proximity: _point ?? _fallbackCenter);
      } catch (_) {}
      if (!mounted || revision != _searchRevision) return;
      setState(() {
        _suggestions = results;
        _searching = false;
        _searchNote = results.isEmpty
            ? 'No encontramos esa dirección. Prueba con otra escritura o toca el mapa para marcar el punto.'
            : null;
      });
    });
  }

  Future<void> _setPoint(LatLng point, {String? label}) async {
    _searchTimer?.cancel();
    _searchRevision++;
    setState(() {
      _point = point;
      _changed = true;
      _suggestions = const [];
      _searching = false;
      _searchNote = null;
      if (label != null) _address.text = label;
    });
    _map.move(point, 16);
    if (label == null) {
      final found = await ExpressMapProvider.reverseGeocode(
          point: point, countryCode: _country);
      if (mounted && _point == point) {
        setState(() => _address.text = found ?? 'Punto seleccionado en el mapa');
      }
    }
  }

  Future<void> _save() async {
    final point = _point;
    if (point == null) return;
    setState(() => _saving = true);
    try {
      final address = _address.text.trim();
      await supabase.rpc('marketplace_merchant_set_location', params: {
        'p_merchant_id': widget.merchantId,
        'p_address': address,
        'p_latitude': point.latitude,
        'p_longitude': point.longitude,
        'p_channel': ExpressRuntimeChannel.name,
      });
      if (!mounted) return;
      setState(() => _changed = false);
      widget.onSaved?.call(address, point.latitude, point.longitude);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(widget.successMessage)));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(ExpressRuntimeChannel.userSafeError(e,
                fallback: 'No se pudo completar la acción. Intenta de nuevo.'))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final center = _point ?? _fallbackCenter;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(
        controller: _address,
        enabled: widget.canEdit,
        onChanged: _onAddressChanged,
        decoration: const InputDecoration(
            labelText: 'Dirección del local', prefixIcon: Icon(Icons.search)),
      ),
      if (_searching || _searchNote != null)
        Padding(
          padding: const EdgeInsets.only(left: 4, top: 6),
          child: Row(children: [
            if (_searching)
              const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2)),
            if (_searching) const SizedBox(width: 8),
            Expanded(
              child: Text(_searching ? 'Buscando direcciones…' : _searchNote!,
                  style: const TextStyle(
                      fontSize: 12.5, color: ExpressColors.textMuted)),
            ),
          ]),
        ),
      for (final s in _suggestions)
        ListTile(
          dense: true,
          leading: const Icon(Icons.place_outlined),
          title: Text(s.label, maxLines: 2, overflow: TextOverflow.ellipsis),
          onTap: () => _setPoint(LatLng(s.latitude, s.longitude), label: s.label),
        ),
      const SizedBox(height: 10),
      SizedBox(
        height: 300,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(RUi.radius),
          child: widget.placeholderMap
              ? Container(
                  color: ExpressColors.raised,
                  alignment: Alignment.center,
                  child: const Icon(Icons.map_outlined,
                      size: 40, color: ExpressColors.textFaint))
              : FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    initialCenter: center,
                    initialZoom: _point == null ? 12 : 16,
                    onTap: widget.canEdit ? (_, pt) => _setPoint(pt) : null,
                  ),
                  children: [
                    const ExpressBaseTileLayer(),
                    if (_point != null)
                      MarkerLayer(markers: [
                        Marker(
                          point: _point!,
                          width: 44,
                          height: 52,
                          alignment: Alignment.topCenter,
                          child: const Icon(Icons.location_pin,
                              size: 44, color: ExpressColors.coral),
                        ),
                      ]),
                  ],
                ),
        ),
      ),
      if (_point == null)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('Todavía no hay una ubicación guardada.',
              style: TextStyle(color: ExpressColors.coral, fontSize: 13)),
        ),
      if (widget.canEdit)
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: FilledButton.icon(
              onPressed:
                  (_saving || !_changed || _point == null) ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.check_rounded),
              label: Text(widget.buttonLabel),
            ),
          ),
        ),
    ]);
  }
}
