import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'design/express_tokens.dart';
import 'restaurant_courier_page.dart' show showCourierPointPicker;
import 'restaurant_ui.dart';
import 'shipping_controller.dart';
import 'shipping_data.dart';
import 'shipping_widgets.dart';

/// «Nuevo envío» (J3 a J6): recogida, entrega, quién recibe, qué se manda, quién paga y
/// cuándo está listo. El precio lo calcula siempre el servidor.
class ShippingNewPage extends StatefulWidget {
  const ShippingNewPage({super.key, required this.controller, required this.onCreated});
  final ShippingController controller;
  final void Function(String id) onCreated;

  @override
  State<ShippingNewPage> createState() => _ShippingNewPageState();
}

/// Un punto escrito con sugerencias.
class _PlaceField {
  final text = TextEditingController();
  LatLng? point;
  List<ShippingPlace> suggestions = const [];
  Timer? timer;
  int revision = 0;
  bool searching = false;
  String? note;

  void dispose() {
    timer?.cancel();
    text.dispose();
  }
}

class _ShippingNewPageState extends State<ShippingNewPage> {
  static const _other = 'otra';

  final _origin = _PlaceField();
  final _dest = _PlaceField();
  final _originContact = TextEditingController();
  final _originPhone = TextEditingController();
  final _reference = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _description = TextEditingController();
  final _notes = TextEditingController();
  final _value = TextEditingController();

  /// Id de la dirección elegida, o `otra`. Null: la principal.
  String? _originChoice;
  String _size = 'medium';
  String _payer = 'company';
  bool _withValue = false;
  int _ready = 0;

  List<LatLng> _route = const [];
  double? _km, _minutes, _fee;
  String? _quoteError;
  bool _routing = false;
  bool _sending = false;
  int _quoteRevision = 0;
  String? _clientId;
  String? _clientSignature;

  ShippingController get _c => widget.controller;
  ShippingDeps get _deps => _c.deps;

  @override
  void initState() {
    super.initState();
    _phone.text = _c.dialCode;
    _c.addListener(_onController);
    _applyRepeat();
  }

  @override
  void dispose() {
    _c.removeListener(_onController);
    _origin.dispose();
    _dest.dispose();
    for (final c in [
      _originContact, _originPhone, _reference, _name, _phone, _description, _notes, _value //
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _onController() {
    if (mounted) setState(() {});
  }

  /// «Repetir envío» y «Volver a pedir»: llena el formulario con ese envío.
  void _applyRepeat() {
    final d = _c.repeatDraft;
    if (d == null) return;
    _c.repeatDraft = null;
    final origin = shipMap(d['origin']), dest = shipMap(d['dest']);
    Map<String, dynamic>? saved;
    for (final a in _c.addresses ?? const <Map<String, dynamic>>[]) {
      if (shipText(a['address']) == shipText(origin['address'])) saved = a;
    }
    if (saved != null) {
      _originChoice = '${saved['id']}';
    } else {
      _originChoice = _other;
      _origin.text.text = shipText(origin['address']);
      _origin.point = shipPoint(origin['lat'], origin['lng']);
      _originContact.text = shipText(origin['contact']);
      _originPhone.text = shipText(origin['phone']);
    }
    _dest.text.text = shipText(d['dest_address'] ?? dest['address']);
    _dest.point = shipPoint(dest['lat'], dest['lng']);
    _reference.text = shipText(d['dest_reference'] ?? dest['reference']);
    _name.text = shipText(d['recipient_name']);
    if (shipText(d['recipient_phone']).isNotEmpty) _phone.text = shipText(d['recipient_phone']);
    _description.text = shipText(d['description']);
    _notes.text = shipText(d['notes']);
    _size = shipText(d['size']).isEmpty ? 'medium' : shipText(d['size']);
    _payer = d['payer'] == 'recipient' ? 'recipient' : 'company';
    final v = shipNum(d['package_value']) ?? 0;
    _withValue = v > 0;
    if (v > 0) _value.text = v == v.roundToDouble() ? '${v.round()}' : '$v';
    if (_dest.point != null) WidgetsBinding.instance.addPostFrameCallback((_) => _quote());
  }

  // ---- Punto de recogida ----

  /// Sin direcciones guardadas, se recoge en la ubicación de la empresa.
  bool get _noSaved => (_c.addresses ?? const []).isEmpty;

  String get _choice {
    if (_originChoice != null) return _originChoice!;
    final main = _c.mainAddress;
    return main == null ? '' : '${main['id']}';
  }

  Map<String, dynamic>? get _savedOrigin {
    for (final a in _c.addresses ?? const <Map<String, dynamic>>[]) {
      if ('${a['id']}' == _choice) return a;
    }
    return null;
  }

  LatLng? get _originPoint {
    if (_choice == _other) return _origin.point;
    final a = _savedOrigin;
    if (a != null) return shipPoint(a['lat'], a['lng']);
    return shipPoint(_c.profile['latitude'], _c.profile['longitude']);
  }

  Map<String, dynamic>? get _otherOrigin => _choice != _other || _origin.point == null
      ? null
      : {
          'address': _origin.text.text.trim(),
          'lat': _origin.point!.latitude,
          'lng': _origin.point!.longitude,
          'contact': _originContact.text.trim(),
          'phone': _originPhone.text.trim(),
        };

  void _chooseOrigin(String choice) {
    setState(() => _originChoice = choice);
    _quote();
  }

  // ---- Direcciones escritas ----

  void _onTyped(_PlaceField f, String value) {
    f.timer?.cancel();
    final query = value.trim();
    final revision = ++f.revision;
    // Lo escrito ya no es el punto marcado.
    setState(() {
      f.point = null;
      f.note = null;
      f.searching = query.length >= 3;
      if (query.length < 3) f.suggestions = const [];
      _clearQuote();
    });
    if (query.length < 3) return;
    f.timer = Timer(const Duration(milliseconds: 350), () async {
      var found = const <ShippingPlace>[];
      try {
        found = await _deps.search(
            query,
            _c.country,
            shipPoint(_c.profile['latitude'], _c.profile['longitude']) ??
                const LatLng(-14.8333, -64.9));
      } catch (_) {}
      if (!mounted || revision != f.revision) return;
      setState(() {
        f.suggestions = found;
        f.searching = false;
        f.note = found.isEmpty
            ? 'No encontramos esa dirección. Prueba con otra escritura o toca el mapa para marcar el punto.'
            : null;
      });
    });
  }

  void _pickPlace(_PlaceField f, LatLng point, String label) {
    f.timer?.cancel();
    f.revision++;
    setState(() {
      f.point = point;
      f.text.text = label;
      f.suggestions = const [];
      f.searching = false;
      f.note = null;
    });
    _quote();
  }

  // ---- Ruta y precio ----

  void _clearQuote() {
    _quoteRevision++;
    _route = const [];
    _km = _minutes = _fee = null;
    _quoteError = null;
    _routing = false;
  }

  Future<({List<LatLng> route, double? km, double? minutes, double? fee, String? error})> _fetch(
      LatLng from, LatLng to,
      {void Function(List<LatLng>)? onRoute}) async {
    final r = await _deps.route(from, to);
    final meters = r.meters;
    if (meters == null || meters <= 0) {
      return (
        // Sin ruta por calles no se dibuja la recta de respaldo.
        route: const <LatLng>[],
        km: null,
        minutes: null,
        fee: null,
        error: 'No se pudo calcular la ruta. Elige otro punto o intenta de nuevo.'
      );
    }
    final km = double.parse((meters / 1000).toStringAsFixed(3));
    final minutes = double.parse(
        ((r.seconds ?? 0) / 60).clamp(1, 600).toDouble().toStringAsFixed(1));
    onRoute?.call(r.points);
    final q = await _c.repo.quote(
      originId: _savedOrigin?['id'],
      origin: _otherOrigin,
      dest: to,
      km: km,
      minutes: minutes,
    );
    return (route: r.points, km: km, minutes: minutes, fee: shipNum(q['fee']), error: null);
  }

  Future<void> _quote() async {
    final from = _originPoint, to = _dest.point;
    setState(_clearQuote);
    if (from == null || to == null) return;
    final revision = _quoteRevision;
    setState(() => _routing = true);
    try {
      final q = await _fetch(from, to);
      if (!mounted || revision != _quoteRevision) return;
      setState(() {
        _route = q.route;
        _km = q.km;
        _minutes = q.minutes;
        _fee = q.fee;
        _quoteError = q.error;
        _routing = false;
      });
    } catch (e) {
      if (!mounted || revision != _quoteRevision) return;
      setState(() {
        _quoteError = shippingError(e);
        _routing = false;
      });
    }
  }

  Future<void> _openBigMap() async {
    final from = _originPoint;
    if (from == null) {
      shipSnack(context, 'Completa la dirección, el contacto y el teléfono de recogida.');
      return;
    }
    final res = await showCourierPointPicker(
      context,
      origin: from,
      country: _c.country,
      currency: _c.currency,
      initialPoint: _dest.point,
      initialLabel: _dest.text.text,
      initialRoute: _route,
      initialKm: _km,
      initialMinutes: _minutes,
      initialFee: _fee,
      placeholder: !_deps.tiles,
      fetchQuote: (point, {onRoute}) => _fetch(from, point, onRoute: onRoute),
    );
    if (res != null && mounted) _pickPlace(_dest, res.point, res.label);
  }

  // ---- Envío ----

  double? get _packageValue => _withValue ? shipParseAmount(_value.text) : null;

  String? _problem() {
    if (_choice == _other &&
        (_origin.point == null ||
            _originContact.text.trim().isEmpty ||
            _originPhone.text.replaceAll(RegExp(r'\D'), '').length <
                (_c.country == 'pa' ? 7 : 8))) {
      return 'Completa la dirección, el contacto y el teléfono de recogida.';
    }
    if (_dest.point == null) return 'Elige la dirección de entrega.';
    if (_name.text.trim().length < 2) return 'Escribe el nombre de quien recibe.';
    if (_phone.text.replaceAll(RegExp(r'\D'), '').length < 8) {
      return 'Escribe el teléfono de quien recibe.';
    }
    if (_description.text.trim().length < 2) return 'Escribe qué vas a enviar.';
    if (_withValue && (_packageValue ?? 0) <= 0) return 'Escribe el valor del paquete.';
    if (_fee == null) return _quoteError ?? 'Elige la dirección de entrega.';
    return null;
  }

  Future<void> _submit() async {
    // Un segundo toque mientras se envía no hace nada.
    if (_sending) return;
    final problem = _problem();
    if (problem != null) {
      shipSnack(context, problem);
      return;
    }
    final saved = _savedOrigin;
    final payload = <String, dynamic>{
      if (saved?['id'] != null) 'origin_id': saved!['id'],
      if (_otherOrigin != null) 'origin': _otherOrigin,
      'dest_address': _dest.text.text.trim(),
      'dest_lat': _dest.point!.latitude,
      'dest_lng': _dest.point!.longitude,
      'dest_reference': _reference.text.trim(),
      'recipient_name': _name.text.trim(),
      'recipient_phone': _phone.text.trim(),
      'description': _description.text.trim(),
      'size': _size,
      'notes': _notes.text.trim(),
      'payer': _payer,
      'package_value': _packageValue,
      'ready_minutes': _ready,
      'distance_km': _km,
      'duration_min': _minutes,
    };
    // Reintentar lo mismo usa el mismo id: el servidor no crea un segundo envío.
    final signature = jsonEncode(payload);
    if (signature != _clientSignature) {
      _clientSignature = signature;
      _clientId = shipClientId();
    }
    setState(() => _sending = true);
    try {
      final r = await _c.repo.create({...payload, 'client_id': _clientId});
      if (!mounted) return;
      shipSnack(context, 'Envío pedido. Estamos buscando un repartidor.');
      final id = '${r['id']}';
      _c.search = '';
      _c.filter = ShipmentFilter.active;
      await _c.refresh(quiet: true);
      if (mounted) widget.onCreated(id);
    } catch (e) {
      if (mounted) shipSnack(context, shippingError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // ---- Pantalla ----

  Widget _field(TextEditingController controller, String label,
          {IconData? icon,
          TextInputType? keyboard,
          String? helper,
          int lines = 1,
          ValueChanged<String>? onChanged,
          Widget? suffix}) =>
      TextField(
        controller: controller,
        keyboardType: keyboard,
        maxLines: lines,
        maxLength: lines > 1 ? 400 : null,
        textCapitalization: keyboard == null
            ? TextCapitalization.sentences
            : TextCapitalization.none,
        onChanged: onChanged ?? (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: label,
          helperText: helper,
          counterText: '',
          prefixIcon: icon == null ? null : Icon(icon, size: 20),
          suffixIcon: suffix,
          alignLabelWithHint: true,
        ),
      );

  List<Widget> _placeExtras(_PlaceField f) => [
        if (f.searching || f.note != null)
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 6),
            child: Row(children: [
              if (f.searching) ...[
                const SizedBox(
                    width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(f.searching ? 'Buscando direcciones…' : f.note!,
                    style: shipMuted13),
              ),
            ]),
          ),
        for (final s in f.suggestions)
          Material(
            type: MaterialType.transparency,
            child: ListTile(
            dense: true,
            leading: const Icon(Icons.place_outlined),
            title: Text(s.label, maxLines: 2, overflow: TextOverflow.ellipsis),
            onTap: () => _pickPlace(f, LatLng(s.latitude, s.longitude), s.label),
          )),
      ];

  Widget _map() {
    final from = _originPoint, to = _dest.point;
    return SizedBox(
      height: 230,
      child: ShipMap(
        tiles: _deps.tiles,
        onTap: _openBigMap,
        fit: [if (from != null) from, if (to != null) to, ..._route],
        lines: [
          if (to != null && _route.length > 1)
            Polyline(points: _route, strokeWidth: 5, color: ExpressColors.blue),
        ],
        markers: [
          if (from != null)
            Marker(
                point: from,
                width: 44,
                height: 44,
                child: const Icon(Icons.storefront_rounded, size: 34, color: RUi.blue)),
          if (to != null)
            Marker(
                point: to,
                width: 44,
                height: 52,
                alignment: Alignment.topCenter,
                child: const Icon(Icons.location_pin, size: 40, color: Color(0xFF22A350))),
        ],
        overlays: [Positioned(top: 8, right: 8, child: ShipBigMapButton(onTap: _openBigMap))],
      ),
    );
  }

  Widget _originStep() {
    final list = _c.addresses ?? const <Map<String, dynamic>>[];
    final tiles = <Widget>[
      for (final a in list)
        ShipChoice(
          icon: Icons.storefront_rounded,
          title: shipText(a['title']),
          sub: shipText(a['address']),
          selected: _choice == '${a['id']}',
          onTap: () => _chooseOrigin('${a['id']}'),
        ),
      if (_noSaved && _c.addresses != null)
        ShipChoice(
          icon: Icons.storefront_rounded,
          title: shipText(_c.profile['name']),
          sub: shipText(_c.profile['address']),
          selected: _choice != _other,
          onTap: () => _chooseOrigin(''),
        ),
      ShipChoice(
        icon: Icons.place_outlined,
        title: 'Otra dirección',
        sub: 'Un punto solo para este envío',
        selected: _choice == _other,
        onTap: () => _chooseOrigin(_other),
      ),
    ];
    return ShipStep(1, '¿Dónde lo recogemos?', children: [
      if (_c.addresses == null && _c.addressError != null) ...[
        Text(_c.addressError!, style: const TextStyle(color: ExpressColors.coral)),
        TextButton.icon(
            onPressed: _c.loadAddresses,
            icon: const Icon(Icons.refresh),
            label: const Text('Reintentar')),
      ],
      // De a tres en el escritorio, todas las de una fila con la misma altura.
      for (var i = 0; i < tiles.length; i += shipWide(context) ? 3 : 1) ...[
        if (i > 0) const SizedBox(height: 12),
        if (shipWide(context))
          ShipRow(children: [
            for (var j = i; j < i + 3; j++)
              j < tiles.length ? tiles[j] : const SizedBox.shrink(),
          ])
        else
          tiles[i],
      ],
      if (_choice == _other) ...[
        const SizedBox(height: 14),
        _field(_origin.text, 'Dirección de recogida *',
            icon: Icons.place_outlined, onChanged: (v) => _onTyped(_origin, v)),
        ..._placeExtras(_origin),
        const SizedBox(height: 14),
        ShipRow(children: [
          _field(_originContact, 'Quién entrega *', icon: Icons.person_outline),
          _field(_originPhone, 'Teléfono de quien entrega *',
              icon: Icons.phone_outlined, keyboard: TextInputType.phone),
        ]),
      ],
    ]);
  }

  Widget _payerStep() => ShipStep(5, '¿Quién paga el envío?', children: [
        ShipRow(children: [
          ShipChoice(
            icon: Icons.storefront_rounded,
            title: 'Lo paga la empresa',
            sub: 'Se paga al recoger',
            selected: _payer == 'company',
            onTap: () => setState(() => _payer = 'company'),
          ),
          ShipChoice(
            icon: Icons.person_outline,
            title: 'Lo paga el destinatario',
            sub: 'Se paga al recibir',
            selected: _payer == 'recipient',
            onTap: () => setState(() => _payer = 'recipient'),
          ),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          const Expanded(
            child: Text('Cobrar también el valor del paquete',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          Semantics(
            label: 'Cobrar también el valor del paquete',
            child: RSwitch(
                value: _withValue, onChanged: (v) => setState(() => _withValue = v)),
          ),
        ]),
        if (_withValue) ...[
          const SizedBox(height: 14),
          _field(_value, 'Valor del paquete (${shipSymbol(_c.currency)}) *',
              keyboard: const TextInputType.numberWithOptions(decimal: true)),
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('El repartidor te paga el paquete al recogerlo y lo cobra al entregarlo.',
                style: shipMuted13),
          ),
        ],
      ]);

  Widget _summary() {
    final fee = _fee;
    final companyPays = _payer == 'company';
    Widget body;
    if (_routing) {
      body = const Row(children: [
        SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        SizedBox(width: 10),
        Expanded(child: Text('Calculando la ruta y la tarifa…')),
      ]);
    } else if (_quoteError != null) {
      body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_quoteError!, style: const TextStyle(color: ExpressColors.coral)),
        TextButton.icon(
            onPressed: _quote,
            icon: const Icon(Icons.refresh),
            label: const Text('Reintentar')),
      ]);
    } else if (fee == null) {
      body = const Text('Elige la dirección de entrega para ver la ruta y el costo.',
          style: shipMuted);
    } else {
      body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ShipLine('Distancia', '${_km!.toStringAsFixed(1)} km · ${_minutes!.round()} min'),
        ShipLine('Quién paga el envío', companyPays ? 'La empresa' : 'El destinatario'),
        const SizedBox(height: 8),
        Row(children: [
          const Expanded(child: Text('Costo del envío', style: shipMuted)),
          Text(shipMoney(fee, _c.currency),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
        ]),
        const SizedBox(height: 10),
        ShipCollections(
          currency: _c.currency,
          lines: shipmentCollections(
              fee: fee, companyPays: companyPays, packageValue: _packageValue),
        ),
      ]);
    }
    return RCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (shipWide(context)) ...[_map(), const SizedBox(height: 16)],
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

  Widget _steps() {
    final wide = shipWide(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _originStep(),
      ShipStep(2, '¿A dónde lo llevamos?', children: [
        _field(_dest.text, 'Dirección de entrega *',
            icon: Icons.place_outlined, onChanged: (v) => _onTyped(_dest, v)),
        ..._placeExtras(_dest),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _openBigMap,
            icon: const Icon(Icons.map_outlined),
            label: const Text('Elegir en el mapa'),
          ),
        ),
        const SizedBox(height: 14),
        _field(_reference, 'Referencia (opcional)'),
        if (!wide) ...[const SizedBox(height: 10), _map()],
      ]),
      ShipStep(3, '¿Quién lo recibe?', children: [
        ShipRow(gap: 14, children: [
          _field(_name, 'Nombre de quien recibe *', icon: Icons.person_outline),
          _field(_phone, 'Teléfono de quien recibe *',
              icon: Icons.phone_outlined, keyboard: TextInputType.phone),
        ]),
      ]),
      ShipStep(4, '¿Qué enviamos?', children: [
        _field(_description, 'Descripción corta *', helper: 'Ej. documentos, ropa, repuesto'),
        const SizedBox(height: 14),
        ShipRow(children: [
          for (final (key, title, sub) in shipmentSizes)
            ShipChoice(
              icon: switch (key) {
                'small' => Icons.mail_outline,
                'medium' => Icons.shopping_bag_outlined,
                _ => Icons.inbox_outlined,
              },
              title: title,
              sub: sub,
              selected: _size == key,
              onTap: () => setState(() => _size = key),
            ),
        ]),
        const SizedBox(height: 14),
        _field(_notes, 'Nota para el repartidor (opcional)', lines: 2),
      ]),
      _payerStep(),
      ShipStep(6, '¿Cuándo está listo?', children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final m in [0, 5, 10, 15, 20, 30, 45, 60])
            RFilterPill(m == 0 ? 'Listo ahora' : '$m min',
                selected: _ready == m, onTap: () => setState(() => _ready = m)),
        ]),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final wide = shipWide(context);
    return RPage(maxWidth: 1180, children: [
      const RSectionTitle('Nuevo envío',
          sub: 'Un repartidor recoge el paquete y lo entrega.'),
      if (wide)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _steps()),
          const SizedBox(width: 18),
          SizedBox(width: 340, child: _summary()),
        ])
      else ...[
        _steps(),
        _summary(),
      ],
    ]);
  }
}
