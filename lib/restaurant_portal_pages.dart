import 'dart:async';

import 'package:flutter/material.dart';

import 'design/express_skeleton.dart';
import 'business_hours.dart';
import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'design/express_tokens.dart';
import 'merchant_noun.dart';
import 'money_format.dart';
import 'restaurant_store_link.dart';
import 'restaurant_ui.dart';
import 'restaurant_image_upload_field.dart';
import 'restaurant_location_picker.dart';
import 'restaurant_web_tools.dart';
import 'services/express_service.dart';

Future<dynamic> _rpc(String fn, Map<String, dynamic> params) => supabase.rpc(
      fn,
      params: {...params, 'p_channel': ExpressRuntimeChannel.name},
    );

Map<String, dynamic> _asMap(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _asList(Object? v) => v is List
    ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : <Map<String, dynamic>>[];

String _err(Object e) => ExpressRuntimeChannel.userSafeError(e,
    fallback: 'No se pudo completar la acción. Intenta de nuevo.');

void _snack(BuildContext context, String text) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));
}


Widget _loadingOrError(
    {required bool loading, String? error, required VoidCallback retry}) {
  if (loading) return const ExpressSkeleton(ExpressSkeletonKind.list);
  return Center(
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(error ?? 'No se pudo cargar.', textAlign: TextAlign.center),
      const SizedBox(height: 12),
      FilledButton.icon(
          onPressed: retry,
          icon: const Icon(Icons.refresh),
          label: const Text('Reintentar')),
    ]),
  );
}

bool _wide(BuildContext context) => MediaQuery.sizeOf(context).width >= 900;

// ───────────────────────────── Perfil ─────────────────────────────

class RestaurantProfilePage extends StatefulWidget {
  const RestaurantProfilePage(
      {super.key, required this.merchantId, this.debugProfile});
  final String merchantId;

  /// Solo para capturas sin red: perfil ya cargado.
  final Map<String, dynamic>? debugProfile;

  @override
  State<RestaurantProfilePage> createState() => _RestaurantProfilePageState();
}

class _RestaurantProfilePageState extends State<RestaurantProfilePage> {
  Map<String, dynamic>? _p;
  String? _error;
  bool _saving = false;
  final _description = TextEditingController();
  String _savedAddress = '';
  final _minimum = TextEditingController();
  final _etaMin = TextEditingController();
  final _etaMax = TextEditingController();
  final _image = TextEditingController();
  final _cover = TextEditingController();
  final _transfer = TextEditingController();
  final _bannerTitle = TextEditingController();
  final _bannerSubtitle = TextEditingController();
  final _bannerImage = TextEditingController();
  bool _bannerActive = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_description, _image, _cover]) {
      c.addListener(() {
        if (mounted) setState(() {});
      });
    }
    if (widget.debugProfile != null) {
      _fill(widget.debugProfile!);
      _p = widget.debugProfile;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    for (final c in [
      _description, _minimum, _etaMin, _etaMax, _image, _cover, _transfer,
      _bannerTitle, _bannerSubtitle, _bannerImage
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _canEdit {
    final role = _p?['role']?.toString();
    return role == 'owner' || role == 'manager';
  }

  void _fill(Map<String, dynamic> p) {
    String t(String k) => p[k]?.toString() ?? '';
    _description.text = t('description');
    _savedAddress = t('address');
    _minimum.text = p['minimum_order'] == null
        ? ''
        : (double.tryParse(t('minimum_order')) ?? 0).toStringAsFixed(0);
    _etaMin.text = t('eta_min_minutes');
    _etaMax.text = t('eta_max_minutes');
    _image.text = t('image_url');
    _cover.text = t('cover_image_url');
    _transfer.text = t('transfer_instructions');
    _bannerTitle.text = t('store_banner_title');
    _bannerSubtitle.text = t('store_banner_subtitle');
    _bannerImage.text = t('store_banner_image_url');
    _bannerActive = p['store_banner_active'] == true;
  }

  Future<void> _load() async {
    setState(() {
      _p = null;
      _error = null;
    });
    try {
      final p = _asMap(await _rpc(
          'marketplace_merchant_profile', {'p_merchant_id': widget.merchantId}));
      if (!mounted) return;
      _fill(p);
      setState(() => _p = p);
    } catch (e) {
      if (mounted) setState(() => _error = _err(e));
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await _rpc('marketplace_merchant_update_profile', {
        'p_merchant_id': widget.merchantId,
        'p_description': _description.text,
        'p_image_url': _image.text,
        'p_cover_image_url': _cover.text,
        // El RPC borra la dirección si llega vacía: se reenvía la vigente. La ubicación
        // se cambia solo con el buscador (marketplace_merchant_set_location).
        'p_address': _savedAddress,
        'p_minimum_order': double.tryParse(_minimum.text.trim()),
        'p_eta_min': int.tryParse(_etaMin.text.trim()),
        'p_eta_max': int.tryParse(_etaMax.text.trim()),
        'p_transfer_instructions': _transfer.text,
        // Banner de ofertas de la tienda (solo lo muestran los comercios de
        // supermercado). Vacío quita el texto o la imagen.
        if (_isMarket(_p ?? const {})) ...{
          'p_store_banner_title': _bannerTitle.text,
          'p_store_banner_subtitle': _bannerSubtitle.text,
          'p_store_banner_image_url': _bannerImage.text,
          'p_store_banner_active': _bannerActive,
        },
      });
      _snack(context, 'Perfil guardado.');
    } catch (e) {
      _snack(context, _err(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(String label, TextEditingController c,
          {int lines = 1, TextInputType? type, String? hint}) =>
      TextField(
        controller: c,
        enabled: _canEdit,
        maxLines: lines,
        keyboardType: type,
        decoration: InputDecoration(labelText: label, hintText: hint),
      );

  Widget _info(String label, String value) => Padding(
        padding: const EdgeInsets.only(top: 9),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 104,
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 13, color: ExpressColors.textMuted))),
          Expanded(
              child: Text(value,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700))),
        ]),
      );

  Widget _logo(String name, String url) {
    final initial = name.trim().isEmpty ? 'E' : name.trim()[0].toUpperCase();
    final fallback = Container(
      decoration: const BoxDecoration(gradient: RUi.heroGradient),
      alignment: Alignment.center,
      child: Text(initial,
          style: const TextStyle(
              fontSize: 32, fontWeight: FontWeight.w900, color: Colors.white)),
    );
    return Container(
      width: 84,
      height: 84,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: ExpressColors.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(color: Color(0x1A0F172A), blurRadius: 12, offset: Offset(0, 4))
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: url.isEmpty
            ? fallback
            : Image.network(url,
                fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback),
      ),
    );
  }

  Widget _header(Map<String, dynamic> p, String currency) {
    final name = p['name']?.toString() ?? '';
    final cover = _cover.text.trim();
    final logo = _image.text.trim();
    final desc = _description.text.trim();
    final rating = p['rating'];
    final reviews = int.tryParse('${p['review_count'] ?? 0}') ?? 0;
    final etaMin = p['eta_min_minutes'];
    final etaMax = p['eta_max_minutes'];
    final chips = <Widget>[
      if (rating != null)
        RChip(reviews == 0 ? '$rating' : '$rating · $reviews',
            icon: Icons.star_rounded, color: ExpressColors.amber),
      if (etaMin != null && etaMax != null)
        RChip('$etaMin–$etaMax min',
            icon: Icons.schedule_rounded, color: RUi.blue),
      if (p['delivery_fee'] != null)
        RChip('Envío ${expressMoney(p['delivery_fee'], currency)}',
            icon: Icons.delivery_dining_rounded, color: RUi.green),
    ];
    final gradient = Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF7C2D0E), Color(0xFFC2410C), Color(0xFFF59E0B)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
      ),
    );
    return Container(
      width: double.infinity,
      decoration: RUi.card(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Stack(clipBehavior: Clip.none, children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(
                top: Radius.circular(RUi.radius)),
            child: SizedBox(
              height: RUi.wide(context) ? 150 : 110,
              width: double.infinity,
              child: cover.isEmpty
                  ? gradient
                  : Image.network(cover,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => gradient),
            ),
          ),
          Positioned(left: 20, bottom: -40, child: _logo(name, logo)),
        ]),
        const SizedBox(height: 48),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name.isEmpty ? 'Tu ${merchantNoun(p['category_key']?.toString())}' : name,
                style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: ExpressColors.text)),
            if (desc.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(desc,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: ExpressColors.textMuted)),
              ),
            const SizedBox(height: 12),
            StoreShareButton(merchantId: widget.merchantId),
            if (chips.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: chips),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _form(String currency) => RCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const RSectionTitle('Información', size: 16),
          _field('Descripción', _description, lines: 3),
          const SizedBox(height: 16),
          RGrid(minWidth: 180, children: [
            _field('Pedido mínimo ($currency)', _minimum,
                type: TextInputType.number, hint: '0'),
            _field('Preparación mín. (min)', _etaMin,
                type: TextInputType.number),
            _field('Preparación máx. (min)', _etaMax,
                type: TextInputType.number),
          ]),
          const SizedBox(height: 16),
          RGrid(minWidth: 240, children: [
            RestaurantImageUploadField(
                controller: _image, label: 'Logo', enabled: _canEdit),
            RestaurantImageUploadField(
                controller: _cover, label: 'Portada', enabled: _canEdit),
          ]),
          const SizedBox(height: 18),
          _field('Instrucciones de pago por transferencia', _transfer,
              lines: 3, hint: 'Banco, cuenta, titular…'),
          if (_canEdit) ...[
            const SizedBox(height: 14),
            Align(alignment: Alignment.centerRight, child: _saveButton()),
          ],
        ]),
      );

  /// El banner solo lo usa la tienda estilo supermercado.
  bool _isMarket(Map<String, dynamic> p) => p['category_key'] == 'markets';

  /// Banner de ofertas que el cliente ve en la tienda estilo supermercado.
  Widget _bannerCard() => RCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const RSectionTitle('Banner de ofertas de la tienda', size: 16),
          const Text(
              'Se muestra entre las categorías y las filas de productos. Al tocarlo el cliente ve las ofertas del día.',
              style: TextStyle(color: ExpressColors.textMuted, fontSize: 13)),
          const SizedBox(height: 10),
          Row(children: [
            const Expanded(child: Text('Mostrar banner')),
            RSwitch(
              value: _bannerActive,
              onChanged:
                  _canEdit ? (v) => setState(() => _bannerActive = v) : null,
            ),
          ]),
          const SizedBox(height: 8),
          _field('Título', _bannerTitle, hint: 'Ej. Ofertas de la semana'),
          const SizedBox(height: 14),
          _field('Subtítulo', _bannerSubtitle, hint: 'Ej. Hasta 30% menos'),
          const SizedBox(height: 14),
          RestaurantImageUploadField(
              controller: _bannerImage,
              label: 'Imagen del banner',
              enabled: _canEdit),
          if (_canEdit) ...[
            const SizedBox(height: 16),
            Align(alignment: Alignment.centerRight, child: _saveButton()),
          ],
        ]),
      );

  Widget _locationCard(Map<String, dynamic> p) => RCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          RSectionTitle('Ubicación ${merchantNounOf(p['category_key']?.toString())}', size: 16),
          Text(
              _canEdit
                  ? 'Busca la dirección y elige una sugerencia, o toca el mapa para ajustar el punto. Esta es la ubicación que se usa para distancia, envío y ruta.'
                  : 'Solo el dueño o el encargado pueden cambiar la ubicación.',
              style: const TextStyle(
                  color: ExpressColors.textMuted, fontSize: 13)),
          const SizedBox(height: 14),
          RestaurantLocationPicker(
            merchantId: widget.merchantId,
            countryCode: p['country_code']?.toString() ?? 'BO',
            canEdit: _canEdit,
            initialAddress: _savedAddress,
            initialLatitude: double.tryParse(p['latitude']?.toString() ?? ''),
            initialLongitude: double.tryParse(p['longitude']?.toString() ?? ''),
            placeholderMap: widget.debugProfile != null,
            onSaved: (address, lat, lng) => setState(() {
              _savedAddress = address;
              _p = {...p, 'address': address, 'latitude': lat, 'longitude': lng};
            }),
          ),
        ]),
      );

  Widget _saveButton() => FilledButton.icon(
        onPressed: _saving ? null : _save,
        icon: _saving
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.save_outlined),
        label: const Text('Guardar cambios'),
      );

  Widget _side(Map<String, dynamic> p, String currency) {
    final hours = formatBusinessHours(p['business_hours']);
    final address = _savedAddress.trim();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      RCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const RSectionTitle('Ubicación', size: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: ExpressColors.raised,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(children: [
              const Icon(Icons.location_on_rounded, color: RUi.red, size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Text(address.isEmpty ? 'Sin dirección' : address,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      RCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const RSectionTitle('Datos de Express', size: 16),
          _info('Nombre', p['name']?.toString() ?? '—'),
          _info('Categoría', p['category_key']?.toString() ?? '—'),
          _info(
              'Costo de envío',
              p['delivery_fee'] == null
                  ? '—'
                  : expressMoney(p['delivery_fee'], currency)),
          _info(
              'Calificación',
              (p['review_count'] ?? 0) == 0
                  ? (p['rating'] == null ? 'Sin reseñas' : '${p['rating']}')
                  : '${p['rating']} (${p['review_count']} reseñas)'),
          _info('Horario', hours.isEmpty ? 'Sin horario configurado' : hours),
          const SizedBox(height: 12),
          Text(
              'El nombre, la categoría y el costo de envío los define Express.',
              style: TextStyle(fontSize: 12, color: ExpressColors.textMuted)),
        ]),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    if (p == null) {
      return _loadingOrError(
          loading: _error == null, error: _error, retry: _load);
    }
    final currency = p['currency']?.toString() ?? 'BOB';
    final wide = _wide(context);
    return RPage(maxWidth: 1100, children: [
      RSectionTitle('Perfil ${merchantNounOf(p['category_key']?.toString())}',
          sub: _canEdit
              ? 'Lo que escribas aquí lo ven tus clientes.'
              : 'Solo el dueño o el encargado pueden editar el perfil.',
          trailing: wide && _canEdit ? _saveButton() : null),
      _header(p, currency),
      const SizedBox(height: 14),
      if (wide)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              flex: 3,
              child: Column(children: [
                _form(currency),
                if (_isMarket(p)) ...[
                  const SizedBox(height: 14),
                  _bannerCard(),
                ],
                const SizedBox(height: 14),
                _locationCard(p),
              ])),
          const SizedBox(width: 16),
          Expanded(flex: 2, child: _side(p, currency)),
        ])
      else ...[
        _form(currency),
        if (_isMarket(p)) ...[
          const SizedBox(height: 14),
          _bannerCard(),
        ],
        const SizedBox(height: 14),
        _locationCard(p),
        const SizedBox(height: 14),
        _side(p, currency),
      ],
    ]);
  }
}

// ───────────────────────────── Horarios ─────────────────────────────

const _dayShort = {
  'mon': 'Lun',
  'tue': 'Mar',
  'wed': 'Mié',
  'thu': 'Jue',
  'fri': 'Vie',
  'sat': 'Sáb',
  'sun': 'Dom',
};

class RestaurantHoursPage extends StatefulWidget {
  const RestaurantHoursPage(
      {super.key, required this.merchantId, this.debugProfile});
  final String merchantId;

  /// Solo para capturas sin red: perfil ya cargado.
  final Map<String, dynamic>? debugProfile;

  @override
  State<RestaurantHoursPage> createState() => _RestaurantHoursPageState();
}

class _RestaurantHoursPageState extends State<RestaurantHoursPage> {
  Map<String, List<({String from, String to})>>? _hours;
  bool _canEdit = false;
  String? _error;
  bool _saving = false;
  String? _editing;

  @override
  void initState() {
    super.initState();
    final dbg = widget.debugProfile;
    if (dbg != null) {
      final role = dbg['role']?.toString();
      _canEdit = role == 'owner' || role == 'manager';
      _hours = parseBusinessHours(dbg['business_hours']);
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _hours = null;
      _error = null;
    });
    try {
      final p = _asMap(await _rpc(
          'marketplace_merchant_profile', {'p_merchant_id': widget.merchantId}));
      if (!mounted) return;
      final role = p['role']?.toString();
      setState(() {
        _canEdit = role == 'owner' || role == 'manager';
        _hours = parseBusinessHours(p['business_hours']);
      });
    } catch (e) {
      if (mounted) setState(() => _error = _err(e));
    }
  }

  Future<void> _pick(String day, int index, bool isFrom) async {
    final list = _hours![day]!;
    final current = isFrom ? list[index].from : list[index].to;
    final parts = current.split(':');
    final initial = TimeOfDay(
        hour: int.tryParse(parts.first) ?? 9,
        minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0);
    final picked = await showTimePicker(
        context: context,
        initialTime: initial,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: child!));
    if (picked == null) return;
    final text =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    setState(() {
      list[index] = isFrom
          ? (from: text, to: list[index].to)
          : (from: list[index].from, to: text);
    });
  }

  Future<void> _save() async {
    // Un tramo puede terminar al día siguiente; solo se rechaza el que abre y
    // cierra a la misma hora.
    for (final day in businessHourDayKeys) {
      for (final r in _hours![day]!) {
        if (!businessRangeValid(r.from, r.to)) {
          _snack(context,
              '${businessHourDayNames[day]}: la apertura y el cierre no pueden ser la misma hora.');
          return;
        }
      }
    }
    setState(() => _saving = true);
    try {
      await _rpc('marketplace_merchant_update_hours', {
        'p_merchant_id': widget.merchantId,
        'p_hours': businessHoursToJson(_hours!),
      });
      _snack(context, 'Horarios guardados.');
    } catch (e) {
      _snack(context, _err(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _copyToOthers(String day) {
    final source = _hours![day]!;
    setState(() {
      for (final d in businessHourDayKeys) {
        if (d != day) _hours![d] = List.of(source);
      }
    });
    _snack(context, 'Horario de ${businessHourDayNames[day]} copiado a los demás días.');
  }

  double _h(String t) {
    final p = t.split(':');
    return (double.tryParse(p.first) ?? 0) +
        (double.tryParse(p.length > 1 ? p[1] : '0') ?? 0) / 60;
  }

  static const _axisStart = 6.0;
  static const _axisEnd = 24.0;

  Widget _axis(double labelW, double switchW, bool narrow) {
    final ticks = narrow ? [6, 10, 14, 18, 22] : [6, 8, 10, 12, 14, 16, 18, 20, 22];
    return Padding(
      padding: EdgeInsets.only(left: labelW, right: switchW),
      child: LayoutBuilder(builder: (context, c) {
        return SizedBox(
          height: 20,
          // Cada hora centrada sobre su marca, aunque sobresalga del carril.
          child: Stack(clipBehavior: Clip.none, children: [
            for (final h in ticks)
              Positioned(
                left: c.maxWidth * (h - _axisStart) / (_axisEnd - _axisStart) - 14,
                width: 28,
                child: Text('${h}h',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 12, color: ExpressColors.textFaint)),
              ),
          ]),
        );
      }),
    );
  }

  Widget _timeline(List<({String from, String to})> ranges, bool narrow) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      double x(double h) =>
          w * (h.clamp(_axisStart, _axisEnd) - _axisStart) / (_axisEnd - _axisStart);
      // Si cierra al día siguiente, la barra llega hasta el final del día.
      double end(({String from, String to}) r) =>
          businessRangeOvernight(r.from, r.to) ? _axisEnd : _h(r.to);
      return Container(
        height: 36,
        decoration: BoxDecoration(
          color: ExpressColors.raised,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Stack(children: [
          for (var i = 1; i < 9; i++)
            Positioned(
                left: w * i / 9,
                top: 0,
                bottom: 0,
                child: const VerticalDivider(
                    width: 1, thickness: 1, color: ExpressColors.border)),
          if (ranges.isEmpty)
            const Center(
                child: Text('Cerrado',
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: ExpressColors.textFaint))),
          for (final r in ranges)
            if (x(end(r)) - x(_h(r.from)) > 2)
              Positioned(
                left: x(_h(r.from)),
                width: x(end(r)) - x(_h(r.from)),
                top: 3,
                bottom: 3,
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                        colors: [Color(0xFF2F6BFF), ExpressColors.blue]),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  // En el teléfono solo lleva texto el tramo que ocupa casi medio día.
                  child: (narrow
                          ? x(end(r)) - x(_h(r.from)) <= w * .45
                          : x(end(r)) - x(_h(r.from)) < 64)
                      ? null
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('${r.from} – ${r.to}',
                              style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white)),
                        ),
                ),
              ),
        ]),
      );
    });
  }

  Widget _editor(String day, Map<String, List<({String from, String to})>> hours) {
    final list = hours[day]!;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ExpressColors.ground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ExpressColors.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (list.isEmpty)
          const Text('Cerrado. Activa el día para agregar un horario.',
              style: TextStyle(color: ExpressColors.textMuted))
        else
          for (var i = 0; i < list.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton(
                        onPressed: () => _pick(day, i, true),
                        child: Text(list[i].from)),
                    const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: Text('a')),
                    OutlinedButton(
                        onPressed: () => _pick(day, i, false),
                        child: Text(list[i].to)),
                    if (list[i].to.compareTo('00:00') > 0 &&
                        businessRangeOvernight(list[i].from, list[i].to))
                      const Padding(
                          padding: EdgeInsets.only(left: 10),
                          child: Text('Cierra al día siguiente',
                              style: TextStyle(
                                  fontSize: 13,
                                  color: ExpressColors.textMuted))),
                    if (list.length > 1)
                      IconButton(
                          tooltip: 'Quitar tramo',
                          onPressed: () => setState(() => list.removeAt(i)),
                          icon: const Icon(Icons.close)),
                  ]),
            ),
        if (list.isNotEmpty)
          Wrap(spacing: 8, children: [
            if (list.length < 4)
              TextButton.icon(
                  onPressed: () =>
                      setState(() => list.add((from: '18:00', to: '22:00'))),
                  icon: const Icon(Icons.add),
                  label: const Text('Agregar tramo')),
            TextButton.icon(
                onPressed: () => _copyToOthers(day),
                icon: const Icon(Icons.copy_all_outlined),
                label: const Text('Copiar a los demás días')),
          ]),
      ]),
    );
  }

  Widget _dayRow(String day,
      Map<String, List<({String from, String to})>> hours, bool narrow,
      double labelW, double switchW, bool today) {
    final list = hours[day]!;
    final open = _editing == day;
    return Container(
      padding: EdgeInsets.symmetric(vertical: 7, horizontal: narrow ? 6 : 10),
      decoration: BoxDecoration(
        color: today ? ExpressColors.blueInk : null,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          SizedBox(
            width: labelW,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      narrow
                          ? _dayShort[day]!
                          : businessHourDayNames[day]!,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (today)
                    const Padding(
                        padding: EdgeInsets.only(top: 3),
                        child: RChip('Hoy', color: RUi.blue)),
                ]),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _canEdit
                  ? () => setState(() => _editing = open ? null : day)
                  : null,
              child: _timeline(list, narrow),
            ),
          ),
          SizedBox(
            width: switchW,
            child: _canEdit
                ? Align(
                    alignment: Alignment.centerRight,
                    child: RSwitch(
                      value: list.isNotEmpty,
                      onChanged: (on) => setState(() => hours[day] = on
                          ? [(from: '09:00', to: '22:00')]
                          : <({String from, String to})>[]),
                    ))
                : null,
          ),
        ]),
        if (narrow && list.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(left: labelW, top: 5),
            child: Text(list.map((r) => '${r.from} – ${r.to}').join(' · '),
                style: const TextStyle(
                    fontSize: 13, color: ExpressColors.textMuted)),
          ),
        if (open && _canEdit)
          _editor(day, hours),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hours = _hours;
    if (hours == null) {
      return _loadingOrError(
          loading: _error == null, error: _error, retry: _load);
    }
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final labelW = narrow ? 52.0 : 100.0;
    const switchW = 54.0;
    final todayKey = businessHourDayKeys[DateTime.now().weekday - 1];
    final todayRanges = hours[todayKey]!;
    final save = _canEdit
        ? FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.save_outlined),
            label: const Text('Guardar horarios'),
          )
        : null;
    final weekly = RCard(
      padding: narrow
          ? const EdgeInsets.symmetric(horizontal: 8, vertical: 14)
          : const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: narrow ? 6 : 0),
          child: RSectionTitle('Horario semanal',
              sub: _canEdit
                  ? 'Toca un día para editar sus tramos.'
                  : 'Solo el dueño o el encargado pueden editar los horarios.'),
        ),
        _axis(labelW + (narrow ? 6 : 10), switchW + (narrow ? 6 : 10), narrow),
        for (final day in businessHourDayKeys)
          _dayRow(day, hours, narrow, labelW, switchW, day == todayKey),
      ]),
    );
    final todayCard = RCard(
      color: todayRanges.isEmpty ? null : ExpressColors.mintInk,
      border: todayRanges.isEmpty ? null : ExpressColors.mintInk,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('HOY · ${businessHourDayNames[todayKey]!.toUpperCase()}',
            style: const TextStyle(
                fontSize: 12,
                letterSpacing: .5,
                fontWeight: FontWeight.w700,
                color: ExpressColors.textSoft)),
        const SizedBox(height: 3),
        Text(todayRanges.isEmpty ? 'Cerrado' : 'Atiendes hoy',
            style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color:
                    todayRanges.isEmpty ? ExpressColors.textSoft : RUi.green)),
        const SizedBox(height: 3),
        Text(
            todayRanges.isEmpty
                ? 'No atiendes hoy según tu horario.'
                : todayRanges.map((r) => '${r.from} – ${r.to}').join(' · '),
            style: const TextStyle(color: ExpressColors.text)),
      ]),
    );
    return RPage(maxWidth: 1100, children: [
      RSectionTitle('Horarios',
          sub: 'Tus clientes ven estos horarios. Un día sin tramos aparece cerrado.',
          trailing: narrow ? null : save),
      if (narrow && save != null) ...[
        Align(alignment: Alignment.centerRight, child: save),
        const SizedBox(height: 12),
      ],
      if (_wide(context))
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 3, child: weekly),
          const SizedBox(width: 16),
          Expanded(flex: 1, child: todayCard),
        ])
      else ...[
        todayCard,
        const SizedBox(height: 14),
        weekly,
      ],
    ]);
  }
}

// ───────────────────────────── Categorías ─────────────────────────────

class RestaurantCategoriesPage extends StatefulWidget {
  const RestaurantCategoriesPage({
    super.key,
    required this.merchantId,
    this.debugCategories,
    this.debugProfile,
  });
  final String merchantId;

  /// Solo para capturas sin red: categorías y perfil ya cargados.
  final List<Map<String, dynamic>>? debugCategories;
  final Map<String, dynamic>? debugProfile;

  @override
  State<RestaurantCategoriesPage> createState() =>
      _RestaurantCategoriesPageState();
}

class _RestaurantCategoriesPageState extends State<RestaurantCategoriesPage> {
  List<Map<String, dynamic>>? _cats;
  Map<String, dynamic> _profile = const {};
  bool _canEdit = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final dbg = widget.debugCategories;
    if (dbg != null) {
      _cats = dbg;
      _profile = widget.debugProfile ?? const {};
      final role = _profile['role']?.toString();
      _canEdit = role == 'owner' || role == 'manager';
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final results = await Future.wait<dynamic>([
        _rpc('marketplace_merchant_categories_all',
            {'p_merchant_id': widget.merchantId}),
        _rpc('marketplace_merchant_profile', {'p_merchant_id': widget.merchantId}),
      ]);
      if (!mounted) return;
      final profile = _asMap(results[1]);
      final role = profile['role']?.toString();
      setState(() {
        _cats = _asList(results[0]);
        _profile = profile;
        _canEdit = role == 'owner' || role == 'manager';
      });
    } catch (e) {
      if (mounted) setState(() => _error = _err(e));
    }
  }

  Future<void> _edit(Map<String, dynamic>? cat) async {
    final controller = TextEditingController(text: cat?['name']?.toString() ?? '');
    final imageController =
        TextEditingController(text: cat?['image_url']?.toString() ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(cat == null ? 'Nueva categoría' : 'Editar categoría'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: controller,
                autofocus: true,
                maxLength: 60,
                decoration: const InputDecoration(labelText: 'Nombre', counterText: '')),
            const SizedBox(height: 10),
            // La foto se ve en la cuadrícula de categorías de la tienda estilo
            // supermercado; sin foto se muestra la inicial.
            RestaurantImageUploadField(
                controller: imageController,
                label: 'Foto de la categoría (opcional)',
                enabled: true),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Guardar')),
        ],
      ),
    );
    final name = controller.text.trim();
    final image = imageController.text.trim();
    controller.dispose();
    imageController.dispose();
    if (ok != true) return;
    try {
      await _rpc('marketplace_merchant_upsert_category', {
        'p_merchant_id': widget.merchantId,
        'p_category_id': cat?['id'],
        'p_name': name,
        // Vacío quita la foto; no enviarlo la deja como está. Solo se envía si hay
        // foto nueva o había una que quitar.
        if (image.isNotEmpty || (cat?['image_url']?.toString() ?? '').isNotEmpty)
          'p_image_url': image,
      });
      await _load();
    } catch (e) {
      _snack(context, _err(e));
    }
  }

  Future<void> _toggle(Map<String, dynamic> cat, bool active) async {
    try {
      await _rpc('marketplace_merchant_set_category_active', {
        'p_merchant_id': widget.merchantId,
        'p_category_id': cat['id'],
        'p_active': active,
      });
      setState(() => cat['active'] = active);
    } catch (e) {
      _snack(context, _err(e));
    }
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    final cats = _cats!;
    if (newIndex > oldIndex) newIndex -= 1;
    setState(() => cats.insert(newIndex, cats.removeAt(oldIndex)));
    try {
      await _rpc('marketplace_merchant_set_categories_order', {
        'p_merchant_id': widget.merchantId,
        'p_ids': [for (final c in cats) c['id']],
      });
    } catch (e) {
      _snack(context, _err(e));
      await _load();
    }
  }

  Widget _row(Map<String, dynamic> c, int index) {
    final active = c['active'] != false;
    final count = int.tryParse('${c['product_count'] ?? 0}') ?? 0;
    return Opacity(
      key: ValueKey(c['id']),
      opacity: active ? 1 : .6,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: RUi.card(),
        child: Row(children: [
          if (_canEdit)
            ReorderableDragStartListener(
              index: index,
              child: const Padding(
                padding: EdgeInsets.fromLTRB(0, 8, 8, 8),
                child: Icon(Icons.drag_indicator_rounded,
                    color: ExpressColors.textFaint),
              ),
            )
          else
            const SizedBox(width: 8),
          Container(
            width: 44,
            height: 44,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              gradient: RUi.foodGradient,
              borderRadius: BorderRadius.circular(12),
            ),
            child: (c['image_url']?.toString() ?? '').isEmpty
                ? const Icon(Icons.restaurant_menu_rounded,
                    color: RUi.amber, size: 22)
                : Image.network(c['image_url'].toString(),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(
                        Icons.restaurant_menu_rounded,
                        color: RUi.amber,
                        size: 24)),
          ),
          SizedBox(width: RUi.wide(context) ? 12 : 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c['name']?.toString() ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text('$count producto${count == 1 ? '' : 's'}',
                  style: const TextStyle(
                      fontSize: 13, color: ExpressColors.textMuted)),
            ]),
          ),
          RChip(active ? 'Visible' : 'Oculta',
              color: active ? RUi.green : ExpressColors.textMuted),
          if (_canEdit) ...[
            SizedBox(width: RUi.wide(context) ? 12 : 8),
            RSwitch(value: active, onChanged: (v) => _toggle(c, v)),
            IconButton(
                tooltip: 'Editar',
                onPressed: () => _edit(c),
                icon: const Icon(Icons.edit_outlined)),
          ],
        ]),
      ),
    );
  }

  Widget _preview(List<Map<String, dynamic>> cats) {
    final name = _profile['name']?.toString() ?? '';
    final visible = [
      for (final c in cats)
        if (c['active'] != false) c['name']?.toString() ?? ''
    ];
    final facts = <String>[
      if (_profile['rating'] != null) 'Calif. ${_profile['rating']}',
      if (_profile['eta_min_minutes'] != null &&
          _profile['eta_max_minutes'] != null)
        '${_profile['eta_min_minutes']}–${_profile['eta_max_minutes']} min',
      if (_profile['delivery_fee'] != null)
        'envío ${expressMoney(_profile['delivery_fee'], _profile['currency']?.toString() ?? 'BOB')}',
    ];
    return RCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('ASÍ LO VE EL CLIENTE',
            style: TextStyle(
                fontSize: 11.5,
                letterSpacing: .6,
                fontWeight: FontWeight.w800,
                color: ExpressColors.textMuted)),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
              color: RUi.navy, borderRadius: BorderRadius.circular(20)),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: ExpressColors.surface,
                borderRadius: BorderRadius.circular(16)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name.isEmpty ? 'Tu ${merchantNoun(_profile['category_key']?.toString())}' : name,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w900)),
              if (facts.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(facts.join(' · '),
                      style: const TextStyle(
                          fontSize: 13, color: ExpressColors.textMuted)),
                ),
              const SizedBox(height: 12),
              if (visible.isEmpty)
                const Text('No hay categorías visibles.',
                    style: TextStyle(color: ExpressColors.textMuted))
              else
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (var i = 0; i < visible.length; i++)
                    RChip(visible[i],
                        color: i == 0 ? RUi.blue : null, solid: i == 0),
                ]),
              const SizedBox(height: 14),
              const Divider(height: 1),
              const SizedBox(height: 12),
              const Text('Debajo se listan los productos de la categoría elegida.',
                  style: TextStyle(
                      fontSize: 12, color: ExpressColors.textMuted)),
            ]),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cats = _cats;
    if (cats == null) {
      return _loadingOrError(
          loading: _error == null, error: _error, retry: _load);
    }
    final wide = _wide(context);
    final list = cats.isEmpty
        ? const REmpty(
            icon: Icons.category_outlined,
            title: 'Todavía no tienes categorías',
            sub: 'Crea la primera para organizar tu menú.')
        : ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorder: _canEdit ? _reorder : (_, __) {},
            children: [
              for (var i = 0; i < cats.length; i++) _row(cats[i], i),
            ],
          );
    final add = _canEdit
        ? FilledButton.icon(
            onPressed: () => _edit(null),
            icon: const Icon(Icons.add),
            label: const Text('Nueva categoría'))
        : null;
    // En el teléfono el botón baja a la línea siguiente, a la derecha.
    final below = !RUi.wide(context) && add != null;
    return RPage(maxWidth: 1100, children: [
      RSectionTitle('Categorías de productos',
          sub: _canEdit
              ? 'Organiza tu menú. Arrastra para cambiar el orden en que el cliente lo ve.'
              : 'Solo el dueño o el encargado pueden editar las categorías.',
          trailing: below ? null : add),
      if (below) ...[
        Align(alignment: Alignment.centerRight, child: add),
        const SizedBox(height: 12),
      ],
      if (wide && cats.isNotEmpty && _profile.isNotEmpty)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 3, child: list),
          const SizedBox(width: 18),
          Expanded(flex: 2, child: _preview(cats)),
        ])
      else
        list,
    ]);
  }
}

// ───────────────────────────── Reportes ─────────────────────────────

class RestaurantReportsPage extends StatefulWidget {
  const RestaurantReportsPage(
      {super.key,
      required this.merchantId,
      this.categoryKey,
      this.debugData,
      this.debugCurrency});
  final String merchantId;

  /// Categoría del comercio: define si los textos dicen «restaurante» o «supermercado».
  final String? categoryKey;

  /// Solo para capturas sin red: reporte ya cargado.
  final Map<String, dynamic>? debugData;
  final String? debugCurrency;

  @override
  State<RestaurantReportsPage> createState() => _RestaurantReportsPageState();
}

class _RestaurantReportsPageState extends State<RestaurantReportsPage> {
  int _days = 30;
  String _group = 'day';
  Map<String, dynamic>? _data;
  String _currency = 'BOB';
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.debugData != null) {
      _data = widget.debugData;
      _currency = widget.debugCurrency ?? 'BOB';
    } else {
      _load();
    }
  }

  String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _load() async {
    setState(() {
      _data = null;
      _error = null;
    });
    try {
      final to = DateTime.now();
      final from = to.subtract(Duration(days: _days - 1));
      final results = await Future.wait<dynamic>([
        _rpc('marketplace_merchant_report', {
          'p_merchant_id': widget.merchantId,
          'p_from': _iso(from),
          'p_to': _iso(to),
          'p_group': _group,
        }),
        _rpc('marketplace_merchant_profile', {'p_merchant_id': widget.merchantId}),
      ]);
      if (!mounted) return;
      setState(() {
        _data = _asMap(results[0]);
        _currency = _asMap(results[1])['currency']?.toString() ?? 'BOB';
      });
    } catch (e) {
      if (mounted) setState(() => _error = _err(e));
    }
  }

  void _exportCsv() {
    final rows = _asList(_data?['orders']);
    String esc(Object? v) {
      final t = (v ?? '').toString().replaceAll('"', '""');
      return '"$t"';
    }

    final b = StringBuffer('Pedido,Fecha,Estado,Pago,Total,Productos\n');
    for (final o in rows) {
      b.writeln([
        esc(o['id']?.toString().substring(0, 8).toUpperCase()),
        esc(o['created_at']),
        esc(_statusLabel(o['status']?.toString() ?? '')),
        esc(o['payment_method']),
        esc(o['total_amount']),
        esc(o['products_amount']),
      ].join(','));
    }
    restaurantDownloadText('reporte-pedidos-${_iso(DateTime.now())}.csv', b.toString());
    _snack(context, rows.isEmpty ? 'No hay pedidos en el periodo.' : 'Reporte descargado.');
  }

  String _statusLabel(String s) => switch (s) {
        'delivered' => 'Entregado',
        'cancelled' => 'Cancelado',
        'preparing' => 'Preparando',
        'ready' => 'Listo',
        'confirmed' => 'Confirmado',
        _ => 'En curso',
      };

  String _shortPeriod(String p) {
    final m = RegExp(r'^\d{4}-(\d{2})-(\d{2})').firstMatch(p);
    return m == null ? p : '${m.group(2)}/${m.group(1)}';
  }

  Widget _empty() => const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text('No hay datos para el periodo seleccionado.',
              style: TextStyle(color: ExpressColors.textMuted)),
        ),
      );

  Widget _salesCard(List<Map<String, dynamic>> series, double Function(Object?) n) {
    final values = [for (final s in series) n(s['sales'])];
    final labels = [for (final s in series) _shortPeriod(s['period']?.toString() ?? '')];
    final sub = switch (_group) {
      'week' => 'Por semana',
      'month' => 'Por mes',
      _ => 'Por día',
    };
    return RCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        RSectionTitle('Ventas por periodo', sub: '$sub · últimos $_days días'),
        if (series.isEmpty)
          _empty()
        else ...[
          // La misma proporción que el gráfico de la maqueta (612 × 180).
          AspectRatio(
            aspectRatio: 612 / 180,
            child: CustomPaint(
              size: Size.infinite,
              painter: _SalesChartPainter(values),
            ),
          ),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (final i in {0, labels.length ~/ 2, labels.length - 1})
              Text(labels[i],
                  style: const TextStyle(
                      fontSize: 12, color: ExpressColors.textFaint)),
          ]),
          const SizedBox(height: 8),
          Text(
              'Mejor periodo: ${expressMoney(values.reduce((a, b) => b > a ? b : a), _currency)}',
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: ExpressColors.textSoft)),
        ],
      ]),
    );
  }

  Widget _barsCard(String title, List<({String label, double value, String text})> items,
      Color color, {String? sub}) {
    final max = items.map((e) => e.value).fold<double>(0, (a, b) => b > a ? b : a);
    return RCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        RSectionTitle(title, sub: sub),
        if (items.isEmpty)
          _empty()
        else
          for (final i in items)
            RBar(
                label: i.label,
                value: i.text,
                fraction: max <= 0 ? 0 : i.value / max,
                color: color),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) {
      return _loadingOrError(
          loading: _error == null, error: _error, retry: _load);
    }
    final t = _asMap(d['totals']);
    final series = _asList(d['series']);
    final top = _asList(d['top_products']);
    final byHour = _asList(d['by_hour']);
    double n(Object? v) => double.tryParse(v?.toString() ?? '') ?? 0;
    final wide = _wide(context);
    final sales = _salesCard(series, n);
    final products = _barsCard(
      'Productos más vendidos',
      [
        for (var i = 0; i < top.length; i++)
          (
            label: '${i + 1}. ${top[i]['name'] ?? ''}',
            value: n(top[i]['quantity']),
            text: '${top[i]['quantity']} uds.'
          ),
      ],
      RUi.blue,
    );
    final hours = _barsCard(
      'Pedidos por hora',
      [
        for (final h in byHour)
          (
            label: '${h['hour'].toString().padLeft(2, '0')}:00',
            value: n(h['orders']),
            text: '${h['orders']}'
          ),
      ],
      ExpressColors.amber,
    );
    return RPage(maxWidth: 1100, children: [
      RSectionTitle('Reportes y analíticas',
          sub: 'Ventas y pedidos de tu ${merchantNoun(widget.categoryKey)}.',
          trailing: OutlinedButton.icon(
              onPressed: _exportCsv,
              icon: const Icon(Icons.download_outlined),
              label: const Text('Exportar CSV'))),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final days in [7, 30, 90])
          RFilterPill('$days días', selected: _days == days, onTap: () {
            _days = days;
            _load();
          }),
        const SizedBox(width: 8),
        for (final g in const [('day', 'Por día'), ('week', 'Por semana'), ('month', 'Por mes')])
          RFilterPill(g.$2, selected: _group == g.$1, onTap: () {
            _group = g.$1;
            _load();
          }),
      ]),
      const SizedBox(height: 14),
      RGrid(minWidth: wide ? 330 : 170, children: [
        RStat(
            label: 'Pedidos',
            value: '${t['orders'] ?? 0}',
            icon: Icons.receipt_long_outlined,
            color: RUi.blue),
        RStat(
            label: 'Ventas',
            value: expressMoney(t['sales'] ?? 0, _currency),
            icon: Icons.payments_outlined,
            color: RUi.green),
        RStat(
            label: 'Ticket promedio',
            value: expressMoney(t['average_ticket'] ?? 0, _currency),
            icon: Icons.sell_outlined,
            color: RUi.purple),
        RStat(
            label: 'Propinas',
            value: expressMoney(t['tips'] ?? 0, _currency),
            icon: Icons.volunteer_activism_outlined,
            color: RUi.amber),
        RStat(
            label: 'Artículos',
            value: '${t['items'] ?? 0}',
            icon: Icons.shopping_bag_outlined,
            color: RUi.blue),
        RStat(
            label: 'Completados',
            value: '${t['completion_rate'] ?? 0}%',
            icon: Icons.task_alt_rounded,
            color: RUi.green),
      ]),
      const SizedBox(height: 14),
      if (wide)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 3, child: Column(children: [sales, const SizedBox(height: 14), hours])),
          const SizedBox(width: 14),
          Expanded(flex: 2, child: products),
        ])
      else ...[
        sales,
        const SizedBox(height: 14),
        products,
        const SizedBox(height: 14),
        hours,
      ],
    ]);
  }
}

/// Línea de ventas con relleno degradado y rejilla suave.
class _SalesChartPainter extends CustomPainter {
  _SalesChartPainter(this.values);
  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    // Coordenadas de la maqueta: 612 × 180, máximo en 20 y cero en 170.
    final k = size.width / 612;
    final left = 6 * k, width = size.width - 12 * k;
    final base = 170 * k, h = 150 * k;
    final grid = Paint()
      ..color = ExpressColors.border
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = base - h * i / 3;
      canvas.drawLine(Offset(left, y), Offset(left + width, y), grid);
    }
    if (values.isEmpty) return;
    final maxV = values.fold<double>(0, (a, b) => b > a ? b : a);
    final n = values.length;
    Offset pt(int i) => Offset(
          n == 1 ? size.width / 2 : left + width * i / (n - 1),
          base - (maxV <= 0 ? 0 : h * values[i] / maxV),
        );
    final line = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < n; i++) {
      line.lineTo(pt(i).dx, pt(i).dy);
    }
    final fill = Path.from(line)
      ..lineTo(pt(n - 1).dx, base)
      ..lineTo(pt(0).dx, base)
      ..close();
    canvas.drawPath(fill, Paint()..color = RUi.blue.withValues(alpha: .13));
    canvas.drawPath(
        line,
        Paint()
          ..color = RUi.blue
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * k
          ..strokeJoin = StrokeJoin.round);
    if (n <= 31) {
      final dot = Paint()..color = RUi.blue;
      final ring = Paint()..color = Colors.white;
      for (var i = 0; i < n; i++) {
        canvas.drawCircle(pt(i), 4.75 * k, ring);
        canvas.drawCircle(pt(i), 3.25 * k, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_SalesChartPainter old) => old.values != values;
}

// ───────────────────────────── Reseñas ─────────────────────────────

class RestaurantReviewsPage extends StatefulWidget {
  const RestaurantReviewsPage(
      {super.key, required this.merchantId, this.categoryKey, this.debugData});
  final String merchantId;

  /// Categoría del comercio: define si los textos dicen «restaurante» o «supermercado».
  final String? categoryKey;

  /// Solo para capturas sin red: reseñas ya cargadas.
  final Map<String, dynamic>? debugData;

  @override
  State<RestaurantReviewsPage> createState() => _RestaurantReviewsPageState();
}

class _RestaurantReviewsPageState extends State<RestaurantReviewsPage> {
  Map<String, dynamic>? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.debugData != null) {
      _data = widget.debugData;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _data = null;
      _error = null;
    });
    try {
      final d = _asMap(await _rpc(
          'marketplace_merchant_reviews', {'p_merchant_id': widget.merchantId}));
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = _err(e));
    }
  }

  Widget _stars(int n, {double size = 18}) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++)
          Icon(i <= n ? Icons.star_rounded : Icons.star_outline_rounded,
              size: size,
              color: i <= n ? RUi.amber : ExpressColors.textFaint),
      ]);

  String _ago(Object? iso) {
    final d = DateTime.tryParse(iso?.toString() ?? '')?.toLocal();
    if (d == null) return '';
    final now = DateTime.now();
    final days = DateTime(now.year, now.month, now.day)
        .difference(DateTime(d.year, d.month, d.day))
        .inDays;
    if (days <= 0) return 'Hoy';
    if (days == 1) return 'Ayer';
    if (days < 30) return 'Hace $days días';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  Widget _summary(Map<String, dynamic> summary, List<Map<String, dynamic>> reviews, int count) {
    final avg = double.tryParse('${summary['average'] ?? 0}') ?? 0;
    final dist = List<int>.filled(6, 0);
    for (final r in reviews) {
      final v = int.tryParse('${r['rating']}') ?? 0;
      if (v >= 1 && v <= 5) dist[v]++;
    }
    final total = dist.fold<int>(0, (a, b) => a + b);
    return RCard(
      child: Column(children: [
        Text(count == 0 ? '—' : avg.toStringAsFixed(1),
            style: const TextStyle(
                fontSize: 46,
                height: 1.1,
                fontWeight: FontWeight.w900,
                color: ExpressColors.text)),
        const SizedBox(height: 4),
        _stars(avg.round(), size: 26),
        const SizedBox(height: 6),
        Text(
            count == 0
                ? 'Aún no tienes reseñas'
                : '$count reseña${count == 1 ? '' : 's'}',
            style: const TextStyle(color: ExpressColors.textMuted)),
        if (total > 0) ...[
          const SizedBox(height: 10),
          for (var s = 5; s >= 1; s--)
            RBar(
                label: '$s estrella${s == 1 ? '' : 's'}',
                value: '${(dist[s] * 100 / total).round()}%',
                fraction: dist[s] / total,
                color: RUi.amber),
          if (total < count)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('Reparto según las últimas $total reseñas.',
                  style: const TextStyle(
                      fontSize: 12, color: ExpressColors.textMuted)),
            ),
        ],
      ]),
    );
  }

  Widget _reviewCard(Map<String, dynamic> r) {
    final rating = int.tryParse('${r['rating']}') ?? 0;
    final comment = r['comment']?.toString() ?? '';
    return RCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
                color: ExpressColors.blueInk, shape: BoxShape.circle),
            child: Text('$rating',
                style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: ExpressColors.blue)),
          ),
          const SizedBox(width: 12),
          _stars(rating),
          const Spacer(),
          Text(_ago(r['created_at']),
              style: const TextStyle(
                  fontSize: 12, color: ExpressColors.textFaint)),
        ]),
        if (comment.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(comment,
              style: const TextStyle(color: ExpressColors.text)),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) {
      return _loadingOrError(
          loading: _error == null, error: _error, retry: _load);
    }
    final summary = _asMap(d['summary']);
    final reviews = _asList(d['reviews']);
    final count = int.tryParse('${summary['count'] ?? 0}') ?? 0;
    final list = reviews.isEmpty
        ? const REmpty(
            icon: Icons.star_outline_rounded,
            title: 'Aún no hay reseñas',
            sub: 'Cuando tus clientes califiquen sus pedidos entregados, sus reseñas aparecerán aquí.')
        : Column(children: [for (final r in reviews) _reviewCard(r)]);
    return RPage(maxWidth: 1100, children: [
      RSectionTitle('Reseñas',
          sub: 'Lo que tus clientes dicen de tu ${merchantNoun(widget.categoryKey)}. El promedio se calcula solo con reseñas reales.'),
      // Sin ninguna reseña, solo el aviso (maqueta).
      if (count == 0 && reviews.isEmpty)
        list
      else if (_wide(context))
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 320, child: _summary(summary, reviews, count)),
          const SizedBox(width: 16),
          Expanded(child: list),
        ])
      else ...[
        _summary(summary, reviews, count),
        const SizedBox(height: 16),
        list,
      ],
    ]);
  }
}

// ───────────────────────────── Soporte ─────────────────────────────

/// Chat con el equipo de Express (usa la misma bandeja de soporte de la app).
class RestaurantSupportPage extends StatefulWidget {
  const RestaurantSupportPage({super.key, required this.service, this.debugMessages});
  final ExpressService service;

  /// Solo para capturas sin red: mensajes ya cargados (sin consulta ni temporizador).
  final List<Map<String, dynamic>>? debugMessages;

  @override
  State<RestaurantSupportPage> createState() => _RestaurantSupportPageState();
}

class _RestaurantSupportPageState extends State<RestaurantSupportPage> {
  List<Map<String, dynamic>> _messages = const [];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  Timer? _timer;
  bool _loaded = false;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.debugMessages != null) {
      _messages = widget.debugMessages!;
      _loaded = true;
      _toEnd();
      return;
    }
    _load();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });

  Future<void> _load({bool quiet = false}) async {
    try {
      final rows = await widget.service.supportMessages();
      if (!mounted) return;
      final grew = rows.length != _messages.length;
      setState(() {
        _messages = rows;
        _loaded = true;
        _error = null;
      });
      if (grew) _toEnd();
    } catch (e) {
      if (mounted && !quiet) {
        setState(() {
          _error = _err(e);
          _loaded = true;
        });
      }
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.service.sendSupportMessage(text);
      _input.clear();
      await _load();
    } catch (e) {
      _snack(context, _err(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _bubble(Map<String, dynamic> m) {
    final mine = m['sender_role'] == 'user';
    final bubble = Flexible(
      child: Container(
        constraints: BoxConstraints(
            maxWidth: (MediaQuery.sizeOf(context).width * .78).clamp(0, 520).toDouble()),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: mine ? RUi.blue : ExpressColors.surface,
          border: mine ? null : Border.all(color: ExpressColors.border),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(m['body']?.toString() ?? '',
            style: TextStyle(
                height: 1.35,
                color: mine ? Colors.white : ExpressColors.text)),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine) ...[
            const CircleAvatar(
                radius: 14,
                backgroundColor: ExpressColors.blueInk,
                child: Icon(Icons.support_agent_rounded,
                    size: 16, color: ExpressColors.blue)),
            const SizedBox(width: 8),
          ],
          bubble,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const ExpressSkeleton(ExpressSkeletonKind.chat);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: RCard(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                      gradient: RUi.heroGradient,
                      borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.support_agent_rounded,
                      color: Colors.white),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Soporte',
                            style: TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w900)),
                        Text('Escribe al equipo de Express. Te respondemos aquí.',
                            style: TextStyle(
                                fontSize: 13,
                                color: ExpressColors.textMuted)),
                      ]),
                ),
              ]),
            ),
          ),
          if (_error != null)
            Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_error!, textAlign: TextAlign.center)),
          Expanded(
            child: _messages.isEmpty
                ? const Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(26, 48, 26, 40),
                      child: _EmptyText(
                          'Aún no hay mensajes. Cuéntanos en qué te ayudamos.'),
                    ))
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
                    itemCount: _messages.length,
                    itemBuilder: (context, i) => _bubble(_messages[i])),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  minLines: 1,
                  maxLines: 4,
                  onSubmitted: (_) => _send(),
                  decoration: const InputDecoration(hintText: 'Escribe tu mensaje…'),
                ),
              ),
              const SizedBox(width: 10),
              IconButton.filled(
                  onPressed: _sending ? null : _send,
                  style: IconButton.styleFrom(
                      backgroundColor: RUi.blue,
                      foregroundColor: Colors.white,
                      fixedSize: const Size(46, 46)),
                  icon: const Icon(Icons.send_rounded, size: 20)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _EmptyText extends StatelessWidget {
  const _EmptyText(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(text,
      textAlign: TextAlign.center,
      style: const TextStyle(color: ExpressColors.textMuted));
}
