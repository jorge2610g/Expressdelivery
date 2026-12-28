part of 'express_delivery_v2_page.dart';

/// Portadas de Restaurante y Súper (docs/maquetas/flujo-pasajero, 4.16):
/// buscador, categorías, anuncios, mejores locales, descuentos, cupón, lo más
/// pedido y todos los locales hacia abajo. Los datos llegan de
/// `marketplace_service_cover_v1`; una parte sin datos no se muestra.

/// Fotos de categoría incluidas en la app. La del panel tiene prioridad.
const Set<String> kMarketCategoryPhotos = {
  'pizza',
  'hamburguesas',
  'sushi',
  'pollo',
  'comida-casera',
  'postres',
  'frutas-verduras',
  'lacteos',
  'abarrotes',
  'carnes',
  'panaderia',
  'bebidas',
  'limpieza',
};

String _marketPlain(Object? value) {
  var text = value?.toString().toLowerCase().trim() ?? '';
  const from = 'áéíóúüñ', to = 'aeiouun';
  for (var i = 0; i < from.length; i++) {
    text = text.replaceAll(from[i], to[i]);
  }
  return text;
}

/// ¿El producto es de la categoría? Vale por etiqueta, por sección del menú o
/// por nombre («Pizza familiar» es de «Pizza»).
bool marketProductInCategory(
  Map<String, dynamic> product,
  Map<String, dynamic> category,
) {
  final key = _marketPlain(category['tag_key']);
  final tags = product['tags'] is List
      ? (product['tags'] as List).map(_marketPlain).toList()
      : const <String>[];
  if (key.isNotEmpty && tags.contains(key)) return true;
  final words = _marketPlain(category['name'] ?? key)
      .split(RegExp(r'[^a-z0-9]+'))
      .where((word) => word.length > 2)
      .map((word) => word.replaceFirst(RegExp(r'e?s$'), ''))
      .toList();
  if (words.isEmpty) return false;
  bool has(Object? text) {
    final plain = _marketPlain(text);
    return plain.isNotEmpty && words.every(plain.contains);
  }

  return has(product['section_name']) || has(product['name']) || tags.any(has);
}

int marketDiscount(Map<String, dynamic> product) {
  final price = _dNumber(product['price']);
  final now = _dNumber(product['effective_price']);
  if (price <= 0 || now <= 0 || now >= price) return 0;
  return ((price - now) * 100 / price).round();
}

class _DeliveryCategoryPageV2 extends StatefulWidget {
  final ExpressService service;
  final Map<String, dynamic> category;
  final String? zoneId;
  final ValueChanged<Map<String, dynamic>> onMerchant;
  final ValueChanged<Map<String, dynamic>> onProduct;

  /// Dentro de la barra de servicios: sin barra superior propia.
  final bool embedded;

  /// Va arriba del buscador y se desplaza con la portada.
  final Widget? header;
  final DeliveryAddItem onAdd;

  /// Unidades del producto que ya están en el carrito.
  final int Function(String productId) quantityOf;
  final List<Map<String, dynamic>> coupons;
  final VoidCallback? onCoupons;
  final MarketEntry? entry;

  const _DeliveryCategoryPageV2({
    super.key,
    this.embedded = false,
    this.header,
    this.coupons = const [],
    this.onCoupons,
    this.entry,
    required this.service,
    required this.category,
    required this.zoneId,
    required this.onMerchant,
    required this.onProduct,
    required this.onAdd,
    required this.quantityOf,
  });

  @override
  State<_DeliveryCategoryPageV2> createState() =>
      _DeliveryCategoryPageV2State();
}

class _DeliveryCategoryPageV2State extends State<_DeliveryCategoryPageV2> {
  late Future<Map<String, dynamic>> _future = _load();
  String _sort = 'recommended';
  bool _deals = false;
  bool _plus = false;
  int? _maxEta;
  String? _tag;

  String get _key => widget.category['category_key']?.toString().trim() ?? '';
  bool get _isMarket => _key == 'markets';
  bool get _filtered =>
      _tag != null ||
      _deals ||
      _plus ||
      _maxEta != null ||
      _sort != 'recommended';

  @override
  void initState() {
    super.initState();
    marketOrderCategoryHint = _key;
    _servicesLive = ZoneServicesLive.changes.listen((_) {
      if (mounted) setState(() => _future = _load());
    });
    _applyEntry();
  }

  /// Llegada desde el inicio: filtro puesto, o local o producto encima.
  void _applyEntry() {
    final entry = widget.entry?.claim();
    if (entry == null) return;
    _tag = entry.tag;
    _deals = entry.deals;
    _sort = entry.sort ?? 'recommended';
    final merchant = entry.merchant, product = entry.product;
    if (merchant == null && product == null) return;
    void open(List<Map<String, dynamic>> merchants) {
      if (!mounted) return;
      if (product != null) {
        widget.onProduct(product);
      } else {
        // La fila completa de la portada, si está.
        widget.onMerchant(
          merchants
                  .where((m) => m['id'] == merchant!['id'])
                  .firstOrNull ??
              merchant!,
        );
      }
    }

    unawaited(
      _future.then(
        (data) => open(_dRows(data['merchants'])),
        onError: (Object _) => open(const []),
      ),
    );
  }

  StreamSubscription<String>? _servicesLive;

  @override
  void dispose() {
    unawaited(_servicesLive?.cancel());
    super.dispose();
  }

  Future<Map<String, dynamic>> _load() async {
    try {
      final cover = await widget.service.marketplaceServiceCoverV1(
        categoryKey: _key,
        zoneId: widget.zoneId,
      );
      if (cover['enabled'] == true) return cover;
    } catch (_) {
      // Sin portada propia se muestra la lista de locales, como antes.
    }
    final feed = await widget.service.marketplaceCategoryFeedV2(
      categoryKey: _key,
      zoneId: widget.zoneId,
    );
    return {...feed, 'featured_products': feed['products']};
  }

  void _clear() => setState(() {
    _tag = null;
    _deals = false;
    _plus = false;
    _maxEta = null;
    _sort = 'recommended';
  });

  @override
  Widget build(BuildContext context) =>
      _DTheme(child: Builder(builder: _buildThemed));

  Widget _buildThemed(BuildContext context) => Scaffold(
    backgroundColor: _dSurface(context),
    appBar: widget.embedded
        ? null
        : AppBar(
            title: Text(
              widget.category['name']?.toString() ?? 'Categoría',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const ExpressSkeleton(ExpressSkeletonKind.shops);
        }
        if (snapshot.hasError) {
          return _DeliveryError(
            error: snapshot.error.toString(),
            onRetry: () => setState(() {
              _future = _load();
            }),
          );
        }
        final data = snapshot.data ?? const <String, dynamic>{};
        return ValueListenableBuilder<Map<String, bool>>(
          valueListenable: MarketMerchantLive.notifier,
          builder: (context, live, _) => _cover(context, data, live),
        );
      },
    ),
  );

  Widget _cover(
    BuildContext context,
    Map<String, dynamic> data,
    Map<String, bool> live,
  ) {
    final merchants = _dRows(data['merchants']);
    final products = _dRows(data['featured_products']);
    final categories = _dRows(data['categories']);
    final byId = {for (final m in merchants) m['id']?.toString(): m};
    final discounts = <String, int>{};
    for (final p in products) {
      final id = p['merchant_id']?.toString() ?? '';
      final off = marketDiscount(p);
      if (off > (discounts[id] ?? 0)) discounts[id] = off;
    }
    final category = categories
        .where((c) => c['tag_key']?.toString() == _tag)
        .firstOrNull;

    Widget shop(Map<String, dynamic> m, {double height = 138}) =>
        _CoverMerchantCard(
          merchant: m,
          height: height,
          discount: discounts[m['id']?.toString()] ?? 0,
          onTap: () => widget.onMerchant(m),
        );
    Widget product(
      Map<String, dynamic> p, {
      required double height,
      bool showShop = true,
    }) => _CoverProductCard(
      product: p,
      imageHeight: height,
      showShop: showShop,
      quantity: widget.quantityOf(p['id'].toString()),
      onTap: () => widget.onProduct(p),
      onAdd: () => _add(p, byId[p['merchant_id']?.toString()], live),
    );

    final deals = products.where((p) => marketDiscount(p) > 0).toList()
      ..sort((a, b) => marketDiscount(b).compareTo(marketDiscount(a)));
    final inCategory = category == null
        ? products
        : products.where((p) => marketProductInCategory(p, category)).toList();

    final listed = marketClosedLast(
      _sorted(
        merchants.where((m) {
          final id = m['id']?.toString();
          if (_deals && m['has_deals'] != true) return false;
          if (_plus && m['plus_enabled'] != true) return false;
          if (_maxEta != null && _dNumber(m['eta_max_minutes']) > _maxEta!) {
            return false;
          }
          return category == null ||
              marketFilterMerchantsByTag([m], _tag).isNotEmpty ||
              inCategory.any((p) => p['merchant_id']?.toString() == id);
        }).toList(),
      ),
      live,
    );
    final listedIds = listed.map((m) => m['id']?.toString()).toSet();
    final results = !_filtered
        ? const <Map<String, dynamic>>[]
        : inCategory
              .where(
                (p) =>
                    listedIds.contains(p['merchant_id']?.toString()) &&
                    (!_deals || marketDiscount(p) > 0),
              )
              .take(30)
              .toList();

    return ListView(
      padding: EdgeInsets.only(
        bottom: widget.embedded ? passengerBarInset(context) + 70 : 28,
      ),
      children: [
        if (widget.header != null) widget.header!,
        const SizedBox(height: 12),
        _pad(
          _DeliverySearchBar(
            flat: true,
            hint: marketServiceSearchHint(
              _key,
              _isMarket
                  ? 'Súper'
                  : _key == 'restaurants'
                  ? 'Restaurante'
                  : widget.category['name']?.toString(),
            ),
            merchants: merchants,
            products: products,
            onMerchant: widget.onMerchant,
            onProduct: widget.onProduct,
          ),
        ),
        if (categories.isNotEmpty) ...[
          const SizedBox(height: 16),
          if (_isMarket)
            _pad(_aisles(context, categories, deals.isNotEmpty))
          else
            _strip([
              for (final c in categories) _category(c, aisle: false),
            ], gap: 8),
        ],
        if (!_filtered) ..._sections(data, merchants, products, deals, shop, product),
        if (_filtered) ...[
          _pad(
            _CoverHeading(
              title:
                  category?['name']?.toString() ??
                  (_deals
                      ? 'Con descuento'
                      : _plus
                      ? 'Express Plus'
                      : _maxEta != null
                      ? 'Hasta $_maxEta min'
                      : _sortLabel(_sort)),
              action: 'Quitar filtros',
              onAction: _clear,
            ),
          ),
          if (results.isNotEmpty)
            _strip([
              for (final p in results)
                SizedBox(width: 136, child: product(p, height: 112)),
            ]),
        ],
        _pad(
          _CoverHeading(
            title: _filtered
                ? (_isMarket ? 'Tiendas' : 'Locales')
                : _isMarket
                ? 'Todos los supermercados'
                : _key == 'restaurants'
                ? 'Todos los restaurantes'
                : 'Todos los locales',
            subtitle:
                '${listed.length} ${listed.length == 1 ? 'disponible' : 'disponibles'}',
          ),
        ),
        _strip([
          _CoverChip(
            label: _sort == 'recommended' ? 'Ordenar' : _sortLabel(_sort),
            icon: Icons.swap_vert_rounded,
            selected: _sort != 'recommended',
            onTap: _pickSort,
          ),
          _CoverChip(
            label: 'Descuentos',
            selected: _deals,
            onTap: () => setState(() => _deals = !_deals),
          ),
          // Sin locales con Express Plus no hay nada que filtrar.
          if (_plus || merchants.any((m) => m['plus_enabled'] == true))
            _CoverChip(
              label: 'Express Plus',
              selected: _plus,
              onTap: () => setState(() => _plus = !_plus),
            ),
          _CoverChip(
            label: _maxEta == null ? 'Tiempo' : 'Hasta $_maxEta min',
            icon: Icons.schedule_rounded,
            selected: _maxEta != null,
            onTap: _pickEta,
          ),
        ], gap: 8),
        const SizedBox(height: 14),
        if (listed.isEmpty)
          _pad(
            const _DeliveryEmpty(
              icon: Icons.store_mall_directory_outlined,
              title: 'Sin locales por ahora',
              text: 'Prueba otro filtro o categoría.',
            ),
          )
        else
          for (final m in listed)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              child: shop(m),
            ),
      ],
    );
  }

  List<Widget> _sections(
    Map<String, dynamic> data,
    List<Map<String, dynamic>> merchants,
    List<Map<String, dynamic>> products,
    List<Map<String, dynamic>> deals,
    Widget Function(Map<String, dynamic>, {double height}) shop,
    Widget Function(
      Map<String, dynamic>, {
      required double height,
      bool showShop,
    })
    product,
  ) {
    final banners = _dRows(data['banners']);
    final byId = {for (final m in merchants) m['id']?.toString(): m};
    final best = [...merchants]
      ..sort((a, b) => _dNumber(b['rating']).compareTo(_dNumber(a['rating'])));
    final top = products
        .where((p) => _dNumber(p['sold_recent']) > 0)
        .take(_isMarket ? 6 : 4)
        .toList();
    final week = data['top_period']?.toString() == 'week';
    final fresh = _dRows(data['categories'])
        .where((c) => c['tag_key']?.toString() == 'frutas-verduras')
        .firstOrNull;
    final freshRows = !_isMarket || fresh == null
        ? const <Map<String, dynamic>>[]
        : products.where((p) => marketProductInCategory(p, fresh)).take(12);

    final coupon = widget.coupons.isEmpty
        ? null
        : _CoverCoupon(
            coupon: widget.coupons.first,
            currency:
                merchants.firstOrNull?['currency_code']?.toString() ?? 'CLP',
            market: _isMarket,
            onTap: widget.onCoupons,
          );
    final dealsBlock = deals.isEmpty
        ? const <Widget>[]
        : <Widget>[
            _pad(
              _CoverHeading(
                title: _isMarket ? 'Ofertas de la semana' : 'Descuentos de hoy',
                subtitle: _isMarket
                    ? 'Precios rebajados por tiempo limitado'
                    : 'Platos con precio rebajado',
                action: 'Ver todo',
                onAction: () => setState(() => _deals = true),
              ),
            ),
            _strip([
              for (final p in deals.take(12))
                SizedBox(
                  width: _isMarket ? 136 : 148,
                  child: product(p, height: _isMarket ? 112 : 118),
                ),
            ]),
          ];

    return [
      if (banners.isNotEmpty) ...[
        const SizedBox(height: 18),
        _strip([
          for (final b in banners)
            _CoverAd(
              banner: b,
              width: banners.length == 1
                  ? MediaQuery.sizeOf(context).width - 32
                  : 304,
              onTap: byId[b['merchant_id']?.toString()] == null
                  ? null
                  : () =>
                        widget.onMerchant(byId[b['merchant_id'].toString()]!),
            ),
        ]),
      ],
      if (!_isMarket && merchants.length > 1) ...[
        _pad(
          _CoverHeading(
            title: _key == 'restaurants'
                ? 'Los mejores restaurantes'
                : 'Los mejores locales',
            subtitle: 'Mejor calificados por los clientes',
            action: 'Ver todo',
            onAction: () => setState(() => _sort = 'rating'),
          ),
        ),
        _strip([
          for (final m in best.take(6))
            SizedBox(width: 226, child: shop(m, height: 124)),
        ]),
      ],
      ...dealsBlock,
      if (!_isMarket && coupon != null) _pad(coupon, top: 22),
      if (top.isNotEmpty) ...[
        _pad(
          _CoverHeading(
            title: _isMarket ? 'Los más vendidos' : 'Los más pedidos',
            subtitle: week
                ? 'Lo que más se pidió esta semana'
                : 'Lo que más se pide en tu ciudad',
          ),
        ),
        if (_isMarket)
          _pad(
            _grid([
              for (final p in top) product(p, height: 92, showShop: false),
            ], columns: 3),
          )
        else
          _pad(
            Column(
              children: [
                for (var i = 0; i < top.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: _dBorderColor(context)),
                  _CoverRankRow(
                    position: i + 1,
                    product: top[i],
                    quantity: widget.quantityOf(top[i]['id'].toString()),
                    onTap: () => widget.onProduct(top[i]),
                    onAdd: () => _add(
                      top[i],
                      byId[top[i]['merchant_id']?.toString()],
                      MarketMerchantLive.notifier.value,
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
      if (_isMarket && coupon != null) _pad(coupon, top: 22),
      if (freshRows.isNotEmpty) ...[
        _pad(
          _CoverHeading(
            title: fresh!['name']?.toString() ?? 'Frutas y verduras',
            subtitle: 'Frescas, para hoy',
            action: 'Ver todo',
            onAction: () => setState(() => _tag = 'frutas-verduras'),
          ),
        ),
        _strip([
          for (final p in freshRows)
            SizedBox(width: 136, child: product(p, height: 112)),
        ]),
      ],
      // Secciones propias que se hayan armado en el panel para este servicio.
      for (final section in _dHomeSectionWidgets(
        sections: _dRows(data['sections']),
        merchants: merchants,
        products: products,
        preferenceTags: data['preference_tags'] is List
            ? (data['preference_tags'] as List)
                  .map((e) => e.toString().toLowerCase())
                  .toSet()
            : const <String>{},
        onMerchant: widget.onMerchant,
        onProduct: widget.onProduct,
      ))
        _pad(section),
    ];
  }

  Widget _pad(Widget child, {double top = 0}) =>
      Padding(padding: EdgeInsets.fromLTRB(16, top, 16, 0), child: child);

  Widget _strip(List<Widget> children, {double gap = 12}) =>
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) SizedBox(width: gap),
              children[i],
            ],
          ],
        ),
      );

  Widget _grid(List<Widget> cells, {required int columns}) => Column(
    children: [
      for (var i = 0; i < cells.length; i += columns) ...[
        if (i > 0) const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var c = 0; c < columns; c++) ...[
              if (c > 0) const SizedBox(width: 10),
              Expanded(
                child: i + c < cells.length
                    ? cells[i + c]
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      ],
    ],
  );

  Widget _category(Map<String, dynamic> c, {required bool aisle}) {
    final key = c['tag_key']?.toString() ?? '';
    return _CoverCategory(
      label: c['name']?.toString() ?? 'Categoría',
      tagKey: key,
      imageUrl: c['image_url']?.toString(),
      selected: _tag == key,
      aisle: aisle,
      onTap: () => setState(() => _tag = _tag == key ? null : key),
    );
  }

  Widget _aisles(
    BuildContext context,
    List<Map<String, dynamic>> categories,
    bool hasDeals,
  ) => _grid([
    for (final c in categories) _category(c, aisle: true),
    if (hasDeals)
      _CoverCategory(
        label: 'Ofertas',
        tagKey: '',
        imageUrl: null,
        icon: Icons.percent_rounded,
        selected: _deals,
        aisle: true,
        onTap: () => setState(() {
          _deals = !_deals;
          _tag = null;
        }),
      ),
  ], columns: 4);

  List<Map<String, dynamic>> _sorted(List<Map<String, dynamic>> rows) {
    int by(String field, Map a, Map b) =>
        _dNumber(a[field]).compareTo(_dNumber(b[field]));
    // List.sort no conserva el orden entre iguales: se desempata por posición.
    final order = {for (var i = 0; i < rows.length; i++) rows[i]: i};
    rows.sort((a, b) {
      final result = switch (_sort) {
        'rating' => by('rating', b, a),
        'eta' => by('eta_max_minutes', a, b),
        'delivery_fee' => by('delivery_fee', a, b),
        _ => 0,
      };
      return result != 0 ? result : order[a]!.compareTo(order[b]!);
    });
    return rows;
  }

  /// Botón «+»: agrega sin salir de la portada. Con opciones por elegir se abre
  /// el producto; de un local cerrado no se agrega.
  Future<void> _add(
    Map<String, dynamic> product,
    Map<String, dynamic>? merchant,
    Map<String, bool> live,
  ) async {
    if (merchant != null && marketMerchantClosed(merchant, live)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(kMarketClosedButton)));
      return;
    }
    // Sin el dato (servidor anterior) se abre el producto, que sí lo sabe.
    if (product['has_options'] != false) {
      widget.onProduct(product);
      return;
    }
    await widget.onAdd(
      DeliveryCartItem(
        product: product,
        modifierIds: const [],
        modifiers: const [],
        note: '',
        quantity: 1,
        unitPrice: _dNumber(product['effective_price'] ?? product['price']),
      ),
    );
  }

  static const _sorts = {
    'recommended': 'Recomendados',
    'rating': 'Mejor calificados',
    'eta': 'Más rápido',
    'delivery_fee': 'Menor costo de envío',
  };
  String _sortLabel(String value) => _sorts[value] ?? 'Ordenar';

  Future<T?> _pick<T>(String title, Map<T, String> options, T current) =>
      showModalBottomSheet<T>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (sheetContext) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
              child: Text(
                title,
                style: TextStyle(
                  color: _dText(sheetContext),
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            for (final option in options.entries)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text(option.value),
                trailing: option.key == current
                    ? Icon(Icons.check_rounded, color: _dBrand(sheetContext))
                    : null,
                onTap: () => Navigator.pop(sheetContext, option.key),
              ),
          ],
        ),
      );

  Future<void> _pickSort() async {
    final value = await _pick('Ordenar', _sorts, _sort);
    if (value != null && mounted) setState(() => _sort = value);
  }

  Future<void> _pickEta() async {
    final value = await _pick('Tiempo de entrega', const {
      0: 'Cualquier tiempo',
      20: 'Hasta 20 min',
      30: 'Hasta 30 min',
      45: 'Hasta 45 min',
      60: 'Hasta 60 min',
    }, _maxEta ?? 0);
    if (value != null && mounted) {
      setState(() => _maxEta = value == 0 ? null : value);
    }
  }
}

/// Título de sección, con texto corto debajo y un enlace a la derecha.
class _CoverHeading extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;
  const _CoverHeading({
    required this.title,
    this.subtitle,
    this.action,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 6),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: TextStyle(
                      color: _dText(context),
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: TextStyle(color: _dMutedText(context), fontSize: 12),
                  ),
              ],
            ),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: _dBrand(context),
                minimumSize: const Size(44, 44),
                padding: const EdgeInsets.only(left: 8),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: Text(action!),
            ),
        ],
      ),
    ),
  );
}

/// Foto con esquinas redondas; sin foto, un ícono sobre azul claro.
class _CoverPhoto extends StatelessWidget {
  final String? url;
  final double? width;
  final double height;
  final double radius;
  final IconData icon;
  final String? asset;
  const _CoverPhoto({
    required this.url,
    required this.height,
    required this.radius,
    required this.icon,
    this.width,
    this.asset,
  });

  @override
  Widget build(BuildContext context) {
    final clean = url?.trim() ?? '';
    final empty = Center(
      child: Icon(
        icon,
        color: _dBrand(context),
        size: math.min(height * .42, 40),
      ),
    );
    final fallback = asset == null
        ? empty
        : Image.asset(
            asset!,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (_, __, ___) => empty,
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: width ?? double.infinity,
        height: height,
        color: _dBrandSoft(context),
        child: clean.isEmpty
            ? fallback
            : Image.network(
                clean,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, __, ___) => fallback,
              ),
      ),
    );
  }
}

/// Categoría: redonda en Restaurante, cuadrada (pasillo) en Súper.
class _CoverCategory extends StatelessWidget {
  final String label;
  final String tagKey;
  final String? imageUrl;
  final IconData? icon;
  final bool selected;
  final bool aisle;
  final VoidCallback onTap;
  const _CoverCategory({
    required this.label,
    required this.tagKey,
    required this.imageUrl,
    required this.selected,
    required this.aisle,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final height = aisle ? 58.0 : 60.0;
    final radius = aisle ? 13.0 : 30.0;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        key: ValueKey('market-category-${tagKey.isEmpty ? 'deals' : tagKey}'),
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: SizedBox(
          width: aisle ? null : 72,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: aisle ? double.infinity : null,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius + 4),
                  border: Border.all(
                    color: selected ? _dBrand(context) : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: icon != null
                    ? Container(
                        height: height,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: PassengerPalette.blue,
                          borderRadius: BorderRadius.circular(radius),
                        ),
                        child: Icon(icon, color: Colors.white, size: 28),
                      )
                    : _CoverPhoto(
                        url: imageUrl,
                        width: aisle ? null : height,
                        height: height,
                        radius: radius,
                        icon: aisle
                            ? Icons.local_grocery_store_rounded
                            : Icons.restaurant_rounded,
                        asset: kMarketCategoryPhotos.contains(tagKey)
                            ? 'assets/market/$tagKey.webp'
                            : null,
                      ),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? _dBrand(context) : _dText(context),
                  fontSize: 11.5,
                  height: 1.15,
                  fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Anuncio de un local (o aviso de Express, sin la palabra «Anuncio»).
class _CoverAd extends StatelessWidget {
  final Map<String, dynamic> banner;
  final double width;
  final VoidCallback? onTap;
  const _CoverAd({required this.banner, required this.width, this.onTap});

  @override
  Widget build(BuildContext context) {
    String text(String key) => banner[key]?.toString().trim() ?? '';
    final merchant = text('merchant_name');
    final small = merchant.isNotEmpty ? merchant : text('subtitle');
    final button = text('cta_label').isNotEmpty
        ? text('cta_label')
        : 'Pedir ahora';
    final image = text('image_url');
    return SizedBox(
      width: width,
      child: Material(
        color: PassengerPalette.blueDark,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              if (image.isNotEmpty) ...[
                Positioned.fill(
                  child: Image.network(
                    image,
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Color(0xF00B3E91),
                          Color(0xD10B3E91),
                          Color(0x000B3E91),
                        ],
                        stops: [0, .42, .82],
                      ),
                    ),
                  ),
                ),
              ],
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 148),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 0, 14),
                  child: FractionallySizedBox(
                    widthFactor: .62,
                    alignment: Alignment.centerLeft,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (small.isNotEmpty)
                          Text(
                            small,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        const SizedBox(height: 3),
                        Text(
                          text('title'),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            height: 1.12,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        if (onTap != null) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              button,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: PassengerPalette.blue,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (merchant.isNotEmpty)
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x99111827),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: const Text(
                      'Anuncio',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoverTag extends StatelessWidget {
  final String label;
  final Color background;
  final Color color;
  final IconData? icon;
  const _CoverTag({
    required this.label,
    required this.background,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) Icon(icon, size: 13, color: color),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    ),
  );
}

/// Local: foto grande, etiquetas encima, nombre con estrella y una línea corta.
class _CoverMerchantCard extends StatelessWidget {
  final Map<String, dynamic> merchant;
  final double height;
  final int discount;
  final VoidCallback onTap;
  const _CoverMerchantCard({
    required this.merchant,
    required this.height,
    required this.discount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) =>
      MarketClosedDim(merchant: merchant, child: _card(context));

  Widget _card(BuildContext context) {
    final fee = _dNumber(merchant['delivery_fee']);
    final cover = merchant['cover_image_url']?.toString().trim() ?? '';
    final description = merchant['description']?.toString().trim() ?? '';
    final closed = marketMerchantClosed(
      merchant,
      MarketMerchantLive.notifier.value,
    );
    final line = [
      if (description.isNotEmpty) description,
      '${merchant['eta_min_minutes'] ?? 15}-'
          '${merchant['eta_max_minutes'] ?? 40} min',
      merchant['free_delivery'] == true
          ? 'Envío gratis'
          : fee <= 0
          ? 'Envío según zona'
          : 'Envío ${_dMoney(fee, merchant['currency_code'])}',
    ];
    // Lo útil (tiempo y envío) primero si la descripción es larga.
    if (description.length > 22) line.add(line.removeAt(0));
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                _CoverPhoto(
                  url: cover.isNotEmpty
                      ? cover
                      : merchant['image_url']?.toString(),
                  height: height,
                  radius: 18,
                  icon: Icons.storefront_rounded,
                ),
                if (!closed)
                  Positioned(
                    left: 10,
                    top: 10,
                    child: Row(
                      children: [
                        if (discount > 0 || merchant['has_deals'] == true) ...[
                          _CoverTag(
                            label: discount > 0 ? '−$discount% hoy' : 'Promo',
                            background: PassengerPalette.red,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 5),
                        ],
                        if (merchant['plus_enabled'] == true)
                          const _CoverTag(
                            label: 'Plus',
                            background: Colors.white,
                            color: PassengerPalette.blue,
                            icon: Icons.bolt_rounded,
                          ),
                      ],
                    ),
                  ),
                if (merchant['is_sponsored'] == true)
                  const Positioned(
                    right: 10,
                    bottom: 10,
                    child: _CoverTag(
                      label: 'Anuncio',
                      background: Color(0x99111827),
                      color: Colors.white,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    merchant['name']?.toString() ?? 'Local',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _dText(context),
                      fontSize: 15.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.star_rounded,
                  size: 15,
                  color: PassengerPalette.star,
                ),
                const SizedBox(width: 2),
                Text(
                  _dNumber(merchant['rating'] ?? 5).toStringAsFixed(1),
                  style: TextStyle(
                    color: _dText(context),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              line.join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: _dMutedText(context), fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }
}

/// Precio con el anterior tachado cuando hay descuento.
class _CoverPrice extends StatelessWidget {
  final Map<String, dynamic> product;
  const _CoverPrice({required this.product});

  @override
  Widget build(BuildContext context) {
    final off = marketDiscount(product) > 0;
    final currency = product['currency_code'];
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 5,
      children: [
        Text(
          _dMoney(product['effective_price'] ?? product['price'], currency),
          style: TextStyle(
            color: off ? PassengerPalette.red : _dText(context),
            fontSize: 14,
            fontWeight: FontWeight.w900,
          ),
        ),
        if (off)
          Text(
            _dMoney(product['price'], currency),
            style: TextStyle(
              color: _dMutedText(context),
              fontSize: 11.5,
              decoration: TextDecoration.lineThrough,
            ),
          ),
      ],
    );
  }
}

/// «+» redondo; con unidades en el carrito muestra cuántas en azul.
class _CoverAddButton extends StatelessWidget {
  final String name;
  final int quantity;
  final VoidCallback onAdd;
  const _CoverAddButton({
    required this.name,
    required this.quantity,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: quantity > 0
        ? 'Agregar otro $name. Tienes $quantity'
        : 'Agregar $name',
    excludeSemantics: true,
    child: InkResponse(
      onTap: onAdd,
      radius: 24,
      child: SizedBox.square(
        dimension: 44,
        child: Center(
          child: Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: quantity > 0 ? PassengerPalette.blue : Colors.white,
              shape: BoxShape.circle,
              boxShadow: const [
                BoxShadow(
                  color: Color(0x38111827),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: quantity > 0
                ? Text(
                    quantity > 99 ? '99+' : '$quantity',
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                    ),
                  )
                : const Icon(
                    Icons.add_rounded,
                    size: 20,
                    color: PassengerPalette.blue,
                  ),
          ),
        ),
      ),
    ),
  );
}

class _CoverProductCard extends StatelessWidget {
  final Map<String, dynamic> product;
  final double imageHeight;
  final bool showShop;
  final int quantity;
  final VoidCallback onTap;

  /// Sin «+»: en el inicio se agrega desde la ficha del producto.
  final VoidCallback? onAdd;
  const _CoverProductCard({
    required this.product,
    required this.imageHeight,
    required this.showShop,
    required this.quantity,
    required this.onTap,
    this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final off = marketDiscount(product);
    final name = product['name']?.toString() ?? 'Producto';
    return Stack(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CoverPhoto(
                url: product['image_url']?.toString(),
                height: imageHeight,
                radius: 16,
                icon: product['category_key'] == 'markets'
                    ? Icons.local_grocery_store_rounded
                    : Icons.fastfood_rounded,
              ),
              const SizedBox(height: 7),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _dText(context),
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (showShop)
                Text(
                  product['merchant_name']?.toString() ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: _dMutedText(context), fontSize: 11.5),
                ),
              const SizedBox(height: 2),
              _CoverPrice(product: product),
            ],
          ),
        ),
        if (off > 0)
          Positioned(
            left: 8,
            top: 8,
            child: _CoverTag(
              label: '−$off%',
              background: PassengerPalette.red,
              color: Colors.white,
            ),
          ),
        if (onAdd != null)
          Positioned(
            right: 2,
            top: imageHeight - 42,
            child: _CoverAddButton(
              name: name,
              quantity: quantity,
              onAdd: onAdd!,
            ),
          ),
      ],
    );
  }
}

/// Fila de «Los más pedidos»: puesto, foto, nombre, local, precio y «+».
class _CoverRankRow extends StatelessWidget {
  final int position;
  final Map<String, dynamic> product;
  final int quantity;
  final VoidCallback onTap;
  final VoidCallback onAdd;
  const _CoverRankRow({
    required this.position,
    required this.product,
    required this.quantity,
    required this.onTap,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final name = product['name']?.toString() ?? 'Producto';
    return Row(
      children: [
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 18,
                    child: Text(
                      '$position',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _dBrand(context),
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  _CoverPhoto(
                    url: product['image_url']?.toString(),
                    width: 56,
                    height: 56,
                    radius: 14,
                    icon: Icons.fastfood_rounded,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _dText(context),
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          product['merchant_name']?.toString() ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _dMutedText(context),
                            fontSize: 12,
                          ),
                        ),
                        _CoverPrice(product: product),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        _CoverAddButton(name: name, quantity: quantity, onAdd: onAdd),
      ],
    );
  }
}

/// «Tienes un cupón de…»: abre los cupones de pedidos.
class _CoverCoupon extends StatelessWidget {
  final Map<String, dynamic> coupon;
  final String currency;
  final bool market;
  final VoidCallback? onTap;
  const _CoverCoupon({
    required this.coupon,
    required this.currency,
    required this.market,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final value = _dNumber(coupon['discount_value']);
    final amount = coupon['discount_type']?.toString() == 'percent'
        ? '${value.toStringAsFixed(value % 1 == 0 ? 0 : 1)}%'
        : _dMoney(value, currency);
    final minimum = _dNumber(coupon['min_order']);
    return Material(
      color: _dBrandSoft(context),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('market-cover-coupon'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const CircleAvatar(
                radius: 20,
                backgroundColor: PassengerPalette.blue,
                child: Icon(
                  Icons.local_offer_rounded,
                  size: 21,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tienes un cupón de $amount',
                      style: TextStyle(
                        color: _dText(context),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      minimum > 0
                          ? 'En pedidos desde ${_dMoney(minimum, currency)}'
                          : market
                          ? 'Úsalo en tu compra del súper'
                          : 'Úsalo en tu próximo pedido',
                      style: TextStyle(
                        color: _dMutedText(context),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: _dMutedText(context)),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoverChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;
  const _CoverChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? _dBrand(context) : _dText(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? _dBrandSoft(context) : _dSurface(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? _dBrand(context) : _dBorderColor(context),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 16, color: color),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      color: color,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
