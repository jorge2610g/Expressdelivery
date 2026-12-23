part of 'express_delivery_v2_page.dart';

/// Tienda estilo supermercado para los comercios con `category_key == 'markets'`.
/// Todo lo que muestra lo configura el comercio desde su portal: portada, logo,
/// horario, categorías (con foto), banner de ofertas, ofertas y destacados.
///
/// La pantalla no habla con la red: recibe el detalle del local ya cargado y
/// avisa por callbacks. Las listas son perezosas (builders) y las filas
/// horizontales muestran como mucho [kMarketRowLimit] productos; el resto va en
/// «Ver todo».
class MarketStoreView extends StatefulWidget {
  const MarketStoreView({
    super.key,
    required this.merchant,
    required this.products,
    required this.categories,
    required this.qtyOf,
    required this.cartCount,
    required this.cartTotal,
    required this.onAdd,
    required this.onRemove,
    required this.onOpenProduct,
    required this.onCart,
    this.onBack,
    this.leading,
    this.now,
  });

  final Map<String, dynamic> merchant;
  final List<Map<String, dynamic>> products;
  final List<Map<String, dynamic>> categories;
  final int Function(String productId) qtyOf;
  final int cartCount;
  final double cartTotal;
  final ValueChanged<Map<String, dynamic>> onAdd;
  final ValueChanged<Map<String, dynamic>> onRemove;
  final ValueChanged<Map<String, dynamic>> onOpenProduct;
  final VoidCallback onCart;
  final VoidCallback? onBack;

  /// En lugar de la flecha de volver, en el inicio de la tienda.
  final Widget? leading;

  /// Solo para pruebas: reloj fijo.
  final DateTime? now;

  @override
  State<MarketStoreView> createState() => _MarketStoreViewState();
}

class _MarketStoreViewState extends State<MarketStoreView> {
  static const _offersKey = '__offers__';
  static const _bestKey = '__best__';

  final _search = TextEditingController();
  String _query = '';

  /// null = inicio de la tienda; si no, `_offersKey`, `_bestKey` o id de categoría.
  String? _view;

  late List<Map<String, dynamic>> _offers;
  late List<Map<String, dynamic>> _best;
  late Map<String, List<Map<String, dynamic>>> _byCategory;
  late List<Map<String, dynamic>> _visibleCategories;

  @override
  void initState() {
    super.initState();
    _derive();
  }

  @override
  void didUpdateWidget(covariant MarketStoreView old) {
    super.didUpdateWidget(old);
    if (!identical(old.products, widget.products) ||
        !identical(old.categories, widget.categories)) {
      _derive();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _derive() {
    _offers = marketOffers(widget.products, now: widget.now);
    _best = marketBestSellers(widget.products);
    _byCategory = marketGroupByCategory(widget.products);
    _visibleCategories = marketVisibleCategories(
      widget.categories,
      _byCategory,
    );
  }

  String get _currency => widget.merchant['currency_code']?.toString() ?? 'CLP';

  List<Map<String, dynamic>> _listFor(String key) {
    if (key == _offersKey) return _offers;
    if (key == _bestKey) return _best;
    return _byCategory[key] ?? const [];
  }

  String _titleFor(String key) {
    if (key == _offersKey) return 'Ofertas del día';
    if (key == _bestKey) return 'Los más vendidos';
    for (final c in _visibleCategories) {
      if (c['id']?.toString() == key) return c['name']?.toString() ?? '';
    }
    return '';
  }

  void _goBack() {
    if (_view != null) {
      setState(() => _view = null);
    } else if (widget.onBack != null) {
      widget.onBack!();
    } else {
      Navigator.maybePop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final searching = _query.trim().isNotEmpty;
    return PopScope(
      canPop: _view == null && !searching,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (searching) {
          _search.clear();
          setState(() => _query = '');
        } else {
          setState(() => _view = null);
        }
      },
      child: Scaffold(
        backgroundColor: _dCanvas(context),
        bottomNavigationBar: widget.cartCount == 0
            ? null
            : SafeArea(
                minimum: const EdgeInsets.all(14),
                child: FilledButton.icon(
                  key: const ValueKey('market-cart-bar'),
                  onPressed: widget.onCart,
                  style: FilledButton.styleFrom(
                    backgroundColor: _dBrand(context),
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.shopping_bag_rounded),
                  label: Text(
                    'Ver carrito · ${widget.cartCount} · '
                    '${_dMoney(widget.cartTotal, _currency)}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _topBar(context),
              Expanded(
                child: searching
                    ? _searchBody(context)
                    : (_view == null ? _homeBody(context) : _viewBody(context)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Barra superior: volver, buscador y carrito.
  Widget _topBar(BuildContext context) {
    return Container(
      color: _dSurface(context),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          if (widget.leading != null && _view == null)
            widget.leading!
          else
            _DRoundButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Volver',
              onTap: _goBack,
            ),
          const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: 42,
              child: TextField(
                key: const ValueKey('market-search'),
                controller: _search,
                textInputAction: TextInputAction.search,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Buscar en la tienda',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Borrar búsqueda',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _search.clear();
                            setState(() => _query = '');
                          },
                        ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 0),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          _DRoundButton(
            icon: Icons.shopping_bag_rounded,
            tooltip: 'Carrito',
            badge: widget.cartCount,
            onTap: widget.cartCount > 0 ? widget.onCart : null,
          ),
        ],
      ),
    );
  }

  // ---- Inicio -------------------------------------------------------------

  Widget _homeBody(BuildContext context) {
    final cats = _visibleCategories;
    final sections = <_MarketSection>[
      if (_offers.isNotEmpty)
        _MarketSection(_offersKey, 'Ofertas del día', _offers),
      if (widget.products.isNotEmpty)
        _MarketSection(_bestKey, 'Los más vendidos', _best),
      for (final c in cats)
        _MarketSection(
          c['id'].toString(),
          c['name']?.toString() ?? '',
          _byCategory[c['id'].toString()] ?? const [],
        ),
    ];
    return CustomScrollView(
      key: const ValueKey('market-home'),
      slivers: [
        SliverToBoxAdapter(child: _header(context)),
        SliverToBoxAdapter(child: _infoCard(context)),
        if (cats.isNotEmpty) ...[
          SliverToBoxAdapter(child: _blockTitle(context, 'Categorías')),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            sliver: SliverGrid.builder(
              // Alto = foto cuadrada + nombre de dos líneas (crece con la
              // letra del sistema).
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisExtent:
                    (MediaQuery.sizeOf(context).width - 24 - 18) / 4 +
                    6 +
                    MediaQuery.textScalerOf(context).scale(28),
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
              ),
              itemCount: cats.length,
              itemBuilder: (context, i) => _CategoryTile(
                category: cats[i],
                onTap: () => setState(() => _view = cats[i]['id'].toString()),
              ),
            ),
          ),
        ],
        SliverToBoxAdapter(child: _banner(context)),
        SliverList.builder(
          itemCount: sections.length,
          itemBuilder: (context, i) => _sectionRow(context, sections[i]),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 28)),
      ],
    );
  }

  Widget _header(BuildContext context) {
    final m = widget.merchant;
    final zone = (m['zone_city'] ?? m['zone_name'] ?? '').toString().trim();
    final until = marketOpenUntil(m['business_hours'], now: widget.now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ValueListenableBuilder<Map<String, bool>>(
          valueListenable: MarketMerchantLive.notifier,
          builder: (context, live, _) => marketMerchantClosed(m, live)
              ? const MarketClosedNotice()
              : const SizedBox.shrink(),
        ),
        Stack(
          clipBehavior: Clip.none,
          children: [
            _MerchantCoverHero(
              merchant: m,
              height: 170,
              logoFallback: false,
              icon: Icons.shopping_cart_rounded,
              iconSize: 64,
            ),
            Positioned(
              left: 16,
              bottom: -40,
              child: _MerchantLogoBox(
                url: m['image_url']?.toString(),
                name: m['name']?.toString(),
                size: 80,
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 48, 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                m['name']?.toString() ?? 'Tienda',
                style: TextStyle(
                  color: _dText(context),
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 10,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (zone.isNotEmpty)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 15,
                          color: _dMutedText(context),
                        ),
                        const SizedBox(width: 2),
                        Text(
                          zone,
                          style: TextStyle(
                            color: _dMutedText(context),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ValueListenableBuilder<Map<String, bool>>(
                    valueListenable: MarketMerchantLive.notifier,
                    builder: (context, live, _) {
                      if (marketMerchantClosed(m, live)) {
                        return const _OpenStatusPill(
                          text: 'Cerrado',
                          open: false,
                        );
                      }
                      if (until == null) return const SizedBox.shrink();
                      return _OpenStatusPill(
                        text: 'Abierto hasta $until',
                        open: true,
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _infoCard(BuildContext context) {
    final m = widget.merchant;
    final fee = _dNumber(m['delivery_fee']);
    final min = _dNumber(m['minimum_order']);
    Widget cell(IconData icon, String label, String value) => Expanded(
      child: Column(
        children: [
          Icon(icon, size: 20, color: _dBrand(context)),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: _dText(context),
              fontWeight: FontWeight.w900,
              fontSize: 13.5,
            ),
          ),
          Text(
            label,
            style: TextStyle(color: _dMutedText(context), fontSize: 11.5),
          ),
        ],
      ),
    );
    return Container(
      key: const ValueKey('market-info'),
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: _dSurface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _dBorderColor(context)),
      ),
      child: Row(
        children: [
          cell(
            Icons.schedule_rounded,
            'Tiempo',
            '${m['eta_min_minutes'] ?? 15}-${m['eta_max_minutes'] ?? 40} min',
          ),
          cell(
            Icons.delivery_dining_rounded,
            'Envío',
            fee <= 0 ? 'Gratis' : _dMoney(fee, _currency),
          ),
          cell(
            Icons.shopping_bag_outlined,
            'Compra mínima',
            min <= 0 ? 'Sin mínimo' : _dMoney(min, _currency),
          ),
        ],
      ),
    );
  }

  Widget _blockTitle(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
    child: Text(
      text,
      style: TextStyle(
        color: _dText(context),
        fontSize: 18,
        fontWeight: FontWeight.w900,
      ),
    ),
  );

  Widget _banner(BuildContext context) {
    final m = widget.merchant;
    final title = m['store_banner_title']?.toString().trim() ?? '';
    final subtitle = m['store_banner_subtitle']?.toString().trim() ?? '';
    final image = m['store_banner_image_url']?.toString().trim() ?? '';
    if (m['store_banner_active'] != true || (title.isEmpty && image.isEmpty)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: InkWell(
        key: const ValueKey('market-banner'),
        borderRadius: BorderRadius.circular(18),
        onTap: _offers.isEmpty
            ? null
            : () => setState(() => _view = _offersKey),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Container(
            height: 118,
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [_dBrand(context), PassengerPalette.blue],
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (image.isNotEmpty)
                  Image.network(
                    image,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                if (image.isNotEmpty)
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xB3000000), Color(0x1A000000)],
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title.isNotEmpty)
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      if (subtitle.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionRow(BuildContext context, _MarketSection s) {
    final count = s.products.length < kMarketRowLimit
        ? s.products.length
        : kMarketRowLimit;
    return Column(
      key: ValueKey('market-row-${s.key}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  s.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _dText(context),
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _view = s.key),
                child: const Text('Ver todo'),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 240,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: count,
            itemBuilder: (context, i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: SizedBox(width: 156, child: _card(s.products[i])),
            ),
          ),
        ),
      ],
    );
  }

  Widget _card(Map<String, dynamic> p) {
    final id = p['id'].toString();
    return _MarketProductCard(
      key: ValueKey('market-card-$id'),
      product: p,
      currency: _currency,
      qty: widget.qtyOf(id),
      now: widget.now,
      onTap: () => widget.onOpenProduct(p),
      onAdd: () => widget.onAdd(p),
      onRemove: () => widget.onRemove(p),
    );
  }

  // ---- Vista de categoría / ofertas / más vendidos --------------------------

  Widget _viewBody(BuildContext context) {
    final key = _view!;
    final list = _listFor(key);
    final chips = <(String, String)>[
      if (_offers.isNotEmpty) (_offersKey, 'Ofertas del día'),
      for (final c in _visibleCategories)
        (c['id'].toString(), c['name']?.toString() ?? ''),
    ];
    return CustomScrollView(
      key: ValueKey('market-view-$key'),
      slivers: [
        SliverToBoxAdapter(
          child: SizedBox(
            height: 52,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              itemCount: chips.length,
              separatorBuilder: (_, __) => const SizedBox(width: 7),
              itemBuilder: (context, i) => ChoiceChip(
                label: Text(chips[i].$2),
                selected: chips[i].$1 == key,
                onSelected: (_) => setState(() => _view = chips[i].$1),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: Text(
              '${_titleFor(key)} · ${list.length}',
              style: TextStyle(
                color: _dText(context),
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
        _productGrid(list),
        const SliverToBoxAdapter(child: SizedBox(height: 28)),
      ],
    );
  }

  Widget _searchBody(BuildContext context) {
    final results = marketSearch(widget.products, _query);
    return CustomScrollView(
      key: const ValueKey('market-search-results'),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Text(
              results.isEmpty
                  ? 'Sin resultados para «${_query.trim()}»'
                  : '${results.length} resultado${results.length == 1 ? '' : 's'}',
              style: TextStyle(
                color: _dMutedText(context),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        _productGrid(results),
        const SliverToBoxAdapter(child: SizedBox(height: 28)),
      ],
    );
  }

  Widget _productGrid(List<Map<String, dynamic>> list) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    sliver: SliverGrid.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisExtent: 236,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
      ),
      itemCount: list.length,
      itemBuilder: (context, i) => _card(list[i]),
    ),
  );
}

class _MarketSection {
  const _MarketSection(this.key, this.title, this.products);
  final String key;
  final String title;
  final List<Map<String, dynamic>> products;
}

class _OpenStatusPill extends StatelessWidget {
  const _OpenStatusPill({required this.text, required this.open});
  final String text;
  final bool open;

  @override
  Widget build(BuildContext context) {
    final color = open ? PassengerPalette.green : PassengerPalette.red;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// Categoría de la cuadrícula: foto del comercio o, si no tiene, la inicial.
class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.category, required this.onTap});
  final Map<String, dynamic> category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = category['name']?.toString() ?? '';
    final url = category['image_url']?.toString().trim() ?? '';
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    final fallback = Container(
      color: _dSoftBlue(context),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          color: _dBrand(context),
          fontSize: 24,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: url.isEmpty
                  ? fallback
                  : Image.network(
                      url,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: double.infinity,
                      errorBuilder: (_, __, ___) => fallback,
                    ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            name,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: _dText(context),
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              height: 1.15,
            ),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta de producto: foto, insignia, precio tachado, precio y botón +/−.
class _MarketProductCard extends StatelessWidget {
  const _MarketProductCard({
    super.key,
    required this.product,
    required this.currency,
    required this.qty,
    required this.onTap,
    required this.onAdd,
    required this.onRemove,
    this.now,
  });

  final Map<String, dynamic> product;
  final String currency;
  final int qty;
  final DateTime? now;
  final VoidCallback onTap;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final info = marketPriceInfo(product, now: now);
    final url = product['image_url']?.toString().trim() ?? '';
    final fallback = Container(
      color: _dSoftBlue(context),
      alignment: Alignment.center,
      child: Icon(
        Icons.shopping_basket_rounded,
        color: _dBrand(context),
        size: 34,
      ),
    );
    return Material(
      color: _dSurface(context),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _dBorderColor(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // La foto toma todo el alto libre (casi cuadrada): sin hueco entre
              // el nombre y el precio.
              Expanded(
                child: SizedBox(
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(15),
                        ),
                        child: url.isEmpty
                            ? fallback
                            : Image.network(
                                url,
                                fit: BoxFit.cover,
                                width: double.infinity,
                                height: double.infinity,
                                errorBuilder: (_, __, ___) => fallback,
                              ),
                      ),
                      if (info.label.isNotEmpty)
                        Positioned(
                          left: 8,
                          top: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: PassengerPalette.red,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              info.label,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                child: Text(
                  product['name']?.toString() ?? 'Producto',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _dText(context),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 8, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (info.onOffer)
                            Text(
                              _dMoney(info.regular, currency),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: _dMutedText(context),
                                fontSize: 11.5,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          Text(
                            _dMoney(info.current, currency),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: info.onOffer
                                  ? PassengerPalette.red
                                  : _dText(context),
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _qtyControl(context),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _qtyControl(BuildContext context) {
    final brand = _dBrand(context);
    if (qty <= 0) {
      return Material(
        color: brand,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: const ValueKey('market-add'),
          borderRadius: BorderRadius.circular(12),
          onTap: onAdd,
          child: const SizedBox(
            width: 34,
            height: 34,
            child: Icon(Icons.add_rounded, color: Colors.white, size: 22),
          ),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: _dBrandSoft(context),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            key: const ValueKey('market-remove'),
            borderRadius: BorderRadius.circular(12),
            onTap: onRemove,
            child: SizedBox(
              width: 28,
              height: 34,
              child: Icon(Icons.remove_rounded, color: brand, size: 18),
            ),
          ),
          Text(
            '$qty',
            style: TextStyle(
              color: _dText(context),
              fontWeight: FontWeight.w900,
              fontSize: 13,
            ),
          ),
          InkWell(
            key: const ValueKey('market-add'),
            borderRadius: BorderRadius.circular(12),
            onTap: onAdd,
            child: SizedBox(
              width: 28,
              height: 34,
              child: Icon(Icons.add_rounded, color: brand, size: 18),
            ),
          ),
        ],
      ),
    );
  }
}
