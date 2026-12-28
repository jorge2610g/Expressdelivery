part of 'express_delivery_v2_page.dart';

/// Inicio con Restaurante o Súper activo (docs/maquetas/flujo-pasajero, 4.1.0a): debajo
/// del mapa siguen las secciones de `passenger_home_feed_v1`, con las tarjetas
/// de las portadas. Si no llega o viene apagado, no se muestra nada.

/// Con qué se abre la portada de un servicio desde el inicio. Se usa una sola
/// vez: recargar o cambiar de servicio no lo repite.
class MarketEntry {
  /// Categoría elegida.
  final String? tag;

  /// Con el filtro «Descuentos».
  final bool deals;

  /// Orden de los locales (`rating`).
  final String? sort;

  /// Local o producto que se abre encima de la portada.
  final Map<String, dynamic>? merchant;
  final Map<String, dynamic>? product;

  MarketEntry({
    this.tag,
    this.deals = false,
    this.sort,
    this.merchant,
    this.product,
  });

  bool _claimed = false;

  /// La primera vez devuelve la intención; después, null.
  MarketEntry? claim() {
    if (_claimed) return null;
    _claimed = true;
    return this;
  }
}

/// Lo último que llegó, para no parpadear al volver al inicio. Su valor dice si
/// hay secciones a la vista (el buscador queda fijo arriba).
class PassengerHomeFeedStore extends ValueNotifier<bool> {
  PassengerHomeFeedStore() : super(false);

  List<Map<String, dynamic>> _sections = const [];
  String? _zoneId;
}

class PassengerHomeFeed extends StatefulWidget {
  final ExpressService service;
  final PassengerHomeFeedStore store;
  final String? zoneId;
  final double? latitude;
  final double? longitude;

  /// Abre la portada de `restaurants` o `markets`.
  final void Function(String serviceKey, [MarketEntry? entry]) onOpen;

  const PassengerHomeFeed({
    super.key,
    required this.service,
    required this.store,
    required this.onOpen,
    this.zoneId,
    this.latitude,
    this.longitude,
  });

  @override
  State<PassengerHomeFeed> createState() => _PassengerHomeFeedState();
}

class _PassengerHomeFeedState extends State<PassengerHomeFeed> {
  StreamSubscription<String>? _servicesLive;
  bool? _visible;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    MarketMerchantLive.start(supabase);
    _servicesLive = ZoneServicesLive.changes.listen((_) => unawaited(_load()));
  }

  /// Se pide al aparecer y cada vez que el inicio vuelve a verse.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible =
        (ModalRoute.isCurrentOf(context) ?? true) && Visibility.of(context);
    if (visible && _visible != true) unawaited(_load());
    _visible = visible;
  }

  @override
  void didUpdateWidget(covariant PassengerHomeFeed old) {
    super.didUpdateWidget(old);
    if (old.zoneId != widget.zoneId ||
        (old.latitude == null && widget.latitude != null)) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    unawaited(_servicesLive?.cancel());
    MarketMerchantLive.stop();
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    final zoneId = widget.zoneId;
    List<Map<String, dynamic>>? sections;
    try {
      final feed = await widget.service.passengerHomeFeedV1(
        zoneId: zoneId,
        lat: widget.latitude,
        lng: widget.longitude,
      );
      sections = feed['enabled'] == true ? _dRows(feed['sections']) : const [];
    } catch (_) {
      // El inicio nunca se rompe por esto.
    }
    if (!mounted || request != _request) return;
    final store = widget.store;
    // Sin señal queda lo último de la misma ciudad.
    if (sections == null && store._zoneId == zoneId) return;
    setState(() {
      store._sections = sections ?? const [];
      store._zoneId = zoneId;
    });
    store.value = store._sections.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) => _DTheme(
    child: ValueListenableBuilder<Map<String, bool>>(
      valueListenable: MarketMerchantLive.notifier,
      builder: (context, live, _) => LayoutBuilder(
        builder: (context, constraints) => Column(
          key: const ValueKey('passenger-home-feed'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final section in widget.store._sections)
              ..._section(context, section, live, constraints.maxWidth),
          ],
        ),
      ),
    ),
  );

  List<Widget> _section(
    BuildContext context,
    Map<String, dynamic> section,
    Map<String, bool> live,
    double width,
  ) {
    final kind = section['kind']?.toString();
    final service = section['service_key']?.toString() ?? '';
    final rule = section['rule']?.toString();
    final items = _dRows(section['items']);
    if (items.isEmpty) return const [];

    final List<Widget> cards;
    var gap = 12.0;
    switch (kind) {
      case 'banners':
        cards = [
          for (final b in items)
            _CoverAd(
              banner: b,
              width: items.length == 1 ? width - 36 : 304,
              onTap: _bannerTap(b),
            ),
        ];
      case 'categories':
        gap = 8;
        cards = [
          for (final c in items)
            _CoverCategory(
              label: c['name']?.toString() ?? 'Categoría',
              tagKey: c['tag_key']?.toString() ?? '',
              imageUrl: c['image_url']?.toString(),
              selected: false,
              aisle: false,
              onTap: () => widget.onOpen(
                service,
                MarketEntry(tag: c['tag_key']?.toString()),
              ),
            ),
        ];
      case 'merchants':
        cards = [
          for (final m in marketClosedLast(items, live))
            SizedBox(
              width: 226,
              child: _CoverMerchantCard(
                merchant: m,
                height: 124,
                discount: _dNumber(m['top_discount']).round(),
                onTap: () => widget.onOpen(service, MarketEntry(merchant: m)),
              ),
            ),
        ];
      case 'products':
        final market = service == 'markets';
        cards = [
          for (final p in items)
            SizedBox(
              width: market ? 136 : 148,
              child: _CoverProductCard(
                product: p,
                imageHeight: market ? 112 : 118,
                showShop: true,
                quantity: 0,
                onTap: () => widget.onOpen(service, MarketEntry(product: p)),
              ),
            ),
        ];
      default:
        return const [];
    }

    final subtitle = section['subtitle']?.toString().trim() ?? '';
    return [
      if (kind == 'banners')
        const SizedBox(height: 24)
      else
        Padding(
          // El título ya trae 16 px arriba: 24 en total.
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
          child: _CoverHeading(
            title: section['title']?.toString() ?? '',
            subtitle: subtitle.isEmpty ? null : subtitle,
            action: 'Ver todo',
            onAction: () => widget.onOpen(
              service,
              rule == 'deals'
                  ? MarketEntry(deals: true)
                  : rule == 'rating'
                  ? MarketEntry(sort: 'rating')
                  : null,
            ),
          ),
        ),
      SingleChildScrollView(
        key: ValueKey('passenger-home-section-${section['id']}'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              if (i > 0) SizedBox(width: gap),
              cards[i],
            ],
          ],
        ),
      ),
    ];
  }

  VoidCallback? _bannerTap(Map<String, dynamic> banner) {
    final id = banner['merchant_id']?.toString() ?? '';
    final service = banner['category_key']?.toString() ?? '';
    if (id.isEmpty || service.isEmpty) return null;
    return () => widget.onOpen(
      service,
      MarketEntry(
        merchant: {
          'id': id,
          'name': banner['merchant_name'],
          'category_key': service,
        },
      ),
    );
  }
}
