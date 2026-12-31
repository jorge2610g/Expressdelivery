import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'design/express_skeleton.dart';
import 'core/runtime_channel.dart';
import 'merchant_noun.dart';
import 'core/supabase_client.dart';
import 'design/express_tokens.dart';
import 'friendly_app_error.dart';
import 'map_provider.dart';
import 'money_format.dart';
import 'restaurant_courier_live_map.dart';
import 'restaurant_ui.dart';
import 'platform_support.dart';
import 'shipping_data.dart' show ShippingDeps, shipDialCode;
import 'shipping_detail.dart' show ShipmentPhotoDialog;
import 'shipping_tracking.dart' show ShipRoadRoute;

Future<dynamic> _rpc(String fn, Map<String, dynamic> params) => supabase.rpc(
      fn,
      params: {...params, 'p_channel': ExpressRuntimeChannel.name},
    );

String _err(Object e) => restaurantCourierError(e);

/// Texto para el local cuando falla «Solicitar repartidor». Muestra la frase clara del
/// servidor y oculta los detalles técnicos; traduce el aviso interno de Envíos apagado.
@visibleForTesting
String restaurantCourierError(Object e) {
  final raw = e.toString();
  if (raw.contains('Envíos no habilitado')) {
    return 'Envíos no está disponible en tu zona.';
  }
  return friendlyActionError('No se pudo completar la acción', e);
}

/// «Solicitar repartidor»: el restaurante pide un repartidor para un cliente que pidió
/// por teléfono o WhatsApp. El sistema calcula la ruta y la tarifa; el repartidor ve las
/// instrucciones en su app. Restaurante y repartidor se pagan entre ellos.
class RestaurantCourierPage extends StatefulWidget {
  const RestaurantCourierPage({
    super.key,
    required this.merchantId,
    this.onSent,
    this.debugProfile,
    this.debugQuote,
    this.debugDeps,
  });
  final String merchantId;

  /// Solo para pruebas: ruta, cotización y mapa sin fondo.
  final ShippingDeps? debugDeps;

  /// Solo capturas de diseño: ruta y tarifa de ejemplo ({km, min, fee}).
  final Map<String, dynamic>? debugQuote;

  /// Se llama al enviar una solicitud, para llevar al restaurante a «Mis solicitudes».
  final VoidCallback? onSent;

  /// Solo para capturas de diseño: perfil fijo, sin llamadas al servidor.
  final Map<String, dynamic>? debugProfile;

  @override
  State<RestaurantCourierPage> createState() => _RestaurantCourierPageState();
}

class _RestaurantCourierPageState extends State<RestaurantCourierPage> {
  Map<String, dynamic>? _profile;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.debugProfile != null) {
      _profile = widget.debugProfile;
      return;
    }
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _profile = null;
      _error = null;
    });
    try {
      final p = await _rpc(
          'marketplace_merchant_profile', {'p_merchant_id': widget.merchantId});
      if (mounted) setState(() => _profile = Map<String, dynamic>.from(p as Map));
    } catch (e) {
      if (mounted) setState(() => _error = _err(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _profile;
    if (p == null) {
      if (_error == null) return const ExpressSkeleton(ExpressSkeletonKind.detail);
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error!, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar')),
        ]),
      );
    }
    final hasLocation = p['latitude'] != null && p['longitude'] != null;
    if (!hasLocation) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
              'Tu local no tiene una ubicación guardada. Márcala en «Perfil» para poder solicitar repartidores.',
              textAlign: TextAlign.center),
        ),
      );
    }
    return _CourierForm(
      merchantId: widget.merchantId,
      profile: p,
      onSent: widget.onSent ?? () {},
      placeholderMap: widget.debugProfile != null && widget.debugDeps == null,
      debugQuote: widget.debugQuote,
      debugDeps: widget.debugDeps,
    );
  }
}

class _CourierForm extends StatefulWidget {
  const _CourierForm({
    required this.merchantId,
    required this.profile,
    required this.onSent,
    this.placeholderMap = false,
    this.debugQuote,
    this.debugDeps,
  });
  final Map<String, dynamic>? debugQuote;
  final String merchantId;
  final Map<String, dynamic> profile;
  final VoidCallback onSent;

  /// Solo capturas de diseño: sin mapa real (no hay red ni plugins en las pruebas).
  final ShippingDeps? debugDeps;
  final bool placeholderMap;

  @override
  State<_CourierForm> createState() => _CourierFormState();
}

class _CourierFormState extends State<_CourierForm> {
  String? get _categoryKey => widget.profile['category_key']?.toString();

  /// Texto fijo con las palabras de este comercio (una empresa manda paquetes).
  String _w(String text) => courierWording(text, _categoryKey);
  final _customerPhone = TextEditingController();
  final _customerName = TextEditingController();
  final _address = TextEditingController();
  final _collect = TextEditingController();
  final _changeFor = TextEditingController();
  final _notes = TextEditingController();
  final _senderPhone = TextEditingController();
  final _map = MapController();

  String _serviceType = 'collect';
  String _payment = 'cash';
  int _prep = 15;

  LatLng? _destination;
  List<LatLng> _route = const [];
  late final ShippingDeps _deps = widget.debugDeps ?? ShippingDeps();
  late final ShipRoadRoute _retry = _quoteRetry(
      fetch: _fetchQuote,
      active: () => mounted && _destination != null && _km == null,
      visible: () => mounted && _onScreen(context),
      apply: (q) {
        setState(() {
          _route = q.route;
          _km = q.km;
          _minutes = q.minutes;
          _fee = q.fee;
          _quoteError = null;
        });
        _fitMap();
      });
  double? _km;
  double? _minutes;
  double? _fee;
  String? _quoteError;
  bool _routing = false;
  bool _sending = false;

  List<({String label, double latitude, double longitude})> _suggestions = const [];
  Timer? _searchTimer;
  int _searchRevision = 0;
  bool _searching = false;
  String? _searchNote;

  LatLng get _origin => LatLng(
      double.parse(widget.profile['latitude'].toString()),
      double.parse(widget.profile['longitude'].toString()));
  String get _country =>
      (widget.profile['country_code']?.toString() ?? 'BO').toLowerCase();
  String get _currency => widget.profile['currency']?.toString() ?? 'BOB';
  bool get _flat => widget.profile['courier_pricing'] == 'flat';

  @override
  void initState() {
    super.initState();
    _customerPhone.text = '${shipDialCode(_country)} ';
    final q = widget.debugQuote;
    if (widget.placeholderMap && q != null) {
      _destination = _origin;
      _km = (q['km'] as num).toDouble();
      _minutes = (q['min'] as num).toDouble();
      _fee = (q['fee'] as num).toDouble();
    }
    _loadSenderPhone();
  }

  @override
  void dispose() {
    _retry.dispose();
    _searchTimer?.cancel();
    for (final c in [
      _customerPhone, _customerName, _address, _collect, _changeFor, _notes, _senderPhone
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadSenderPhone() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('restaurant_phone_${widget.merchantId}');
      if (saved != null && mounted) _senderPhone.text = saved;
    } catch (_) {}
  }

  void _onAddressChanged(String text) {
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
      List<({String label, double latitude, double longitude})> results = const [];
      try {
        results = await ExpressMapProvider.searchAddress(
            query: query, countryCode: _country, proximity: _origin);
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

  Future<void> _setDestination(LatLng point, {String? label}) async {
    _retry.stop();
    setState(() {
      _destination = point;
      _suggestions = const [];
      _searching = false;
      _searchNote = null;
      _route = const [];
      _km = null;
      _minutes = null;
      _fee = null;
      _quoteError = null;
      _routing = true;
      if (label != null) _address.text = label;
    });
    if (label == null) {
      final found = await _deps.reverse(point, _country);
      if (mounted && _destination == point) {
        setState(() => _address.text = found ?? 'Punto seleccionado en el mapa');
      }
    }
    try {
      final q = await _fetchQuote(point, onRoute: (r) {
        if (mounted && _destination == point) setState(() => _route = r);
      });
      if (!mounted || _destination != point) return;
      if (q.error != null) {
        setState(() {
          _route = q.route;
          _routing = false;
          _quoteError = q.error;
        });
        _retry.retry(_origin, point);
        return;
      }
      _km = q.km;
      _minutes = q.minutes;
      setState(() {
        _route = q.route;
        _fee = q.fee;
        _routing = false;
      });
      _fitMap();
    } catch (e) {
      if (mounted && _destination == point) {
        setState(() {
          _routing = false;
          _quoteError = _err(e);
        });
      }
    }
  }

  /// Ruta + cotización hacia [point] (misma lógica para la página y el mapa grande).
  Future<({List<LatLng> route, double? km, double? minutes, double? fee, String? error})>
      _fetchQuote(LatLng point, {void Function(List<LatLng>)? onRoute}) async {
    final route = await _deps.route(_origin, point);
    final meters = route.meters;
    final seconds = route.seconds;
    // Sin distancia es la recta de respaldo: no hay ruta por calles.
    if (meters == null || meters <= 0) {
      return (
        route: const <LatLng>[],
        km: null,
        minutes: null,
        fee: null,
        error: 'No se pudo calcular la ruta. Elige otro punto o intenta de nuevo.'
      );
    }
    final km = meters / 1000;
    final minutes = ((seconds ?? 0) / 60).clamp(1, 600).toDouble();
    onRoute?.call(route.points);
    final quote = await _deps.rpc('marketplace_merchant_courier_quote', {
      'p_channel': ExpressRuntimeChannel.name,
      'p_merchant_id': widget.merchantId,
      'p_dest_lat': point.latitude,
      'p_dest_lng': point.longitude,
      'p_distance_km': double.parse(km.toStringAsFixed(3)),
      'p_duration_min': double.parse(minutes.toStringAsFixed(1)),
    });
    return (
      route: route.points,
      km: km,
      minutes: minutes,
      fee: double.tryParse('${(quote as Map)['fee']}'),
      error: null
    );
  }

  Future<void> _openBigMap() async {
    final res = await showCourierPointPicker(
      context,
      origin: _origin,
      country: _country,
      currency: _currency,
      initialPoint: _destination,
      initialLabel: _address.text,
      initialRoute: _route,
      initialKm: _km,
      initialMinutes: _minutes,
      initialFee: _fee,
      placeholder: widget.placeholderMap,
      tiles: _deps.tiles,
      fetchQuote: _fetchQuote,
    );
    if (res != null && mounted) {
      await _setDestination(res.point, label: res.label);
    }
  }

  void _fitMap() {
    final d = _destination;
    if (d == null) return;
    try {
      _map.fitCamera(CameraFit.coordinates(
          coordinates: [_origin, d, ..._route],
          padding: const EdgeInsets.all(40)));
    } catch (_) {}
  }

  double? _num(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));

  Future<void> _submit() async {
    final dest = _destination;
    if (dest == null || _km == null || _fee == null) {
      _msg('Elige la dirección de entrega en el mapa.');
      return;
    }
    if (_serviceType == 'collect' && (_num(_collect) ?? 0) <= 0) {
      _msg(_w('Escribe el monto del pedido a cobrar.'));
      return;
    }
    if (_serviceType == 'collect' && _payment == 'cash') {
      final b = courierCollectBreakdown(
          order: _num(_collect) ?? 0, fee: _fee!, paysWith: _num(_changeFor));
      if (!b.enough) {
        _msg(_w('El cliente debe pagar con al menos ${expressMoney(b.total, _currency)} (pedido + delivery).'));
        return;
      }
    }
    setState(() => _sending = true);
    try {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
            'restaurant_phone_${widget.merchantId}', _senderPhone.text.trim());
      } catch (_) {}
      await _rpc('marketplace_merchant_request_courier', {
        'p_merchant_id': widget.merchantId,
        'p_customer_name': _customerName.text,
        'p_customer_phone': _customerPhone.text,
        'p_dest_address': _address.text,
        'p_dest_lat': dest.latitude,
        'p_dest_lng': dest.longitude,
        'p_distance_km': double.parse(_km!.toStringAsFixed(3)),
        'p_duration_min': double.parse((_minutes ?? 1).toStringAsFixed(1)),
        'p_service_type': _serviceType,
        'p_collect_amount': _serviceType == 'collect' ? _num(_collect) : null,
        'p_customer_payment': _payment,
        'p_change_for': _serviceType == 'collect' && _payment == 'cash'
            ? _num(_changeFor)
            : null,
        'p_prep_minutes': _prep,
        'p_notes': _notes.text,
        'p_sender_phone': _senderPhone.text,
      });
      if (!mounted) return;
      _msg('Solicitud enviada. Estamos buscando un repartidor.');
      setState(() {
        _customerName.clear();
        _address.clear();
        _collect.clear();
        _changeFor.clear();
        _notes.clear();
        _destination = null;
        _route = const [];
        _km = null;
        _minutes = null;
        _fee = null;
      });
      widget.onSent();
    } catch (e) {
      _msg(_err(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Widget _step(int n, String title, List<Widget> children, {String? sub}) => RCard(
        margin: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: ExpressColors.blueInk, shape: BoxShape.circle),
              child: Text('$n',
                  style: const TextStyle(
                      fontWeight: FontWeight.w900, fontSize: 14, color: RUi.blue)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w900, color: ExpressColors.text)),
            ),
          ]),
          if (sub != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 38),
              child: Text(sub,
                  style: const TextStyle(fontSize: 13, color: ExpressColors.textMuted)),
            ),
          const SizedBox(height: 14),
          ...children,
        ]),
      );

  Widget _mapBox(double height) => SizedBox(
        height: height,
        child: Stack(children: [
          Positioned.fill(child: _mapInner()),
          Positioned(
            top: 8,
            right: 8,
            child: Material(
              color: Colors.white,
              shape: RoundedRectangleBorder(
                  side: const BorderSide(color: ExpressColors.text, width: 2),
                  borderRadius: BorderRadius.circular(20)),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: _openBigMap,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.fullscreen, size: 18, color: ExpressColors.text),
                    SizedBox(width: 6),
                    Text('Ver mapa grande',
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: ExpressColors.text)),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      );

  Widget _mapInner() => ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: widget.placeholderMap
              ? Container(
                  color: ExpressColors.raised,
                  alignment: Alignment.center,
                  child: const Icon(Icons.map_outlined,
                      size: 40, color: ExpressColors.textFaint),
                )
              : FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    initialCenter: _origin,
                    initialZoom: 15,
                    onTap: (_, point) => _setDestination(point),
                  ),
                  children: [
                    if (_deps.tiles) const ExpressBaseTileLayer(),
                    if (_route.length > 1)
                      PolylineLayer(polylines: [
                        Polyline(points: _route, strokeWidth: 5, color: ExpressColors.blue),
                      ]),
                    MarkerLayer(markers: [
                      Marker(
                        point: _origin,
                        width: 44,
                        height: 44,
                        child: const Icon(Icons.storefront_rounded,
                            size: 34, color: ExpressColors.blue),
                      ),
                      if (_destination != null)
                        Marker(
                          point: _destination!,
                          width: 44,
                          height: 52,
                          alignment: Alignment.topCenter,
                          child: const Icon(Icons.location_pin,
                              size: 44, color: ExpressColors.coral),
                        ),
                    ]),
                  ],
                ),
      );

  Widget _kv(String k, String v, {bool big = false}) => Padding(
        padding: const EdgeInsets.only(top: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(child: Text(k, style: const TextStyle(color: ExpressColors.textMuted))),
          Text(v,
              style: TextStyle(
                  fontSize: big ? 22 : 14.5,
                  fontWeight: FontWeight.w900,
                  color: ExpressColors.text)),
        ]),
      );

  /// Resumen: mapa (solo pantalla ancha), distancia, costo y botón grande.
  Widget _summaryCard({required bool withMap}) {
    final fee = _fee;
    Widget body;
    if (_routing) {
      body = const Row(children: [
        SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        SizedBox(width: 10),
        Expanded(child: Text('Calculando la ruta y la tarifa…')),
      ]);
    } else if (_quoteError != null) {
      body = Text(_quoteError!, style: const TextStyle(color: ExpressColors.coral));
    } else if (fee == null) {
      body = const Text('Elige la dirección de entrega para ver la ruta y el delivery.',
          style: TextStyle(color: ExpressColors.textMuted));
    } else {
      final collect = _num(_collect) ?? 0;
      final breakdown = courierCollectBreakdown(
          order: collect, fee: fee, paysWith: _payment == 'cash' ? _num(_changeFor) : null);
      final notes = <String>[
        if (_serviceType == 'collect' && collect > 0) ...[
          'Total que cobra el repartidor al cliente: ${expressMoney(breakdown.total, _currency)} (pedido ${expressMoney(collect, _currency)} + delivery ${expressMoney(fee, _currency)}).',
          'El repartidor te paga el pedido (${expressMoney(collect, _currency)}) al retirar y se queda con el delivery.',
          if (breakdown.change != null)
            'Vuelto que lleva para el cliente: ${expressMoney(breakdown.change!, _currency)}.'
          else if (!breakdown.enough)
            'El monto con el que paga el cliente no alcanza para el total.',
        ] else if (_serviceType == 'deliver_only') ...[
          'Tú le pagas el delivery (${expressMoney(fee, _currency)}) al repartidor cuando retire el pedido.',
          'No se cobra nada al cliente: ya pagó al local.',
        ],
      ];
      body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _kv('Distancia', '${_km!.toStringAsFixed(1)} km · ${_minutes!.round()} min'),
        _kv('Costo del envío', expressMoney(fee, _currency), big: true),
        if (_flat)
          Text('Tarifa fija de tu ${merchantNoun(_categoryKey)}',
              style: const TextStyle(fontSize: 13, color: ExpressColors.textMuted)),
        if (notes.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
                color: ExpressColors.raised, borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final l in notes)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(_w(l),
                      style: const TextStyle(fontSize: 13, color: ExpressColors.textSoft)),
                ),
            ]),
          ),
        ],
      ]);
    }
    // El mapa va dentro de la tarjeta, con su mismo margen.
    return RCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (withMap) ...[_mapBox(230), const SizedBox(height: 16)],
        const Text('Resumen', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        body,
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton.icon(
            onPressed: (_sending || _routing) ? null : _submit,
            icon: _sending
                ? const SizedBox(
                    width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.delivery_dining_rounded),
            label: const Text('Pedir repartidor',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
        ),
      ]),
    );
  }

  Widget _formSteps({required bool withMap}) => Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
        _step(1, '¿A dónde lo llevamos?', [
          TextField(
            controller: _address,
            onChanged: _onAddressChanged,
            decoration: const InputDecoration(
                labelText: 'Dirección de entrega *',
                prefixIcon: Icon(Icons.place_outlined, size: 20),
                helperText: 'Escribe la dirección o toca el mapa para marcar el punto.'),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _openBigMap,
              icon: const Icon(Icons.map_outlined),
              label: const Text('Elegir en el mapa'),
            ),
          ),
          if (_searching || _searchNote != null)
            Padding(
              padding: const EdgeInsets.only(left: 4, top: 6),
              child: Row(children: [
                if (_searching)
                  const SizedBox(
                      width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                if (_searching) const SizedBox(width: 8),
                Expanded(
                  child: Text(_searching ? 'Buscando direcciones…' : _searchNote!,
                      style: const TextStyle(fontSize: 12.5, color: ExpressColors.textMuted)),
                ),
              ]),
            ),
          for (final s in _suggestions)
            ListTile(
              dense: true,
              leading: const Icon(Icons.place_outlined),
              title: Text(s.label, maxLines: 2, overflow: TextOverflow.ellipsis),
              onTap: () => _setDestination(LatLng(s.latitude, s.longitude), label: s.label),
            ),
          if (!withMap) ...[
            const SizedBox(height: 10),
            _mapBox(230),
          ],
        ]),
        _step(2, _w('Datos del cliente'), [
          LayoutBuilder(builder: (context, c) {
            final phone = TextField(
              controller: _customerPhone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                  labelText: _w('Teléfono del cliente'),
                  prefixIcon: const Icon(Icons.phone_outlined, size: 20)),
            );
            final name = TextField(
              controller: _customerName,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                  labelText: _w('Nombre del cliente *'),
                  prefixIcon: const Icon(Icons.person_outline, size: 20)),
            );
            if (c.maxWidth < 460) {
              return Column(children: [name, const SizedBox(height: 12), phone]);
            }
            return Row(children: [
              Expanded(child: name),
              const SizedBox(width: 12),
              Expanded(child: phone),
            ]);
          }),
        ]),
        _step(3, _w('¿El repartidor cobra al cliente?'), [
          LayoutBuilder(builder: (context, c) {
            final yes = _Choice(
              icon: Icons.payments_outlined,
              title: 'Sí, entregar y cobrar',
              sub: _w('Cobra pedido + delivery'),
              selected: _serviceType == 'collect',
              onTap: () => setState(() => _serviceType = 'collect'),
            );
            final no = _Choice(
              icon: Icons.check_circle_outline,
              title: 'No, ya está pagado',
              sub: 'Solo entregar',
              selected: _serviceType == 'deliver_only',
              onTap: () => setState(() => _serviceType = 'deliver_only'),
            );
            if (c.maxWidth < 420) {
              return Column(children: [yes, const SizedBox(height: 10), no]);
            }
            return Row(children: [
              Expanded(child: yes),
              const SizedBox(width: 12),
              Expanded(child: no),
            ]);
          }),
          const SizedBox(height: 12),
          Text(
              _w(_serviceType == 'collect'
                  ? 'Pedido contra entrega: escribe el monto del pedido. El repartidor cobra al cliente el pedido más el delivery, te paga el pedido al retirar y se queda con el delivery.'
                  : 'El cliente ya pagó al local. Tú le pagas el delivery al repartidor cuando retire el pedido; no se cobra nada al cliente.'),
              style: const TextStyle(color: ExpressColors.textMuted)),
          if (_serviceType == 'collect') ...[
            const SizedBox(height: 14),
            TextField(
              controller: _collect,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                  labelText: _w('Monto del pedido a cobrar ($_currency) *'),
                  helperText: 'No incluyas el delivery: se suma solo.'),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (key, label) in [
                ('cash', 'Efectivo'),
                ('card', 'Tarjeta'),
                ('other', 'Otro / billetera'),
              ])
                RFilterPill(label,
                    selected: _payment == key,
                    onTap: () => setState(() => _payment = key)),
            ]),
            if (_payment == 'cash') ...[
              const SizedBox(height: 12),
              TextField(
                controller: _changeFor,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                    labelText: _w('Con cuánto paga el cliente ($_currency, opcional)'),
                    // Menos relleno: la etiqueta entra entera en el teléfono.
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                    helperText:
                        _w('Debe cubrir pedido + delivery. Para que el repartidor lleve el vuelto.')),
              ),
            ],
          ],
        ]),
        _step(4, '¿En cuánto está listo?', [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in [0, 5, 10, 15, 20, 30, 45, 60])
              RFilterPill(m == 0 ? 'Listo ahora' : '$m min',
                  selected: _prep == m, onTap: () => setState(() => _prep = m)),
          ]),
        ]),
        _step(5, 'Contacto y nota', [
          TextField(
            controller: _senderPhone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
                labelText: 'Teléfono ${merchantNounOf(_categoryKey)} *',
                prefixIcon: const Icon(Icons.storefront_outlined, size: 20),
                helperText: 'El repartidor lo usa para contactarte.'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            maxLines: 3,
            maxLength: 400,
            decoration: InputDecoration(
                labelText: 'Nota para el repartidor (opcional)',
                hintText: isCompanyCategory(_categoryKey)
                    ? 'Referencias, piso, color del portón…'
                    : 'Referencias, piso, color del portón, mesa…'),
          ),
        ]),
      ]);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 900;
      return RPage(maxWidth: 1180, children: [
        RSectionTitle('Solicitar repartidor',
            sub: isCompanyCategory(_categoryKey)
                ? 'Para llevar un paquete a un destinatario. Express conecta a tu empresa con un repartidor; el pago se hace entre ustedes.'
                : 'Para pedidos de clientes que te escriben o llaman. Express conecta a tu ${merchantNoun(_categoryKey)} con un repartidor; el pago se hace entre ustedes.'),
        if (wide)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _formSteps(withMap: true)),
            const SizedBox(width: 18),
            SizedBox(width: 340, child: _summaryCard(withMap: true)),
          ])
        else ...[
          _formSteps(withMap: false),
          _summaryCard(withMap: false),
        ],
      ]);
    });
  }
}

/// Mapa grande «Elige el punto de entrega» (también lo usa «Nuevo envío»).
/// Devuelve el punto y su dirección al aceptar.
Future<({LatLng point, String label})?> showCourierPointPicker(
  BuildContext context, {
  required LatLng origin,
  required String country,
  required String currency,
  LatLng? initialPoint,
  String initialLabel = '',
  List<LatLng> initialRoute = const [],
  double? initialKm,
  double? initialMinutes,
  double? initialFee,
  bool placeholder = false,
  bool tiles = true,
  required Future<({List<LatLng> route, double? km, double? minutes, double? fee, String? error})>
          Function(LatLng point, {void Function(List<LatLng>)? onRoute})
      fetchQuote,
}) {
  final size = MediaQuery.of(context).size;
  final full = size.width < 700;
  return showDialog<({LatLng point, String label})>(
    context: context,
    builder: (ctx) => Dialog(
      constraints: const BoxConstraints(),
      insetPadding: full ? EdgeInsets.zero : const EdgeInsets.all(28),
      shape: full
          ? const RoundedRectangleBorder()
          : RoundedRectangleBorder(borderRadius: BorderRadius.circular(RUi.radius)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: full ? size.width : 1000,
        height: full ? size.height : 700,
        child: RepaintBoundary(
          key: const ValueKey('courier_big_map'),
          child: _BigMapPicker(
            origin: origin,
            country: country,
            currency: currency,
            initialPoint: initialPoint,
            initialLabel: initialLabel,
            initialRoute: initialRoute,
            initialKm: initialKm,
            initialMinutes: initialMinutes,
            initialFee: initialFee,
            placeholder: placeholder,
            tiles: tiles,
            fetchQuote: fetchQuote,
          ),
        ),
      ),
    ),
  );
}

typedef _Quote = ({List<LatLng> route, double? km, double? minutes, double? fee, String? error});

bool _onScreen(BuildContext context) {
  final app = WidgetsBinding.instance.lifecycleState;
  return (app == null || app == AppLifecycleState.resumed) &&
      TickerMode.valuesOf(context).enabled &&
      (ModalRoute.of(context)?.isCurrent ?? true);
}

/// Vuelve a cotizar un punto que se quedó sin ruta por calles, con las esperas de siempre.
ShipRoadRoute _quoteRetry({
  required _QuoteFetcher fetch,
  required bool Function() active,
  required bool Function() visible,
  required void Function(_Quote quote) apply,
}) {
  _Quote? got;
  return ShipRoadRoute(
    deps: ShippingDeps(route: (from, to) async {
      final q = await fetch(to);
      got = q;
      // Los puntos solo dicen si ya hay ruta; la que se dibuja es la de la cotización.
      return (
        points: q.error == null ? q.route : const <LatLng>[],
        meters: q.km == null ? null : q.km! * 1000,
        seconds: null,
      );
    }),
    active: active,
    visible: visible,
    onRoute: () => apply(got!),
  );
}

typedef _QuoteFetcher = Future<({List<LatLng> route, double? km, double? minutes, double? fee, String? error})>
    Function(LatLng point, {void Function(List<LatLng>)? onRoute});

/// Mapa grande para elegir el punto de entrega. Devuelve punto + dirección al aceptar.
class _BigMapPicker extends StatefulWidget {
  const _BigMapPicker({
    required this.origin,
    required this.country,
    required this.currency,
    required this.initialPoint,
    required this.initialLabel,
    required this.initialRoute,
    required this.initialKm,
    required this.initialMinutes,
    required this.initialFee,
    required this.placeholder,
    required this.tiles,
    required this.fetchQuote,
  });
  final bool tiles;
  final LatLng origin;
  final String country;
  final String currency;
  final LatLng? initialPoint;
  final String initialLabel;
  final List<LatLng> initialRoute;
  final double? initialKm;
  final double? initialMinutes;
  final double? initialFee;
  final bool placeholder;
  final _QuoteFetcher fetchQuote;

  @override
  State<_BigMapPicker> createState() => _BigMapPickerState();
}

class _BigMapPickerState extends State<_BigMapPicker> {
  final _map = MapController();
  final _search = TextEditingController();
  LatLng? _point;
  String _label = '';
  List<LatLng> _route = const [];
  double? _km, _minutes, _fee;
  String? _error;
  bool _loading = false;
  late final ShipRoadRoute _retry = _quoteRetry(
      fetch: widget.fetchQuote,
      active: () => mounted && _point != null && _km == null,
      visible: () => mounted && _onScreen(context),
      apply: (q) => setState(() {
            _route = q.route;
            _km = q.km;
            _minutes = q.minutes;
            _fee = q.fee;
            _error = null;
          }));
  List<({String label, double latitude, double longitude})> _suggestions = const [];
  Timer? _timer;
  int _rev = 0;
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    _point = widget.initialPoint;
    _label = widget.initialLabel;
    _search.text = widget.initialLabel;
    _route = widget.initialRoute;
    _km = widget.initialKm;
    _minutes = widget.initialMinutes;
    _fee = widget.initialFee;
    final p = _point;
    if (p != null && _km == null && !widget.placeholder) _retry.retry(widget.origin, p);
  }

  @override
  void dispose() {
    _retry.dispose();
    _timer?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String text) {
    _timer?.cancel();
    final q = text.trim();
    final rev = ++_rev;
    if (q.length < 3) {
      setState(() {
        _suggestions = const [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _timer = Timer(const Duration(milliseconds: 350), () async {
      var res = const <({String label, double latitude, double longitude})>[];
      try {
        res = await ExpressMapProvider.searchAddress(
            query: q, countryCode: widget.country, proximity: widget.origin);
      } catch (_) {}
      if (!mounted || rev != _rev) return;
      setState(() {
        _suggestions = res;
        _searching = false;
      });
    });
  }

  Future<void> _pick(LatLng point, {String? label}) async {
    FocusScope.of(context).unfocus();
    _retry.stop();
    setState(() {
      _point = point;
      _suggestions = const [];
      _searching = false;
      _route = const [];
      _km = _minutes = _fee = null;
      _error = null;
      _loading = true;
      if (label != null) {
        _label = label;
        _search.text = label;
      }
    });
    try {
      _map.move(point, _map.camera.zoom);
    } catch (_) {}
    if (label == null) {
      String? found;
      try {
        found = await ExpressMapProvider.reverseGeocode(
            point: point, countryCode: widget.country);
      } catch (_) {}
      if (mounted && _point == point) {
        setState(() {
          _label = found ?? 'Punto seleccionado en el mapa';
          _search.text = _label;
        });
      }
    }
    try {
      final q = await widget.fetchQuote(point, onRoute: (r) {
        if (mounted && _point == point) setState(() => _route = r);
      });
      if (!mounted || _point != point) return;
      setState(() {
        _route = q.route;
        _km = q.km;
        _minutes = q.minutes;
        _fee = q.fee;
        _error = q.error;
        _loading = false;
      });
      if (q.error != null) _retry.retry(widget.origin, point);
    } catch (e) {
      if (mounted && _point == point) {
        setState(() {
          _loading = false;
          _error = _err(e);
        });
      }
    }
  }

  Widget _mapArea() {
    if (widget.placeholder) {
      return Container(
        color: ExpressColors.raised,
        alignment: Alignment.center,
        child: const Icon(Icons.map_outlined, size: 64, color: ExpressColors.textFaint),
      );
    }
    final p = _point;
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: p ?? widget.origin,
        initialZoom: 15,
        onTap: (_, point) => _pick(point),
      ),
      children: [
        if (widget.tiles) const ExpressBaseTileLayer(),
        if (_route.length > 1)
          PolylineLayer(polylines: [
            Polyline(points: _route, strokeWidth: 5, color: ExpressColors.blue),
          ]),
        MarkerLayer(markers: [
          Marker(
            point: widget.origin,
            width: 44,
            height: 44,
            child: const Icon(Icons.storefront_rounded, size: 34, color: ExpressColors.blue),
          ),
          if (p != null)
            Marker(
              point: p,
              width: 44,
              height: 52,
              alignment: Alignment.topCenter,
              child: const Icon(Icons.location_pin, size: 44, color: Colors.green),
            ),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final fee = _fee;
    String info;
    if (_loading) {
      info = 'Calculando ruta y tarifa…';
    } else if (_error != null) {
      info = _error!;
    } else if (fee != null && _km != null) {
      info =
          '${_km!.toStringAsFixed(1)} km · ${_minutes!.round()} min · envío ${expressMoney(fee, widget.currency)}';
    } else {
      info = 'Aún no hay punto de entrega.';
    }
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Row(children: [
            const Expanded(
              child: Text('Elige el punto de entrega',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            ),
            IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: _search,
            onChanged: _onSearch,
            decoration: InputDecoration(
              hintText: 'Buscar dirección',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                          width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))
                  : null,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Stack(children: [
            Positioned.fill(child: _mapArea()),
            Positioned(
              top: 10,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black26)]),
                  child: const Text('Toca el mapa para mover el punto de entrega',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
              ),
            ),
            if (_suggestions.isNotEmpty)
              Positioned(
                top: 0,
                left: 16,
                right: 16,
                child: Material(
                  elevation: 4,
                  borderRadius: BorderRadius.circular(12),
                  color: Colors.white,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 260),
                    child: ListView(shrinkWrap: true, children: [
                      for (final s in _suggestions)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.place_outlined),
                          title: Text(s.label, maxLines: 2, overflow: TextOverflow.ellipsis),
                          onTap: () => _pick(LatLng(s.latitude, s.longitude), label: s.label),
                        ),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 10,
            spacing: 16,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_point == null ? 'Sin dirección elegida' : _label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(info,
                      style: TextStyle(
                          fontSize: 13,
                          color: _error != null ? ExpressColors.coral : ExpressColors.textMuted)),
                ]),
              ),
              Row(mainAxisSize: MainAxisSize.min, children: [
                OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancelar')),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: _point == null
                      ? null
                      : () => Navigator.of(context).pop((point: _point!, label: _label)),
                  child: const Text('Usar este punto'),
                ),
              ]),
            ],
          ),
        ),
      ]),
    );
  }
}

/// Opción seleccionable en forma de tarjeta.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.icon,
    required this.title,
    required this.sub,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String sub;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? ExpressColors.blueInk : ExpressColors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(
              color: selected ? RUi.blue : ExpressColors.border, width: selected ? 2 : 1),
          borderRadius: BorderRadius.circular(14),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(children: [
              Icon(icon, size: 20, color: selected ? RUi.blue : ExpressColors.textMuted),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(sub,
                      style: const TextStyle(fontSize: 13, color: ExpressColors.textMuted)),
                ]),
              ),
            ]),
          ),
        ),
      );
}

/// Cobro «entregar y cobrar»: el cliente paga el pedido MÁS el delivery. Si paga con un monto
/// mayor, [change] es el vuelto; [enough] es falso si ese monto no alcanza.
({double total, double? change, bool enough}) courierCollectBreakdown({
  required double order,
  required double fee,
  double? paysWith,
}) {
  final total = order + fee;
  if (paysWith == null || paysWith <= 0) return (total: total, change: null, enough: true);
  return (
    total: total,
    change: paysWith >= total ? paysWith - total : null,
    enough: paysWith >= total,
  );
}

/// Texto del estado de una solicitud de repartidor, tal como lo ve el restaurante.
String courierRequestStatusLabel(Map<String, dynamic> r, {String? categoryKey}) {
  final status = r['status']?.toString() ?? '';
  final trip = r['trip_status']?.toString();
  final driver = r['driver_name']?.toString();
  final who = (driver == null || driver.isEmpty) ? 'Repartidor' : driver;
  if (trip == 'completed') return 'Entregado';
  if (trip == 'cancelled' || (trip == null && status == 'cancelled')) return 'Cancelada';
  if (trip == null && status == 'expired') return 'Sin repartidor';
  if (trip == 'in_progress') return '$who ${courierWording('va en camino al cliente', categoryKey)}';
  if (trip == 'driver_waiting') return '$who llegó al local';
  if (trip != null) return '$who va hacia el local';
  if (status == 'searching' || status == 'offers_received') return 'Buscando repartidor…';
  if (status == 'driver_selected') return '$who va hacia el local';
  return status;
}

/// Últimas solicitudes de repartidor del local (las mismas que muestra «Mis solicitudes»).
Future<List<Map<String, dynamic>>> fetchCourierRequests(String merchantId) async {
  final raw = await _rpc(
      'marketplace_merchant_courier_requests', {'p_merchant_id': merchantId});
  return (raw as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
}

/// Estado de una solicitud para los filtros de «Mis solicitudes».
/// Más reciente primero, por `created_at`; las filas sin fecha válida van al final.
List<Map<String, dynamic>> courierSortedNewestFirst(List<Map<String, dynamic>> rows) {
  DateTime? at(Map<String, dynamic> r) => DateTime.tryParse('${r['created_at']}');
  final sorted = [...rows];
  sorted.sort((a, b) {
    final x = at(a), y = at(b);
    if (x == null && y == null) return '${a['id']}'.compareTo('${b['id']}');
    if (x == null) return 1;
    if (y == null) return -1;
    final byDate = y.compareTo(x);
    // Misma fecha: desempate por id para que el orden no cambie entre recargas.
    return byDate != 0 ? byDate : '${a['id']}'.compareTo('${b['id']}');
  });
  return sorted;
}

enum CourierRequestFilter {
  all('Todas'),
  active('En proceso'),
  done('Completadas'),
  cancelled('Canceladas'),
  noDriver('Sin repartidor');

  const CourierRequestFilter(this.label);
  final String label;
}

/// Agrupa una solicitud (estado del viaje y del servicio) en uno de los filtros.
CourierRequestFilter courierRequestBucket(Map<String, dynamic> r) {
  final status = r['status']?.toString() ?? '';
  final trip = r['trip_status']?.toString();
  if (trip == 'completed') return CourierRequestFilter.done;
  if (trip == 'cancelled') return CourierRequestFilter.cancelled;
  if (trip != null) return CourierRequestFilter.active;
  if (status == 'cancelled') return CourierRequestFilter.cancelled;
  if (status == 'expired') return CourierRequestFilter.noDriver;
  return CourierRequestFilter.active;
}

/// «Mis solicitudes»: historial de repartidores pedidos, con filtros por estado.
class RestaurantCourierRequestsPage extends StatelessWidget {
  const RestaurantCourierRequestsPage(
      {super.key, required this.merchantId, this.categoryKey, this.debugRows});
  final String merchantId;
  final String? categoryKey;

  /// Solo para pruebas: filas fijas, sin llamadas al servidor.
  final List<Map<String, dynamic>>? debugRows;

  @override
  Widget build(BuildContext context) =>
      _CourierRequests(
          merchantId: merchantId, categoryKey: categoryKey, debugRows: debugRows);
}

class _CourierRequests extends StatefulWidget {
  const _CourierRequests(
      {required this.merchantId, this.categoryKey, this.debugRows});
  final String merchantId;
  final String? categoryKey;

  /// Solo para pruebas: filas fijas, sin llamadas al servidor.
  final List<Map<String, dynamic>>? debugRows;

  @override
  State<_CourierRequests> createState() => _CourierRequestsState();
}

class _CourierRequestsState extends State<_CourierRequests> {
  // Al abrir se muestran siempre las pendientes (en proceso).
  CourierRequestFilter _filter = CourierRequestFilter.active;
  bool _liveMapOn = false;
  bool _sharing = false;
  List<Map<String, dynamic>>? _rows;
  String? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.debugRows != null) {
      _rows = widget.debugRows;
      return;
    }
    _load();
    fetchCourierLiveEnabled(widget.merchantId).then((on) {
      if (mounted && on != _liveMapOn) setState(() => _liveMapOn = on);
    });
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    try {
      final raw = await _rpc(
          'marketplace_merchant_courier_requests', {'p_merchant_id': widget.merchantId});
      if (!mounted) return;
      setState(() {
        _rows = (raw as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        _error = null;
      });
    } catch (e) {
      if (mounted && !quiet) setState(() => _error = _err(e));
    }
  }

  String _w(String text) => courierWording(text, widget.categoryKey);

  String _label(Map<String, dynamic> r) =>
      courierRequestStatusLabel(r, categoryKey: widget.categoryKey);

  Color _color(Map<String, dynamic> r) {
    final label = _label(r);
    if (label.startsWith('Cancelada') || label == 'Sin repartidor') {
      return ExpressColors.coral;
    }
    if (label == 'Entregado') return ExpressColors.mint;
    if (label.startsWith('Buscando')) return ExpressColors.amber;
    return ExpressColors.blue;
  }

  /// Crea el enlace temporal para el cliente y ofrece mandarlo por WhatsApp o copiarlo.
  Future<void> _share(Map<String, dynamic> r) async {
    setState(() => _sharing = true);
    try {
      final raw = await _rpc('marketplace_merchant_share_courier',
          {'p_merchant_id': widget.merchantId, 'p_request_id': r['id']});
      final token = raw is Map ? raw['token']?.toString() ?? '' : '';
      if (token.isEmpty) throw StateError('No se pudo crear el enlace.');
      if (!mounted) return;
      setState(() => _sharing = false);
      await showDialog<void>(
          context: context,
          builder: (_) => CourierShareDialog(
              row: r, token: token, categoryKey: widget.categoryKey));
    } catch (e) {
      if (!mounted) return;
      setState(() => _sharing = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_err(e))));
      _load(quiet: true);
    }
  }

  Future<void> _cancel(Map<String, dynamic> r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancelar solicitud'),
        content: Text(_w('Se dejará de buscar un repartidor para este pedido.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Volver')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Cancelar solicitud')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _rpc('marketplace_merchant_cancel_courier',
          {'p_merchant_id': widget.merchantId, 'p_request_id': r['id']});
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_err(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null) {
      if (_error == null) return const ExpressSkeleton(ExpressSkeletonKind.cards);
      return Center(child: Text(_error!));
    }
    if (rows.isEmpty) {
      return const RPage(maxWidth: 1180, children: [
        REmpty(
            icon: Icons.delivery_dining_rounded,
            title: 'Todavía no has solicitado repartidores.'),
      ]);
    }
    int count(CourierRequestFilter f) => f == CourierRequestFilter.all
        ? rows.length
        : rows.where((r) => courierRequestBucket(r) == f).length;
    final shown = courierSortedNewestFirst(_filter == CourierRequestFilter.all
        ? rows
        : rows.where((r) => courierRequestBucket(r) == _filter).toList());
    return RPage(maxWidth: 1180, children: [
      const RSectionTitle('Mis solicitudes',
          sub: 'Repartidores que pediste y en qué estado están.'),
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final f in CourierRequestFilter.values)
            if (f == CourierRequestFilter.all ||
                f == CourierRequestFilter.active ||
                f == CourierRequestFilter.done ||
                f == CourierRequestFilter.cancelled ||
                count(f) > 0)
              RFilterPill('${f.label} (${count(f)})',
                  selected: _filter == f, onTap: () => setState(() => _filter = f)),
        ]),
      ),
      if (shown.isEmpty)
        REmpty(
            icon: Icons.inbox_outlined,
            title: _filter == CourierRequestFilter.active
                ? 'No tienes solicitudes en proceso.'
                : 'No hay solicitudes con este estado.'),
      // Una sola columna, la más nueva arriba: las tarjetas tienen alturas
      // distintas (barra de seguimiento) y en dos columnas se veían desalineadas.
      Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(children: [
            for (var i = 0; i < shown.length; i++) ...[
              if (i > 0) const SizedBox(height: 14),
              _card(shown[i]),
            ],
          ]),
        ),
      ),
    ]);
  }

  void _showDetails(Map<String, dynamic> r) => showDialog<void>(
      context: context,
      builder: (_) =>
          CourierDetailsDialog(row: r, categoryKey: widget.categoryKey));

  Widget _card(Map<String, dynamic> r) {
    final color = _color(r);
    final collects = r['service_type'] == 'collect';
    final fee = num.tryParse('${r['delivery_fee']}') ?? 0;
    final total = (num.tryParse('${r['collect_amount']}') ?? 0) + fee;
    final when = (r['created_at']?.toString() ?? '').replaceFirst('T', ' ').split('.').first;
    return Container(
      decoration: RUi.card(),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(width: 5, color: color),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(r['customer_name']?.toString() ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  ),
                ]),
                const SizedBox(height: 6),
                Align(
                    alignment: Alignment.centerLeft,
                    child: _Pill(_label(r), color: color)),
                const SizedBox(height: 8),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.place_outlined, size: 16, color: ExpressColors.textMuted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(r['destination_address']?.toString() ?? '',
                        style: const TextStyle(color: ExpressColors.textSoft)),
                  ),
                ]),
                const SizedBox(height: 9),
                Wrap(spacing: 6, runSpacing: 8, children: [
                  _Pill(
                      collects
                          ? 'Entregar y cobrar ${expressMoney(total, r['currency'])}'
                          : _w('Solo entregar · sin cobro al cliente'),
                      color: collects ? RUi.amber : null,
                      icon: collects ? Icons.payments_outlined : Icons.check_circle_outline),
                  _Pill('Delivery ${expressMoney(r['delivery_fee'], r['currency'])}',
                      icon: Icons.delivery_dining_rounded),
                ]),
                if (courierTrackStep(r) != null) ...[
                  const SizedBox(height: 14),
                  _TrackBar(
                      step: courierTrackStep(r)!,
                      who: courierDriverName(r),
                      categoryKey: widget.categoryKey),
                  if (courierTrackStep(r)! < 3) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                          onPressed: _sharing ? null : () => _share(r),
                          icon: const Icon(Icons.share_outlined, size: 18),
                          label: Text(_sharing
                              ? 'Creando enlace…'
                              : 'Compartir seguimiento')),
                    ),
                  ],
                ],
                if (_isSearching(r)) ...[
                  const SizedBox(height: 10),
                  _SearchCountdown(
                    createdAt: DateTime.tryParse('${r['created_at']}'),
                    expiresAt: DateTime.tryParse('${r['expires_at']}'),
                    hasOffers: r['status'] == 'offers_received',
                    onExpired: () => _load(quiet: true),
                  ),
                ],
                if (r['trip_status'] == null && r['status'] == 'expired') ...[
                  const SizedBox(height: 8),
                  const Text('No hubo repartidores disponibles a tiempo. Puedes pedir de nuevo.',
                      style: TextStyle(fontSize: 12, color: ExpressColors.textMuted)),
                ],
                const SizedBox(height: 8),
                Row(children: [
                  const Icon(Icons.schedule, size: 14, color: ExpressColors.textFaint),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(when,
                        style: const TextStyle(
                            fontSize: 13, color: ExpressColors.textMuted)),
                  ),
                  if (_isSearching(r))
                    TextButton(
                        onPressed: () => _cancel(r),
                        child: const Text('Cancelar solicitud')),
                  if (_liveMapOn && courierShowsLiveMap(r))
                    TextButton.icon(
                        onPressed: () => showDialog<void>(
                            context: context,
                            builder: (_) => CourierLiveMapDialog(
                                  merchantId: widget.merchantId,
                                  rideRequestId: '${r['ride_request_id']}',
                                  fallbackName: courierDriverName(r),
                                  onEnded: () => _load(quiet: true),
                                )),
                        icon: const Icon(Icons.map_outlined, size: 18),
                        label: const Text('Ver en el mapa')),
                  if (courierRequestBucket(r) == CourierRequestFilter.done)
                    TextButton(
                        onPressed: () => _showDetails(r),
                        child: const Text('Ver detalles')),
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Etiqueta redondeada que se recorta con puntos suspensivos si no cabe.
class _Pill extends StatelessWidget {
  const _Pill(this.text, {this.color, this.icon});
  final String text;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = color ?? ExpressColors.textSoft;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color == null ? ExpressColors.raised : c.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(ExpressRadii.pill),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: c),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: c)),
        ),
      ]),
    );
  }
}

bool _isSearching(Map<String, dynamic> r) =>
    r['trip_status'] == null &&
    (r['status'] == 'searching' || r['status'] == 'offers_received');

/// Texto «m:ss» de una cuenta regresiva (nunca negativo).
@visibleForTesting
String courierCountdownText(Duration left) {
  final s = left.isNegative ? 0 : left.inSeconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Temporizador de «Buscando repartidor»: cuánto falta para que la solicitud se cancele
/// sola, con barra que se vacía. En el último minuto se pone en rojo.
class _SearchCountdown extends StatefulWidget {
  const _SearchCountdown(
      {required this.createdAt,
      required this.expiresAt,
      required this.hasOffers,
      this.onExpired});
  final DateTime? createdAt;
  /// Se llama una vez cuando la cuenta regresiva llega a cero (para recargar la lista).
  final VoidCallback? onExpired;
  final DateTime? expiresAt;
  final bool hasOffers;

  @override
  State<_SearchCountdown> createState() => _SearchCountdownState();
}

class _SearchCountdownState extends State<_SearchCountdown> {
  Timer? _tick;
  bool _expiredFired = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final end = widget.expiresAt;
      if (!_expiredFired && end != null && !end.isAfter(DateTime.now())) {
        _expiredFired = true;
        widget.onExpired?.call();
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final end = widget.expiresAt;
    if (end == null) return const SizedBox.shrink();
    final left = end.difference(DateTime.now());
    final created = widget.createdAt;
    final total = created == null ? Duration.zero : end.difference(created);
    final fraction = total.inSeconds <= 0
        ? 0.0
        : (left.inSeconds / total.inSeconds).clamp(0.0, 1.0);
    final urgent = left.inSeconds <= 60;
    final color = urgent ? RUi.red : RUi.amber;
    final over = left.inSeconds <= 0;
    final hasOffers = widget.hasOffers;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(over ? 'Sin repartidor a tiempo. Cerrando la solicitud…' : 'Tiempo de búsqueda',
            style: const TextStyle(fontSize: 13, color: ExpressColors.textSoft)),
        if (!over)
          Text(courierCountdownText(left),
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
      const SizedBox(height: 6),
      if (total.inSeconds > 0)
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 8,
            color: color,
            backgroundColor: ExpressColors.raised,
          ),
        ),
      const SizedBox(height: 4),
      Text(
          over
              ? 'Si no se actualiza sola, puedes cancelar y pedir de nuevo.'
              : urgent
                  ? (hasOffers
                      ? 'Hay ofertas, pero aún falta que alguien acepte.'
                      : 'Aún no acepta nadie. Puedes cancelar o pedir de nuevo.')
                  : 'Ofreciendo a repartidores cercanos.',
          style: const TextStyle(fontSize: 12, color: ExpressColors.textMuted)),
    ]);
  }
}


/// Paso actual del seguimiento del repartidor (0 = va al local, 1 = llegó al local,
/// 2 = en camino al cliente, 3 = entregó). Null si todavía no hay viaje o fue cancelado.
@visibleForTesting
int? courierTrackStep(Map<String, dynamic> r) {
  switch (r['trip_status']?.toString()) {
    case 'driver_waiting':
      return 1;
    case 'in_progress':
      return 2;
    case 'completed':
      return 3;
    case null:
    case 'cancelled':
      return null;
    default:
      return 0;
  }
}

@visibleForTesting
String courierDriverName(Map<String, dynamic> r) {
  final d = r['driver_name']?.toString().trim() ?? '';
  return d.isEmpty ? 'El repartidor' : d;
}

/// Frase del aviso bajo la barra de seguimiento.
@visibleForTesting
String courierTrackMessage(int step, String who, {String? categoryKey}) => switch (step) {
      0 => '$who va hacia el local',
      1 => '$who ya llegó al local',
      2 => '$who ya está en camino',
      _ => '$who ${courierWording('ya entregó el pedido', categoryKey)}',
    };

/// Barra de seguimiento del repartidor: cuatro pasos; el actual parpadea.
class _TrackBar extends StatefulWidget {
  const _TrackBar({required this.step, required this.who, this.categoryKey});
  final int step;
  final String who;
  final String? categoryKey;

  @override
  State<_TrackBar> createState() => _TrackBarState();
}

class _TrackBarState extends State<_TrackBar> with SingleTickerProviderStateMixin {
  static const _labels = ['Va al local', 'Llegó al local', 'En camino', 'Entregó'];
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
        ..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final finished = widget.step >= 3;
    const green = Color(0xFF2E9E5B);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < _labels.length; i++)
          Expanded(
            child: Column(children: [
              Row(children: [
                Expanded(
                    child: Container(
                        height: 3,
                        color: i == 0
                            ? Colors.transparent
                            : (i <= widget.step ? green : ExpressColors.raised))),
                _dot(i, finished, green),
                Expanded(
                    child: Container(
                        height: 3,
                        color: i == _labels.length - 1
                            ? Colors.transparent
                            : (i < widget.step ? green : ExpressColors.raised))),
              ]),
              const SizedBox(height: 5),
              Text(_labels[i],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: i == widget.step && !finished ? FontWeight.w800 : FontWeight.w600,
                      color: i <= widget.step
                          ? ExpressColors.text
                          : ExpressColors.textFaint)),
            ]),
          ),
      ]),
      const SizedBox(height: 10),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
            color: ExpressColors.raised, borderRadius: BorderRadius.circular(12)),
        child: Text(
            courierTrackMessage(widget.step, widget.who,
                categoryKey: widget.categoryKey),
            style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
    ]);
  }

  Widget _dot(int i, bool finished, Color green) {
    final done = i < widget.step || (finished && i == widget.step);
    if (i == widget.step && !finished) {
      return AnimatedBuilder(
        animation: _pulse,
        builder: (_, __) => Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: RUi.blue,
            boxShadow: [
              BoxShadow(
                  color: RUi.blue.withValues(alpha: .5 * (1 - _pulse.value)),
                  blurRadius: 2 + 10 * _pulse.value,
                  spreadRadius: 1 + 4 * _pulse.value)
            ],
          ),
        ),
      );
    }
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
          shape: BoxShape.circle, color: done ? green : ExpressColors.raised),
      child: done ? const Icon(Icons.check, size: 13, color: Colors.white) : null,
    );
  }
}

/// Mensaje que recibe el cliente. El primer enlace es el del seguimiento: es el que
/// WhatsApp muestra con vista previa.
@visibleForTesting
String courierShareText(Map<String, dynamic> r, String token, {String? categoryKey}) {
  final name = r['customer_name']?.toString().trim() ?? '';
  final url = Uri.https('expressviajes.online', '/', {'trip_share': token});
  final item = courierWording('pedido', categoryKey);
  return '${name.isEmpty ? 'Hola' : 'Hola, $name'}. Sigue tu $item en vivo: $url\n\n'
      '${expressDownloadInvite('Tu $item, más rápido en Express.')}';
}

const expressPlayStoreUrl =
    'https://play.google.com/store/apps/details?id=com.express.usuario1';

/// Dirección de WhatsApp con el mensaje escrito. Si el teléfono trae el código del país
/// abre el chat del cliente; si no, WhatsApp deja elegir el contacto.
Uri courierShareWhatsApp(Map<String, dynamic> r, String text) {
  final phone = r['customer_phone']?.toString().trim() ?? '';
  final digits = phone.startsWith('+') ? phone.replaceAll(RegExp(r'\D'), '') : '';
  return Uri.https('wa.me', '/$digits', {'text': text});
}

class CourierShareDialog extends StatelessWidget {
  const CourierShareDialog(
      {super.key, required this.row, required this.token, this.categoryKey});
  final Map<String, dynamic> row;
  final String token;
  final String? categoryKey;

  Future<void> _copy(BuildContext context, String text) async {
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    await Clipboard.setData(ClipboardData(text: text));
    messenger.showSnackBar(
        SnackBar(content: Text(courierWording(
            'Mensaje copiado. Pégalo en el chat del cliente.', categoryKey))));
  }

  @override
  Widget build(BuildContext context) {
    final text = courierShareText(row, token, categoryKey: categoryKey);
    return AlertDialog(
      title: const Text('Compartir seguimiento'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                  courierWording(
                      'Tu cliente verá en el mapa cuándo el repartidor llega al local y cuándo '
                      'le entrega el pedido. El enlace dura 12 horas y no muestra teléfonos ni montos.',
                      categoryKey),
                  style: const TextStyle(color: ExpressColors.textSoft)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    color: ExpressColors.raised, borderRadius: BorderRadius.circular(12)),
                child: Text(text,
                    maxLines: 9,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13)),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () async {
                  var opened = false;
                  try {
                    opened = await launchUrl(courierShareWhatsApp(row, text),
                        mode: LaunchMode.externalApplication);
                  } catch (_) {}
                  if (!context.mounted) return;
                  if (opened) {
                    Navigator.of(context).pop();
                  } else {
                    await _copy(context, text);
                  }
                },
                icon: const Icon(Icons.send_rounded),
                label: const Text('Enviar por WhatsApp'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => _copy(context, text),
                icon: const Icon(Icons.copy_rounded),
                label: const Text('Copiar mensaje'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar')),
      ],
    );
  }
}

/// Pop-up con los detalles de un pedido ya entregado.
class CourierDetailsDialog extends StatelessWidget {
  const CourierDetailsDialog(
      {super.key, required this.row, this.categoryKey, this.proofUrl});
  final Map<String, dynamic> row;
  final String? categoryKey;

  /// Enlace temporal de la foto de entrega; en pruebas se inyecta.
  final Future<String?> Function(String path)? proofUrl;

  @override
  Widget build(BuildContext context) {
    final r = row;
    final collects = r['service_type'] == 'collect';
    final fee = num.tryParse('${r['delivery_fee']}') ?? 0;
    final collect = num.tryParse('${r['collect_amount']}') ?? 0;
    final when = courierLocalTime(r['created_at']);
    Widget line(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
                width: 130,
                child: Text(courierWording(k, categoryKey),
                    style: const TextStyle(color: ExpressColors.textMuted))),
            const SizedBox(width: 12),
            Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w800))),
          ]),
        );
    // El servidor solo manda la foto de entrega; la de recogida el local no la ve.
    final photo = r['delivery_photo'] is Map ? r['delivery_photo'] as Map : const {};
    final path = photo['path']?.toString() ?? '';
    final skipped = photo['skip_reason']?.toString() ?? '';
    return AlertDialog(
      title: Text(courierWording('Detalles del pedido', categoryKey)),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          line('Cliente', r['customer_name']?.toString() ?? ''),
          if ((r['customer_phone']?.toString() ?? '').isNotEmpty)
            line('Teléfono', r['customer_phone'].toString()),
          line('Dirección', r['destination_address']?.toString() ?? ''),
          line('Repartidor', courierDriverName(r)),
          line('Tipo', collects ? 'Entregar y cobrar' : 'Solo entregar · sin cobro'),
          if (collects) line('Cobrado al cliente', expressMoney(collect + fee, r['currency'])),
          line('Delivery', expressMoney(fee, r['currency'])),
          line('Pedido hecho', when),
          if (path.isNotEmpty)
            DeliveryProof(
                path: path,
                when: photo['at'] == null ? '' : courierLocalTime(photo['at']),
                url: proofUrl ?? ShippingDeps().proofUrl)
          else if (skipped.isNotEmpty)
            line('Foto', 'Sin foto: $skipped'),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar')),
      ],
    );
  }
}

/// Foto de la entrega en los detalles; al tocarla se ve grande. También la usa el detalle
/// de un pedido entregado.
class DeliveryProof extends StatefulWidget {
  const DeliveryProof(
      {super.key, required this.path, required this.when, required this.url});
  final String path;
  final String when;
  final Future<String?> Function(String path) url;

  @override
  State<DeliveryProof> createState() => _DeliveryProofState();
}

class _DeliveryProofState extends State<DeliveryProof> {
  // Se firma una sola vez mientras la ventana está abierta.
  late final Future<String?> _url = widget.url(widget.path);

  @override
  Widget build(BuildContext context) {
    const muted = TextStyle(color: ExpressColors.textMuted);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
            widget.when.isEmpty
                ? 'Foto de la entrega'
                : 'Foto de la entrega · ${widget.when}',
            style: muted),
        const SizedBox(height: 8),
        FutureBuilder<String?>(
          future: _url,
          builder: (context, snap) {
            final url = snap.data;
            if (url == null) {
              return Text(
                  snap.connectionState == ConnectionState.done
                      ? 'No se pudo cargar la foto.'
                      : 'Cargando foto…',
                  style: muted);
            }
            return ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => ShipmentPhotoDialog(
                        title: 'Foto de la entrega', when: widget.when, url: url)),
                // Ancho fijo: la ventana mide su contenido y no admite «todo el ancho».
                child: Image.network(url,
                    height: 180,
                    width: 320,
                    fit: BoxFit.cover,
                    semanticLabel: 'Foto de la entrega',
                    errorBuilder: (_, _, _) =>
                        const Text('No se pudo cargar la foto.', style: muted)),
              ),
            );
          },
        ),
      ]),
    );
  }
}

/// Fecha y hora en la zona del dispositivo (no en UTC), como «2026-12-17 01:28».
String courierLocalTime(Object? iso, {bool utcOut = false}) {
  final d = DateTime.tryParse('${iso ?? ''}');
  if (d == null) return '';
  final t = utcOut ? d.toUtc() : d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
}

/// El botón «Ver en el mapa» solo existe mientras el viaje está en curso.
@visibleForTesting
bool courierShowsLiveMap(Map<String, dynamic> r) {
  final step = courierTrackStep(r);
  return step != null && step < 3 && r['ride_request_id'] != null;
}
