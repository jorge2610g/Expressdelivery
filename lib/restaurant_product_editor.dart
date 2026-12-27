import 'package:flutter/material.dart';

import 'design/express_tokens.dart';
import 'friendly_app_error.dart';
import 'money_format.dart';
import 'restaurant_image_upload_field.dart';
import 'restaurant_ui.dart';
import 'services/express_service.dart';

/// Editor completo de producto del portal de restaurantes (maqueta aprobada
/// 2026-12-16). Solo se abre con el interruptor `marketplace_merchant_payments_enabled`
/// encendido; sin él, el catálogo mantiene el diálogo de siempre.
///
/// [data] es la respuesta de `marketplace_product_editor_get`. Con `product` nulo la
/// misma pantalla crea el producto: los grupos se arman en memoria y se suben al
/// tocar «Crear producto».
class RestaurantProductEditorPage extends StatefulWidget {
  const RestaurantProductEditorPage({
    super.key,
    required this.merchantId,
    required this.data,
    this.service,
    this.categoryName,
  });

  final String merchantId;
  final Map<String, dynamic> data;
  final ExpressService? service;
  final String? categoryName;

  @override
  State<RestaurantProductEditorPage> createState() =>
      _RestaurantProductEditorPageState();
}

Map<String, dynamic> _m(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _l(Object? v) => v is List
    ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : <Map<String, dynamic>>[];
num _n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);

String _fmtDate(DateTime? d) => d == null
    ? 'Sin fecha'
    : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

class _RestaurantProductEditorPageState
    extends State<RestaurantProductEditorPage> {
  late final ExpressService _service = widget.service ?? ExpressService();
  late final Map<String, dynamic> _product = _m(widget.data['product']);
  late final String _currency = widget.data['currency']?.toString() ?? 'CLP';
  late final TextEditingController _name =
      TextEditingController(text: _product['name']?.toString() ?? '');
  late final TextEditingController _desc =
      TextEditingController(text: _product['description']?.toString() ?? '');
  late final TextEditingController _price =
      TextEditingController(text: _plain(_product['price']));
  late final TextEditingController _promo =
      TextEditingController(text: _plain(_product['promo_price']));
  late final TextEditingController _promoLabel =
      TextEditingController(text: _product['promo_label']?.toString() ?? '');
  late final TextEditingController _image =
      TextEditingController(text: _product['image_url']?.toString() ?? '');
  late bool _active = _product['active'] != false;
  late bool _featured = _product['is_featured'] == true;
  late String? _categoryId = _product['category_id']?.toString() ??
      (_creating && _categories.length == 1
          ? _categories.first['id']?.toString()
          : null);
  late DateTime? _from = _parse(_product['promo_start_at']);
  late DateTime? _to = _parse(_product['promo_end_at']);
  late List<Map<String, dynamic>> _groups = _l(widget.data['groups']);
  late final Set<String> _recommended = {
    for (final id in (widget.data['recommended_ids'] as List? ?? const []))
      id.toString()
  };
  bool _saving = false;

  // Solo al crear. Lo que ya llegó al servidor se recuerda para que reintentar
  // continúe sin duplicar el producto ni los grupos.
  late final bool _creating = _productId.isEmpty;
  String? _createdId;
  int _localSeq = 0;
  final List<String> _serverOrder = [];
  final Set<String> _dirtyGroups = {};
  final Set<String> _deletedGroups = {};
  bool _recommendedSent = false;

  bool get _locked => _creating && _saving;
  static bool _isLocal(Object? id) => '$id'.startsWith('local-');

  String get _productId => _product['id']?.toString() ?? '';
  List<Map<String, dynamic>> get _categories => _l(widget.data['categories']);
  List<Map<String, dynamic>> get _others => _l(widget.data['other_products']);

  static String _plain(Object? v) {
    if (v == null) return '';
    final n = _n(v);
    return n == n.roundToDouble() ? n.toInt().toString() : n.toString();
  }

  static DateTime? _parse(Object? v) =>
      v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    _price.dispose();
    _promo.dispose();
    _promoLabel.dispose();
    _image.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  num? get _promoValue => num.tryParse(_promo.text.trim());
  num get _priceValue => num.tryParse(_price.text.trim()) ?? 0;
  int get _percent {
    final p = _promoValue;
    if (p == null || _priceValue <= 0 || p >= _priceValue) return 0;
    return ((_priceValue - p) * 100 / _priceValue).round();
  }

  Future<void> _pickDate(bool from) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: (from ? _from : _to) ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (d == null) return;
    setState(() => from ? _from = d : _to = DateTime(d.year, d.month, d.day, 23, 59));
  }

  Future<void> _save() async {
    if (_saving) return;
    final price = num.tryParse(_price.text.trim());
    if (_name.text.trim().length < 2 || price == null || price < 0) {
      _snack('Completa el nombre y un precio válido.');
      return;
    }
    if (_categoryId == null) {
      _snack('Elige una categoría.');
      return;
    }
    final promoText = _promo.text.trim();
    final promo = promoText.isEmpty ? null : num.tryParse(promoText);
    if (promoText.isNotEmpty && (promo == null || promo < 0 || promo >= price)) {
      _snack('El precio con descuento debe ser menor al precio normal.');
      return;
    }
    if (_from != null && _to != null && !_to!.isAfter(_from!)) {
      _snack('La fecha final del descuento debe ser posterior a la inicial.');
      return;
    }
    if (_creating) {
      await _create(price, promo);
      return;
    }
    setState(() => _saving = true);
    try {
      await _service.marketplaceProductEditorSave(
        merchantId: widget.merchantId,
        productId: _productId,
        categoryId: _categoryId!,
        name: _name.text.trim(),
        description: _desc.text.trim(),
        price: price,
        active: _active,
        imageUrl: _image.text.trim(),
        isFeatured: _featured,
        promoPrice: promo,
        promoStart: _from,
        promoEnd: _to,
        // Sin precio de oferta la etiqueta se limpia; si no, solo se envía si hay
        // etiqueta o había una que quitar.
        promoLabel: promo == null
            ? ''
            : ((_promoLabel.text.trim().isNotEmpty ||
                    (_product['promo_label']?.toString() ?? '').isNotEmpty)
                ? _promoLabel.text.trim()
                : null),
      );
      await _service.marketplaceProductEditorSetRecommended(
          widget.merchantId, _productId, _recommended.toList());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      _snack(friendlyActionError('No se pudo guardar el producto', e));
      if (mounted) setState(() => _saving = false);
    }
  }

  /// El producto se guarda como no disponible hasta tener grupos y recomendados,
  /// así el cliente nunca lo ve a medias.
  Future<void> _create(num price, num? promo) async {
    // Foto de lo que se va a guardar: no cambia aunque se siga escribiendo.
    final category = _categoryId!;
    final name = _name.text.trim();
    final description = _desc.text.trim();
    final image = _image.text.trim();
    final label = _promoLabel.text.trim();
    final from = _from, to = _to;
    final active = _active, featured = _featured;
    final recommended = _recommended.toList();
    Future<void> save(bool visible) async {
      final out = await _service.marketplaceProductEditorSave(
        merchantId: widget.merchantId,
        productId: _createdId,
        categoryId: category,
        name: name,
        description: description,
        price: price,
        active: visible,
        imageUrl: image,
        isFeatured: featured,
        promoPrice: promo,
        promoStart: from,
        promoEnd: to,
        // Al reintentar, una etiqueta borrada también debe quitarse.
        promoLabel: promo == null
            ? ''
            : (label.isNotEmpty || _createdId != null ? label : null),
      );
      final id = out['id']?.toString() ?? _createdId;
      if (id == null || id.isEmpty) {
        throw StateError('El servidor no devolvió el producto.');
      }
      _createdId = id;
    }

    setState(() => _saving = true);
    try {
      final complete = _groups.isEmpty &&
          _deletedGroups.isEmpty &&
          recommended.isEmpty &&
          !_recommendedSent;
      if (complete) {
        await save(active);
      } else {
        await save(false);
        await _uploadGroups();
        if (recommended.isNotEmpty || _recommendedSent) {
          await _service.marketplaceProductEditorSetRecommended(
              widget.merchantId, _createdId!, recommended);
          _recommendedSent = true;
        }
        if (active) await save(true);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      _snack(friendlyActionError(
          _createdId == null
              ? 'No se pudo guardar el producto'
              : 'El producto quedó guardado como no disponible. Vuelve a tocar '
                  '«Crear» para terminar',
          e));
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Sube en orden lo pendiente: borrados, grupos nuevos o cambiados y el orden.
  Future<void> _uploadGroups() async {
    for (final id in _deletedGroups.toList()) {
      await _service.marketplaceProductEditorGroupDelete(widget.merchantId, id);
      _deletedGroups.remove(id);
      _serverOrder.remove(id);
    }
    for (var i = 0; i < _groups.length; i++) {
      final g = _groups[i];
      final local = _isLocal(g['id']);
      if (!local && !_dirtyGroups.contains(g['id'])) continue;
      final out = await _service.marketplaceProductEditorGroupUpsert(
        merchantId: widget.merchantId,
        productId: _createdId!,
        groupId: local ? null : g['id'].toString(),
        name: g['name'] as String,
        required: g['required'] == true,
        min: _n(g['min_select']).toInt(),
        max: _n(g['max_select']).toInt(),
        free: _n(g['free_select']).toInt(),
        active: true,
        options: _l(g['options']),
      );
      final id = local ? out['group_id']?.toString() : g['id'].toString();
      if (id == null) throw StateError('El servidor no devolvió el grupo.');
      // La versión del servidor trae los id reales de las opciones.
      _groups[i] = _l(out['groups']).firstWhere(
          (s) => s['id']?.toString() == id,
          orElse: () => {...g, 'id': id});
      _dirtyGroups.remove(id);
      if (local) _serverOrder.add(id);
    }
    final order = [for (final g in _groups) g['id'].toString()];
    if (order.join(',') != _serverOrder.join(',')) {
      await _service.marketplaceProductEditorGroupsReorder(
          widget.merchantId, _createdId!, order);
      _serverOrder
        ..clear()
        ..addAll(order);
    }
  }

  /// Al crear, agregar, editar o borrar un grupo solo cambia la memoria.
  void _applyLocalGroup(
      Map<String, dynamic>? group, Map<String, dynamic> res) {
    final id = group?['id']?.toString();
    final at = _groups.indexWhere((g) => g['id']?.toString() == id);
    setState(() {
      if (res['delete'] == true) {
        _groups = [..._groups]..removeAt(at);
        if (!_isLocal(id)) {
          _deletedGroups.add(id!);
          _dirtyGroups.remove(id);
        }
        return;
      }
      final next = <String, dynamic>{
        'id': id ?? 'local-${++_localSeq}',
        'name': res['name'],
        'required': res['required'],
        'min_select': res['min'],
        'max_select': res['max'],
        'free_select': _n(group?['free_select']).toInt(),
        'options': _l(res['options']),
      };
      if (group == null) {
        _groups = [..._groups, next];
      } else {
        _groups = [..._groups]..[at] = next;
        if (!_isLocal(id)) _dirtyGroups.add(id!);
      }
    });
  }

  Future<void> _editGroup(Map<String, dynamic>? group) async {
    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => RestaurantOptionGroupDialog(
          group: group, currency: _currency, canDelete: group != null),
    );
    if (res == null) return;
    if (_creating) {
      _applyLocalGroup(group, res);
      return;
    }
    try {
      final Map<String, dynamic> out;
      if (res['delete'] == true) {
        out = await _service.marketplaceProductEditorGroupDelete(
            widget.merchantId, group!['id'].toString());
      } else {
        out = await _service.marketplaceProductEditorGroupUpsert(
          merchantId: widget.merchantId,
          productId: _productId,
          groupId: group?['id']?.toString(),
          name: res['name'] as String,
          required: res['required'] as bool,
          min: res['min'] as int,
          max: res['max'] as int,
          free: _n(group?['free_select']).toInt(), // sin UI por ahora
          active: true,
          options: _l(res['options']),
        );
      }
      if (mounted) setState(() => _groups = _l(out['groups']));
    } catch (e) {
      _snack(friendlyActionError('No se pudo guardar el grupo', e));
    }
  }

  Future<void> _reorder(int from, int to) async {
    final next = [..._groups];
    next.insert(to, next.removeAt(from));
    setState(() => _groups = next);
    if (_creating) return;
    try {
      await _service.marketplaceProductEditorGroupsReorder(widget.merchantId,
          _productId, [for (final g in next) g['id'].toString()]);
    } catch (e) {
      _snack(friendlyActionError('No se pudo reordenar', e));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Si el producto ya se creó, salir con «atrás» también refresca el catálogo.
    return PopScope<bool>(
      canPop: !(_locked || _createdId != null),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) Navigator.pop(context, true);
      },
      child: _screen(),
    );
  }

  Widget _screen() {
    return Scaffold(
      backgroundColor: ExpressColors.ground,
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          final wide = c.maxWidth >= 900;
          final main = _mainColumn(wide);
          return Column(children: [
            _topBar(wide),
            Expanded(
              child: AbsorbPointer(
                absorbing: _locked,
                child: SingleChildScrollView(
                  padding: RUi.pagePadding(context),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1192),
                      child: wide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: main),
                                const SizedBox(width: 20),
                                SizedBox(width: 330, child: _preview()),
                              ],
                            )
                          : main,
                    ),
                  ),
                ),
              ),
            ),
          ]);
        }),
      ),
    );
  }

  Widget _topBar(bool wide) {
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_creating ? 'Nuevo producto' : 'Editar producto',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: wide ? 20 : 17, fontWeight: FontWeight.w900, color: ExpressColors.text)),
        Text(
          [
            'Productos',
            widget.categoryName ?? _categoryName() ?? 'Sin categoría',
            if (!_creating || _name.text.trim().isNotEmpty) _name.text,
          ].join(' › '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, color: ExpressColors.textMuted),
        ),
      ],
    );
    final compact = wide
        ? null
        : const ButtonStyle(padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)));
    final buttons = Row(mainAxisSize: MainAxisSize.min, children: [
      OutlinedButton(
          style: compact,
          onPressed: _saving
              ? null
              : () => Navigator.pop(context, _createdId != null),
          child: const Text('Cancelar')),
      const SizedBox(width: 8),
      FilledButton(
          style: compact,
          onPressed: _saving ? null : _save,
          child: Text(_creating
              ? (wide ? 'Crear producto' : 'Crear')
              : (wide ? 'Guardar producto' : 'Guardar'))),
    ]);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: wide ? 20 : 12, vertical: 10),
      decoration: const BoxDecoration(
        color: ExpressColors.surface,
        border: Border(bottom: BorderSide(color: ExpressColors.border)),
      ),
      child: Row(children: [
        Expanded(child: title),
        const SizedBox(width: 8),
        buttons,
      ]),
    );
  }

  String? _categoryName() {
    for (final c in _categories) {
      if (c['id']?.toString() == _categoryId) return c['name']?.toString();
    }
    return null;
  }

  Widget _section(String title, Widget child, {Widget? trailing}) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(18),
        decoration: RUi.card(),
        child: Material(
          type: MaterialType.transparency,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          LayoutBuilder(builder: (context, c) {
            final titleText = Text(title,
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: ExpressColors.text));
            if (trailing == null) return titleText;
            if (c.maxWidth < 520) {
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [titleText, const SizedBox(height: 10), trailing]);
            }
            return Row(children: [Expanded(child: titleText), trailing]);
          }),
          const SizedBox(height: 14),
          child,
        ])),
      );

  Widget _mainColumn(bool wide) {
    final nameField = TextField(
      controller: _name,
      onChanged: (_) => setState(() {}),
      decoration: const InputDecoration(labelText: 'Nombre'),
    );
    final catField = DropdownButtonFormField<String>(
      initialValue: _categories.any((c) => c['id']?.toString() == _categoryId)
          ? _categoryId
          : null,
      decoration: const InputDecoration(labelText: 'Categoría'),
      items: [
        for (final c in _categories)
          DropdownMenuItem(
              value: c['id'].toString(), child: Text('${c['name']}')),
      ],
      onChanged: (v) => setState(() => _categoryId = v),
    );
    final priceRow = [
      _field(_price, 'Precio normal $_currency', number: true),
      _discountField(),
      _promoLabelField(),
      _validityField(),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _section(
        '1 · Información básica',
        Column(children: [
          if (wide)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: nameField),
              const SizedBox(width: 12),
              Expanded(child: catField),
            ])
          else ...[nameField, const SizedBox(height: 12), catField],
          const SizedBox(height: 14),
          TextField(
              controller: _desc,
              maxLines: 2,
              style: const TextStyle(fontSize: 15, height: 1.4),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                  labelText: 'Descripción',
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 13))),
          const SizedBox(height: 12),
          RestaurantImageUploadField(
              controller: _image, label: 'Foto del producto', enabled: true),
        ]),
      ),
      _section(
        '2 · Precio y descuento',
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Dos columnas en computadora y una en el teléfono.
          if (wide)
            for (var i = 0; i < priceRow.length; i += 2) ...[
              if (i > 0) const SizedBox(height: 16),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: priceRow[i]),
                const SizedBox(width: 12),
                Expanded(child: priceRow[i + 1]),
              ]),
            ]
          else
            for (var i = 0; i < priceRow.length; i++) ...[
              if (i > 0) const SizedBox(height: 16),
              priceRow[i],
            ],
          const SizedBox(height: 12),
          Text(
            _percent > 0
                ? 'El cliente verá ${expressMoney(_priceValue, _currency)} tachado y '
                    '${expressMoney(_promoValue, _currency)}. Al terminar la fecha '
                    'vuelve solo al precio normal.'
                : 'Deja el precio con descuento vacío si no hay oferta.',
            style: const TextStyle(fontSize: 13, color: ExpressColors.textMuted),
          ),
        ]),
      ),
      _section(
        '3 · Opciones del producto',
        _groupsList(),
        trailing: OutlinedButton.icon(
            onPressed: _locked ? null : () => _editGroup(null),
            icon: const Icon(Icons.add),
            label: const Text('Agregar grupo de opciones')),
      ),
      if (wide)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _availability()),
          const SizedBox(width: 14),
          Expanded(child: _recommendations()),
        ])
      else ...[_availability(), _recommendations(), const SizedBox(height: 4), _preview()],
    ]);
  }

  Widget _field(TextEditingController c, String label, {bool number = false}) =>
      TextField(
        controller: c,
        keyboardType: number ? TextInputType.number : null,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: label),
      );

  Widget _discountField() => TextField(
        controller: _promo,
        keyboardType: TextInputType.number,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: 'Precio con descuento $_currency',
          suffixIcon: _percent > 0
              ? Padding(
                  padding: const EdgeInsets.all(10),
                  child: RChip('-$_percent%', color: RUi.red, solid: true))
              : null,
        ),
      );

  /// Texto de la insignia de la oferta (ej. «2x1», «Oferta»); vacío = «-X%».
  Widget _promoLabelField() => TextField(
        controller: _promoLabel,
        maxLength: 30,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(
            labelText: 'Etiqueta de la oferta',
            hintText: 'Ej. 2x1, Oferta',
            counterText: ''),
      );

  Widget _validityField() => InputDecorator(
        decoration: const InputDecoration(
            labelText: 'Vigencia',
            contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6)),
        child: Wrap(spacing: 8, runSpacing: 4, children: [
          TextButton(
              onPressed: () => _pickDate(true),
              child: Text('Desde: ${_fmtDate(_from)}')),
          TextButton(
              onPressed: () => _pickDate(false),
              child: Text('Hasta: ${_fmtDate(_to)}')),
          if (_from != null || _to != null)
            TextButton(
                onPressed: () => setState(() {
                      _from = null;
                      _to = null;
                    }),
                child: const Text('Quitar fechas')),
        ]),
      );

  Widget _groupsList() {
    if (_groups.isEmpty) {
      return const Text(
          'Aún no hay opciones. Agrega un grupo para ofrecer tamaños, extras o '
          'ingredientes que se pueden quitar.',
          style: TextStyle(color: ExpressColors.textMuted));
    }
    return ReorderableListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      onReorderItem: _reorder,
      children: [
        for (var i = 0; i < _groups.length; i++)
          Container(
            key: ValueKey(_groups[i]['id']),
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              border: Border.all(color: ExpressColors.border),
              borderRadius: BorderRadius.circular(14),
            ),
            child: _groupTile(i, _groups[i]),
          ),
      ],
    );
  }

  Widget _groupTile(int index, Map<String, dynamic> g) {
    final req = g['required'] == true;
    final max = _n(g['max_select']).toInt();
    final rule = max == 1 && req ? 'Elige 1' : 'Hasta $max';
    final options = _l(g['options']);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        ReorderableDragStartListener(
            index: index,
            child: const Icon(Icons.drag_indicator, size: 20, color: ExpressColors.textFaint)),
        const SizedBox(width: 8),
        Expanded(
          child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${g['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                RChip(req ? 'Obligatorio' : 'Opcional',
                    color: req ? RUi.red : null),
                RChip(rule, color: RUi.blue),
              ]),
        ),
        TextButton(
            onPressed: _locked ? null : () => _editGroup(g),
            child: const Text('Editar ›')),
      ]),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final o in options) _optionChip(o),
      ]),
    ]);
  }

  Widget _optionChip(Map<String, dynamic> o) {
    final off = o['active'] == false;
    final delta = _n(o['price_delta']);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: off ? ExpressColors.raised : ExpressColors.surface,
        border: Border.all(color: ExpressColors.border),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text.rich(style: const TextStyle(fontSize: 13), TextSpan(children: [
        TextSpan(
            text: off ? '${o['name']} (agotado)' : '${o['name']}',
            style: TextStyle(
                color: off ? ExpressColors.textFaint : ExpressColors.text,
                decoration: off ? TextDecoration.lineThrough : null)),
        if (!off && delta > 0)
          TextSpan(
              text: ' +${expressMoney(delta, _currency)}',
              style: const TextStyle(
                  color: RUi.green, fontWeight: FontWeight.w800)),
      ])),
    );
  }

  Widget _switchRow(String title, bool value, ValueChanged<bool> onChanged, [String? sub]) =>
      InkWell(
        onTap: () => onChanged(!value),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title),
              if (sub != null)
                Text(sub, style: const TextStyle(fontSize: 13, color: ExpressColors.textMuted)),
            ]),
          ),
          const SizedBox(width: 12),
          RSwitch(value: value, onChanged: onChanged),
        ]),
      );

  Widget _availability() => _section(
        '4 · Disponibilidad',
        Column(children: [
          _switchRow('Disponible ahora', _active, (v) => setState(() => _active = v)),
          const SizedBox(height: 16),
          _switchRow('Recomendado', _featured, (v) => setState(() => _featured = v),
              'Aparece primero en el menú del cliente.'),
        ]),
      );

  Widget _recommendations() {
    final byId = {for (final p in _others) p['id'].toString(): p['name']};
    final available =
        _others.where((p) => !_recommended.contains(p['id'].toString())).toList();
    return _section(
      '5 · Recomendar con este producto',
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (_creating && _recommended.isEmpty && available.isEmpty)
          const Text('Aún no hay otros productos para recomendar.',
              style: TextStyle(color: ExpressColors.textMuted)),
        for (final id in _recommended)
          InputChip(
            label: Text('${byId[id] ?? 'Producto'}'),
            onDeleted: () => setState(() => _recommended.remove(id)),
          ),
        if (available.isNotEmpty)
          PopupMenuButton<String>(
            onSelected: (id) => setState(() => _recommended.add(id)),
            itemBuilder: (_) => [
              for (final p in available)
                PopupMenuItem(value: p['id'].toString(), child: Text('${p['name']}')),
            ],
            child: const Chip(label: Text('+ Agregar')),
          ),
      ]),
    );
  }

  Widget _preview() {
    final promo = _percent > 0;
    final price = promo ? _promoValue : _priceValue;
    var total = price ?? 0;
    for (final g in _groups) {
      final opts = _l(g['options']).where((o) => o['active'] != false).toList();
      if (g['required'] == true && opts.isNotEmpty) {
        total += _n(opts.first['price_delta']);
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Padding(
        padding: EdgeInsets.only(bottom: 8),
        child: Text('ASÍ LO VE EL CLIENTE',
            style: TextStyle(
                fontSize: 11.5,
                letterSpacing: .5,
                fontWeight: FontWeight.w700,
                color: ExpressColors.textMuted)),
      ),
      Container(
        decoration: RUi.card(),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            height: 140,
            width: double.infinity,
            decoration: const BoxDecoration(gradient: RUi.foodGradient),
            child: _image.text.trim().isEmpty
                ? const Icon(Icons.restaurant, size: 44, color: Color(0xFFC2763A))
                : Image.network(_image.text.trim(),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        const Icon(Icons.restaurant, size: 44)),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Text(
                      _creating && _name.text.trim().isEmpty
                          ? 'Nombre del producto'
                          : _name.text,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w900)),
                ),
                if (promo) ...[
                  const SizedBox(width: 8),
                  RChip('-$_percent%', color: RUi.red, solid: true),
                ],
              ]),
              Text(_desc.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13, color: ExpressColors.textMuted)),
              const SizedBox(height: 6),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(expressMoney(price, _currency),
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w900)),
                if (promo) ...[
                  const SizedBox(width: 8),
                  Text(expressMoney(_priceValue, _currency),
                      style: const TextStyle(
                          fontSize: 13,
                          color: ExpressColors.textMuted,
                          decoration: TextDecoration.lineThrough)),
                ],
              ]),
            ]),
          ),
          for (final g in _groups) _previewGroup(g),
          Padding(
            padding: const EdgeInsets.all(14),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                  onPressed: null,
                  child: Text('Agregar · ${expressMoney(total, _currency)}')),
            ),
          ),
        ]),
      ),
    ]);
  }

  Widget _previewGroup(Map<String, dynamic> g) {
    final single = _n(g['max_select']) == 1;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: double.infinity,
        color: ExpressColors.raised,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        child: Row(children: [
          Expanded(
              child: Text('${g['name']}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
          g['required'] == true
              ? const RChip('Obligatorio', color: RUi.red)
              : Text('Hasta ${_n(g['max_select']).toInt()}',
                  style: const TextStyle(
                      fontSize: 12, color: ExpressColors.textMuted)),
        ]),
      ),
      for (final entry in _l(g['options']).asMap().entries)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontSize: 13),
            child: Row(children: [
            Icon(
                single
                    ? Icons.radio_button_unchecked
                    : Icons.check_box_outline_blank,
                size: 18,
                color: ExpressColors.textFaint),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                entry.value['active'] == false
                    ? '${entry.value['name']} · agotado'
                    : '${entry.value['name']}',
                style: TextStyle(
                    decoration:
                        entry.value['active'] == false ? TextDecoration.lineThrough : null),
              ),
            ),
            Text(
              _n(entry.value['price_delta']) == 0
                  ? ''
                  : '+${expressMoney(entry.value['price_delta'], _currency)}',
            ),
          ])),
        ),
    ]);
  }
}

/// Diálogo «Grupo de opciones» (maqueta 2). Devuelve `{name, required, min, max,
/// options:[{id?,name,price_delta,active}]}` o `{delete:true}`; no habla con el servidor.
class RestaurantOptionGroupDialog extends StatefulWidget {
  const RestaurantOptionGroupDialog({
    super.key,
    this.group,
    required this.currency,
    this.canDelete = false,
  });
  final Map<String, dynamic>? group;
  final String currency;
  final bool canDelete;

  @override
  State<RestaurantOptionGroupDialog> createState() =>
      _RestaurantOptionGroupDialogState();
}

class _OptRow {
  _OptRow({this.id, String name = '', String price = '0', this.active = true})
      : name = TextEditingController(text: name),
        price = TextEditingController(text: price);
  final String? id;
  final TextEditingController name;
  final TextEditingController price;
  bool active;
}

class _RestaurantOptionGroupDialogState
    extends State<RestaurantOptionGroupDialog> {
  late final TextEditingController _name =
      TextEditingController(text: widget.group?['name']?.toString() ?? '');
  late bool _required = widget.group?['required'] == true;
  late final TextEditingController _min = TextEditingController(
      text: '${widget.group == null ? 0 : _n(widget.group!['min_select']).toInt()}');
  late final TextEditingController _max = TextEditingController(
      text: '${widget.group == null ? 1 : _n(widget.group!['max_select']).toInt()}');
  late final List<_OptRow> _rows = [
    for (final o in _l(widget.group?['options']))
      _OptRow(
          id: o['id']?.toString(),
          name: o['name']?.toString() ?? '',
          price: _RestaurantProductEditorPageState._plain(o['price_delta']).isEmpty
              ? '0'
              : _RestaurantProductEditorPageState._plain(o['price_delta']),
          active: o['active'] != false),
  ];
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _min.dispose();
    _max.dispose();
    for (final r in _rows) {
      r.name.dispose();
      r.price.dispose();
    }
    super.dispose();
  }

  int _int(TextEditingController c, int fallback) =>
      int.tryParse(c.text.trim()) ?? fallback;

  void _submit() {
    final max = _int(_max, 1);
    var min = _int(_min, 0);
    if (_required && min < 1) min = 1;
    final rows = _rows.where((r) => r.name.text.trim().isNotEmpty).toList();
    String? err;
    if (_name.text.trim().isEmpty) {
      err = 'Escribe el nombre del grupo.';
    } else if (max < 1 || min > max) {
      err = 'El máximo debe ser al menos 1 y no menor que el mínimo.';
    } else if (rows.isEmpty) {
      err = 'Agrega al menos una opción.';
    } else if (rows.where((r) => r.active).length < min) {
      err = 'Hay menos opciones disponibles que el mínimo exigido.';
    } else if (rows.any((r) => num.tryParse(r.price.text.trim()) == null ||
        num.parse(r.price.text.trim()) < 0)) {
      err = 'Revisa los precios extra.';
    }
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    Navigator.pop(context, {
      'name': _name.text.trim(),
      'required': _required,
      'min': min,
      'max': max,
      'options': [
        for (final r in rows)
          {
            if (r.id != null) 'id': r.id,
            'name': r.name.text.trim(),
            'price_delta': num.parse(r.price.text.trim()),
            'active': r.active,
          }
      ],
    });
  }

  @override
  Widget build(BuildContext context) {
    final max = _int(_max, 1);
    final help = StringBuffer(
        'El cliente podrá elegir hasta $max ${max == 1 ? 'opción' : 'opciones'}.');
    return Dialog(
      constraints: const BoxConstraints(minWidth: 280, maxWidth: 640),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Expanded(
                  child: Text('Grupo de opciones',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                ),
                IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close)),
              ]),
              const SizedBox(height: 10),
              TextField(
                controller: _name,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                    labelText: 'Nombre del grupo (lo ve el cliente)'),
              ),
              const SizedBox(height: 14),
              Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.end, children: [
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  style: ButtonStyle(
                    backgroundColor: WidgetStateProperty.resolveWith(
                        (s) => s.contains(WidgetState.selected) ? RUi.navy : ExpressColors.surface),
                    foregroundColor: WidgetStateProperty.resolveWith(
                        (s) => s.contains(WidgetState.selected) ? Colors.white : ExpressColors.text),
                  ),
                  segments: const [
                    ButtonSegment(value: true, label: Text('Obligatorio')),
                    ButtonSegment(value: false, label: Text('Opcional')),
                  ],
                  selected: {_required},
                  onSelectionChanged: (s) => setState(() {
                    _required = s.first;
                    if (_required && _int(_min, 0) < 1) _min.text = '1';
                  }),
                ),
                _num(_min, 'Mínimo'),
                _num(_max, 'Máximo'),
              ]),
              const SizedBox(height: 8),
              Text(help.toString(),
                  style: const TextStyle(color: ExpressColors.textMuted)),
              const SizedBox(height: 16),
              const Text('OPCIONES',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: ExpressColors.text)),
              const SizedBox(height: 8),
              for (final r in _rows) _optionRow(r),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                  onPressed: () => setState(() => _rows.add(_OptRow())),
                  icon: const Icon(Icons.add),
                  label: const Text('Agregar opción')),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(_error!, style: const TextStyle(color: RUi.red)),
                ),
              const SizedBox(height: 16),
              _groupActions(),
            ],
          ),
        ),
      ),
    );
  }

  /// En el teléfono «Guardar grupo» baja a la línea siguiente.
  Widget _groupActions() => LayoutBuilder(builder: (context, c) {
        final first = [
          if (widget.canDelete)
            TextButton(
                onPressed: () => Navigator.pop(context, {'delete': true}),
                child: const Text('Eliminar grupo', style: TextStyle(color: RUi.red))),
          const Spacer(),
          OutlinedButton(
              onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        ];
        final save = FilledButton(onPressed: _submit, child: const Text('Guardar grupo'));
        if (c.maxWidth >= 440) {
          return Row(children: [...first, const SizedBox(width: 8), save]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: first),
          const SizedBox(height: 8),
          save,
        ]);
      });

  Widget _num(TextEditingController c, String label) => SizedBox(
        width: 92,
        child: TextField(
          controller: c,
          keyboardType: TextInputType.number,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: label),
        ),
      );

  Widget _optionRow(_OptRow r) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: r.name,
              enabled: r.active,
              decoration: InputDecoration(
                  hintText: 'Nombre', helperText: r.active ? null : 'agotado hoy'),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: RUi.wide(context) ? 120 : 84,
            child: TextField(
              controller: r.price,
              enabled: r.active,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: '+ 0'),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: r.active ? 'Disponible' : 'Agotado',
            child: RSwitch(
                value: r.active,
                onChanged: (v) => setState(() => r.active = v)),
          ),
          IconButton(
              tooltip: 'Quitar opción',
              onPressed: () => setState(() => _rows.remove(r)),
              icon: const Icon(Icons.delete_outline, size: 20)),
        ]),
      );
}
