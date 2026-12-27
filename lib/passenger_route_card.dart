part of 'video_style_home.dart';

/// Nombre del servicio para el pasajero: la moto se llama «Mototaxi».
String passengerServiceName(Map<String, dynamic> service) {
  final key = service['service_key']?.toString() ?? '';
  if (key == 'motorcycle') return 'Mototaxi';
  final name = service['name']?.toString().trim() ?? '';
  return name.isEmpty ? key : name;
}

/// Dibujo propio de Express para el servicio, o null si todavía no tiene uno.
String? passengerVehicleArt(Map<String, dynamic> service) {
  final key = service['service_key']?.toString() ?? '';
  final vehicle = service['vehicle_type']?.toString() ?? '';
  if (key == 'carga' || vehicle == 'cargo' || vehicle == 'truck') return null;
  if (key.contains('motocar') || vehicle == 'motocar') return null;
  if (key.startsWith('motorcycle') || vehicle == 'motorcycle') {
    return 'assets/vehiculos/moto.webp';
  }
  if (key == 'xl' || key == 'comfort' || vehicle == 'xl') {
    return 'assets/vehiculos/confort.webp';
  }
  return 'assets/vehiculos/economico.webp';
}

/// Vehículo del servicio: a color si está elegido, en gris si no.
class _VehicleArt extends StatelessWidget {
  final Map<String, dynamic> service;
  final bool active;

  const _VehicleArt({required this.service, required this.active});

  static const ColorFilter _gray = ColorFilter.matrix(<double>[
    .2126, .7152, .0722, 0, 0, //
    .2126, .7152, .0722, 0, 0, //
    .2126, .7152, .0722, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);

  @override
  Widget build(BuildContext context) {
    final art = passengerVehicleArt(service);
    if (art == null) {
      return Icon(
        _rideServiceIcon(service),
        size: 26,
        color: active
            ? PassengerPalette.accent(context)
            : PassengerPalette.muted(context),
      );
    }
    final image = Image.asset(
      art,
      width: 44,
      height: 26.4,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
    );
    if (active) return image;
    return Opacity(
      opacity: .55,
      child: ColorFiltered(colorFilter: _gray, child: image),
    );
  }
}

/// Caja con el origen y el destino, a la derecha de «volver».
class _PassengerRouteBox extends StatelessWidget {
  final String origin;
  final String destination;
  final VoidCallback onTap;

  const _PassengerRouteBox({
    required this.origin,
    required this.destination,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Material(
        key: const ValueKey('passenger-route-box'),
        color: PassengerPalette.surface(context),
        elevation: 5,
        shadowColor: const Color(0x55000000),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 12, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          origin,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: PassengerPalette.muted(context),
                          ),
                        ),
                        Text(
                          destination,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: PassengerPalette.text(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.search_rounded,
                      size: 21, color: PassengerPalette.muted(context)),
                ],
              ),
            ),
          ),
        ),
      );
}

/// Origen de la ruta: círculo blanco con borde azul.
class _RouteOriginDot extends StatelessWidget {
  const _RouteOriginDot();

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: PassengerPalette.blue, width: 4),
          ),
        ),
      );
}

/// Destino de la ruta: cuadrado azul.
class _RouteDestinationSquare extends StatelessWidget {
  const _RouteDestinationSquare();

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: PassengerPalette.blue,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: Colors.white, width: 2),
          ),
        ),
      );
}

BoxDecoration _routeCardDecoration(BuildContext context) => BoxDecoration(
      color: PassengerPalette.surface(context),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x26000000),
          blurRadius: 24,
          offset: Offset(0, -6),
        ),
      ],
    );

ButtonStyle _passengerMainButton() => FilledButton.styleFrom(
      backgroundColor: PassengerPalette.blue,
      foregroundColor: Colors.white,
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
    );

/// «Tu ruta y pedir»: tarjeta que se abre y se cierra, para viajes y envíos.
class _RouteCard extends StatefulWidget {
  final _RideServiceChooserPanel panel;

  /// Solo envíos: abre «Detalles de la solicitud».
  final VoidCallback? onDetails;

  const _RouteCard({required this.panel, this.onDetails});

  @override
  State<_RouteCard> createState() => _RouteCardState();
}

class _RouteCardState extends State<_RouteCard>
    with SingleTickerProviderStateMixin {
  // 0 = cerrada (fila elegida y botón), 1 = abierta.
  late final AnimationController _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    value: 1,
  );
  late final CurvedAnimation _curve =
      CurvedAnimation(parent: _open, curve: Curves.easeOutCubic);
  static const double _dragRange = 160;

  // Saldo de la billetera para este viaje. El servidor decide el monto final;
  // aquí solo se muestra cuánto alcanza a pagar.
  double _walletFree = 0;
  bool _walletKnown = false;
  bool _walletMixed = false;
  int _walletEpoch = 0;

  bool _parcel(_RideServiceChooserPanel p) => p.serviceType == 'delivery';
  bool _mixablePayment(_RideServiceChooserPanel p) =>
      p.payment == 'cash' || p.payment == 'driver_qr';

  @override
  void initState() {
    super.initState();
    unawaited(_loadWallet());
  }

  @override
  void didUpdateWidget(covariant _RouteCard old) {
    super.didUpdateWidget(old);
    final a = old.panel, b = widget.panel;
    if (a.payment != b.payment ||
        a.zoneId != b.zoneId ||
        a.service != b.service ||
        a.serviceType != b.serviceType ||
        (!a.fareReady && b.fareReady) ||
        a.priceChoice?.fixedAmount != b.priceChoice?.fixedAmount) {
      unawaited(_loadWallet());
    } else {
      _dropEmptyWallet();
    }
  }

  Future<void> _loadWallet() async {
    final epoch = ++_walletEpoch;
    final p = widget.panel;
    var free = 0.0;
    var known = false;
    var mixed = false;
    final service = p.service;
    if (service != null && !_parcel(p)) {
      final fare = p.priceChoice?.fixedAmount ?? p.fare;
      try {
        if (p.payment == 'wallet') {
          final status = await service
              .passengerWalletBalance(fare, zoneId: p.zoneId)
              .timeout(const Duration(seconds: 4));
          known = status['enabled'] == true;
          mixed = status['mixed'] == true;
          free = asDouble(status['available']) ?? 0;
        } else if (_mixablePayment(p) && p.onUseWalletMixed != null) {
          final status =
              await service.passengerMixedWalletStatus(fare, zoneId: p.zoneId);
          known = mixed = status['enabled'] == true;
          free = asDouble(status['available']) ?? 0;
        }
      } catch (_) {
        known = false;
      }
    }
    if (!mounted || epoch != _walletEpoch) return;
    setState(() {
      _walletKnown = known;
      _walletMixed = mixed;
      _walletFree = known && free > 0 ? free : 0;
    });
    _dropEmptyWallet();
  }

  /// Precio fijo con el cupón descontado: lo que puede pagar la billetera.
  double _fixedAfterCoupon(_RideServiceChooserPanel p) {
    final base = (p.priceChoice?.fixedAmount ?? p.fare).toDouble();
    final coupon = p.couponsAllowed && p.benefitCouponCode.isNotEmpty
        ? p.benefitCouponDiscount.toDouble()
        : 0.0;
    return (base - coupon).clamp(0, double.infinity).toDouble();
  }

  double _walletPart(_RideServiceChooserPanel p) =>
      _walletFree.clamp(0, _fixedAfterCoupon(p)).toDouble();

  /// Sin saldo, o con el viaje ya en 0 por el cupón, el interruptor se apaga.
  void _dropEmptyWallet() {
    final p = widget.panel;
    if (!p.useWalletMixed || p.quoting || !p.fareReady) return;
    if (_walletKnown && _walletPart(p) > 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.panel.useWalletMixed) {
        widget.panel.onUseWalletMixed?.call(false);
      }
    });
  }

  @override
  void dispose() {
    _curve.dispose();
    _open.dispose();
    super.dispose();
  }

  void _settle({double velocity = 0}) {
    final target = velocity.abs() > 300
        ? (velocity < 0 ? 1.0 : 0.0)
        : (_open.value > .5 ? 1.0 : 0.0);
    _open.animateTo(target, curve: Curves.easeOutCubic);
  }

  void _toggle() =>
      _open.animateTo(_open.value > .5 ? 0 : 1, curve: Curves.easeOutCubic);

  Widget _whenOpen(Widget child) =>
      SizeTransition(sizeFactor: _curve, axisAlignment: -1, child: child);

  String _clock(DateTime value) {
    final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
    final minute = value.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${value.hour < 12 ? 'am' : 'pm'}';
  }

  Map<String, dynamic> _currentParcel(String kind) =>
      expressParcelVehicleCards.firstWhere(
        (card) => card['service_key'] == kind,
        orElse: () => expressParcelVehicleCards.first,
      );

  @override
  Widget build(BuildContext context) {
    final p = widget.panel;
    final parcel = p.serviceType == 'delivery';
    final choice = p.priceChoice;
    final busy = p.quoting || !p.fareReady;
    // La billetera o un viaje programado pueden obligar al precio fijo.
    final forcedFixed = p.fixedPrice && choice?.selected != 'fixed';
    final priced = choice != null && !forcedFixed;
    final couponApplied = !parcel &&
        p.couponsAllowed &&
        !busy &&
        p.benefitCouponDiscount > 0 &&
        p.benefitCouponCode.isNotEmpty;
    // El precio ofertado nunca lleva cupón: con cupón el viaje es de precio fijo.
    final offerOnly = choice == null && !p.fixedPrice && !busy;
    // Sin motivo para precio fijo se ofrece: con el precio propio o, si hay
    // fila del conductor y la tocó, con el que ponga él.
    final open = priced ? choice.selected == 'offer' : offerOnly;
    final modeUnknown = choice == null && !p.fixedPrice && busy;
    final driverAllowed = open && p.onPriceMode != null;
    final driverSelected = driverAllowed && p.driverPrice;
    final offerSelected = open && !driverSelected;
    final fixedBase = p.fare;
    final fixedTotal =
        couponApplied ? fixedBase - p.benefitCouponDiscount : fixedBase;

    // La billetera descuenta igual que un cupón, y solo del precio fijo.
    final walletPart = parcel || busy ? 0.0 : _walletPart(p);
    final mixable = !parcel &&
        !offerOnly &&
        !driverSelected &&
        !busy &&
        _mixablePayment(p) &&
        p.onUseWalletMixed != null &&
        walletPart > 0;
    final fullWallet = !parcel && !busy && p.payment == 'wallet' && _walletKnown;
    final walletShort =
        fullWallet && !_walletMixed && _walletFree < _fixedAfterCoupon(p);
    final walletDiscount = open || walletShort
        ? 0.0
        : (mixable && p.useWalletMixed) || fullWallet
            ? walletPart
            : 0.0;
    final discount =
        (couponApplied ? p.benefitCouponDiscount : 0) + walletDiscount;
    final toPay = (fixedBase - discount).clamp(0, double.infinity);

    final current =
        parcel ? _currentParcel(p.parcelKind ?? 'moto') : p.selectedService;
    final name = passengerServiceName(current);
    final tiles = parcel ? p.parcelCards : _rideTiles(p);
    final arrival = p.routeDurationMinutes == null
        ? null
        : DateTime.now().add(Duration(minutes: p.routeDurationMinutes!));

    final offerRow = _PriceRow(
      key: const ValueKey('route-card-offer'),
      service: current,
      name: name,
      parcel: parcel,
      subtitle: 'Tú eliges tu precio',
      selected: offerSelected,
      onTap: driverSelected && !busy ? () => p.onPriceMode!('offer') : null,
      trailing: offerSelected
          ? _stepper(context, p, busy)
          : _plainPrice(context, choice?.offerAmount ?? p.minimumFare, busy),
    );
    final driverRow = _PriceRow(
      key: const ValueKey('route-card-driver'),
      service: current,
      name: name,
      parcel: parcel,
      subtitle: 'Tarifa propuesta por el conductor',
      selected: driverSelected,
      onTap: driverSelected || busy ? null : () => p.onPriceMode?.call('driver'),
      trailing: const SizedBox.shrink(),
    );
    final fixedRow = _PriceRow(
      key: const ValueKey('route-card-fixed'),
      service: current,
      name: name,
      parcel: parcel,
      subtitle: 'Precio fijo',
      selected: true,
      onTap: null,
      trailing: _fixedPrice(
        context,
        p,
        busy: busy,
        selected: true,
        total: toPay,
        base: fixedBase,
        discount: discount,
        wallet: walletDiscount > 0,
      ),
    );

    // Debajo de lo sugerido se avisa, sin bloquear.
    final lowPrice = p.lowFareAllowed &&
        offerSelected &&
        !busy &&
        !parcel &&
        p.fare.toDouble() < p.minimumFare.toDouble() - .001;

    final rows = <Widget>[
      if (modeUnknown)
        const Padding(
          padding: EdgeInsets.only(bottom: 6),
          child: _RideShimmer(height: 64, radius: 18),
        )
      else if (!open)
        fixedRow
      else ...[
        // Con la tarjeta cerrada solo se ve la fila elegida.
        offerSelected ? offerRow : _whenOpen(offerRow),
        if (lowPrice) _lowPriceNotice(context, p),
        if (driverAllowed) driverSelected ? driverRow : _whenOpen(driverRow),
      ],
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (p.fareReady && !parcel && !driverSelected)
          RainSurchargeNotice(
            latitude: p.pickup?.latitude,
            longitude: p.pickup?.longitude,
            km: p.routeDistanceKm,
            baseFare: offerSelected ? p.fare : fixedTotal,
            format: (v) => _rideMoney(v, p.currencyCode),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: p.routeDistanceKm == null || arrival == null
                      ? null
                      : _RouteStatsPill(
                          text: '${p.routeDurationMinutes} min · '
                              '${p.routeDistanceKm!.toStringAsFixed(1)} km · '
                              'Llegada ${_clock(arrival)}',
                        ),
                ),
              ),
              if (!driverSelected &&
                  p.demandQuote?['dynamic_pricing_enabled'] == true) ...[
                const SizedBox(width: 8),
                _DemandMeter(
                  quote: p.demandQuote!,
                  icon: _rideServiceIcon(current),
                ),
              ],
            ],
          ),
        ),
        Container(
          decoration: _routeCardDecoration(context),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _handle(context),
                  if (tiles.length >= 2)
                    _whenOpen(
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _carousel(context, p, tiles, parcel),
                      ),
                    ),
                  ...rows,
                  if (!p.quoting && !p.fareReady)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: OutlinedButton.icon(
                        onPressed: p.onRetryFare,
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text(
                            'No se pudo calcular la tarifa · Reintentar'),
                      ),
                    ),
                  _whenOpen(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!driverSelected)
                          if (!parcel && p.couponsAllowed)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: _couponBar(
                              context,
                              p,
                              busy: busy,
                              applied: couponApplied,
                              onOffer: offerSelected,
                            ),
                          ),
                        if (offerSelected && !busy)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                            child: Text(
                              '$name · ${p.lowFareAllowed ? 'sugerido' : 'mínimo'} '
                              '${_rideMoney(p.minimumFare, p.currencyCode)}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: PassengerPalette.muted(context),
                              ),
                            ),
                          ),
                        const SizedBox(height: 8),
                        Divider(
                            height: 1, color: PassengerPalette.border(context)),
                        _payAndWhen(
                          context,
                          p,
                          fromWallet: fullWallet ? walletDiscount : 0,
                          rest: toPay,
                        ),
                      ],
                    ),
                  ),
                  if (walletShort)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                      child: Text(
                        'Saldo insuficiente · tienes '
                        '${_rideMoney(_walletFree, p.currencyCode)}',
                        key: const ValueKey('route-card-wallet-short'),
                        style: const TextStyle(
                          color: PassengerPalette.red,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  if (mixable)
                    _walletSwitch(
                      context,
                      p,
                      amount: walletPart,
                      onOffer: offerSelected,
                      onChanged: (value) =>
                          p.onUseWalletMixed!(offerSelected || value),
                    ),
                  const SizedBox(height: 2),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 52),
                    child: FilledButton(
                      key: const ValueKey('route-card-confirm'),
                      onPressed: p.creating || busy || !p.selectedAvailable
                          ? null
                          : (parcel ? widget.onDetails : p.onCreate),
                      style: _passengerMainButton(),
                      child: p.creating
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              _buttonText(p,
                                  parcel: parcel,
                                  driver: driverSelected,
                                  offer: offerSelected || modeUnknown,
                                  coupon: discount > 0,
                                  fixedTotal: toPay),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                    ),
                  ),
                  if (p.service != null)
                    _whenOpen(
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: PassengerAdSlot(
                          service: p.service!,
                          zoneId: p.zoneId,
                          placement: 'ride_chooser',
                          compact: true,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _buttonText(
    _RideServiceChooserPanel p, {
    required bool parcel,
    required bool driver,
    required bool offer,
    required bool coupon,
    required num fixedTotal,
  }) {
    if (!p.selectedAvailable) return 'Servicio no disponible';
    if (parcel) return 'Ingresar detalles';
    if (driver) return 'Pedir viaje';
    if (offer) {
      return 'Confirmar · ofreces ${_rideMoney(p.fare, p.currencyCode)}';
    }
    final amount = _rideMoney(fixedTotal, p.currencyCode);
    return coupon
        ? 'Confirmar · pagas $amount'
        : 'Confirmar · precio fijo $amount';
  }

  List<Map<String, dynamic>> _rideTiles(_RideServiceChooserPanel p) {
    final listed = p.services.where((service) {
      final key = service['service_key']?.toString() ?? '';
      return key.isNotEmpty &&
          key != 'parcel' &&
          key != 'delivery' &&
          service['coming_soon'] != true &&
          (key == p.category || service['passenger_visible'] != false);
    }).toList();
    if (!listed.any((s) => s['service_key']?.toString() == p.category)) {
      listed.insert(0, p.selectedService);
    }
    return listed;
  }

  Widget _handle(BuildContext context) => GestureDetector(
        key: const ValueKey('route-card-handle'),
        behavior: HitTestBehavior.opaque,
        onTap: _toggle,
        onVerticalDragUpdate: (details) {
          _open.value =
              (_open.value - details.delta.dy / _dragRange).clamp(0.0, 1.0);
        },
        onVerticalDragEnd: (details) =>
            _settle(velocity: details.primaryVelocity ?? 0),
        child: Padding(
          padding: const EdgeInsets.only(top: 7, bottom: 8),
          child: Column(
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: PassengerPalette.isDark(context)
                      ? PassengerPalette.border(context)
                      : PassengerPalette.fieldLine,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 5),
              AnimatedBuilder(
                animation: _open,
                builder: (context, _) {
                  final isOpen = _open.value > .5;
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isOpen
                            ? Icons.expand_more_rounded
                            : Icons.expand_less_rounded,
                        size: 15,
                        color: PassengerPalette.muted(context),
                      ),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          isOpen
                              ? 'Desliza hacia abajo para ver menos'
                              : 'Desliza hacia arriba para ver más',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: PassengerPalette.muted(context),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      );

  Widget _carousel(
    BuildContext context,
    _RideServiceChooserPanel p,
    List<Map<String, dynamic>> tiles,
    bool parcel,
  ) =>
      SingleChildScrollView(
        key: const ValueKey('route-card-carousel'),
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < tiles.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              _tile(context, p, tiles[i], parcel),
            ],
          ],
        ),
      );

  Widget _tile(
    BuildContext context,
    _RideServiceChooserPanel p,
    Map<String, dynamic> service,
    bool parcel,
  ) {
    final key = service['service_key']?.toString() ?? '';
    final on = parcel ? key == (p.parcelKind ?? 'moto') : key == p.category;
    return _ServiceTile(
      key: ValueKey('route-card-service-$key'),
      service: service,
      on: on,
      onTap: on || service['enabled'] == false
          ? null
          : () => parcel ? p.onParcelKind(key) : p.onCategory(key),
    );
  }

  Widget _stepper(
    BuildContext context,
    _RideServiceChooserPanel p,
    bool busy,
  ) {
    if (busy) return const _RideShimmer(width: 110, height: 22);
    final step = p.currencyCode.toUpperCase() == 'CLP' ? 100.0 : 0.50;
    final atMinimum = p.fare.toDouble() <= p.fareFloor + .001;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepButton(
          key: const ValueKey('route-card-minus'),
          icon: Icons.remove_rounded,
          label: 'Bajar precio',
          onTap: atMinimum ? null : () => p._changeFare(-step),
        ),
        // Tocar el monto permite escribirlo.
        InkWell(
          key: const ValueKey('route-card-amount'),
          borderRadius: BorderRadius.circular(8),
          onTap: p.onEditFare,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Text(
              _rideMoney(p.fare, p.currencyCode),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: PassengerPalette.accent(context),
              ),
            ),
          ),
        ),
        _StepButton(
          key: const ValueKey('route-card-plus'),
          icon: Icons.add_rounded,
          label: 'Subir precio',
          onTap: () => p._changeFare(step),
        ),
      ],
    );
  }

  /// «Usar …» vuelve a lo sugerido.
  Widget _lowPriceNotice(BuildContext context, _RideServiceChooserPanel p) {
    final ink = PassengerPalette.isDark(context)
        ? const Color(0xFFFCD9A0)
        : const Color(0xFFB54708);
    final line = const Color(0xFFF79009).withValues(alpha: .45);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        key: const ValueKey('route-card-low-price'),
        padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF79009).withValues(alpha: .10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: line),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 6,
          children: [
            Text(
              'Está por debajo de lo sugerido. Súbelo si quieres que más '
              'conductores se animen.',
              style: TextStyle(
                color: ink,
                fontSize: 12,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
            OutlinedButton(
              key: const ValueKey('route-card-use-suggested'),
              onPressed: () => p.onFare(p.minimumFare),
              style: OutlinedButton.styleFrom(
                foregroundColor: ink,
                backgroundColor: PassengerPalette.surface(context),
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                side: BorderSide(color: line),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                'Usar ${_rideMoney(p.minimumFare, p.currencyCode)}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _plainPrice(BuildContext context, num amount, bool busy) => busy
      ? const _RideShimmer(width: 64, height: 18)
      : Text(
          _rideMoney(amount, widget.panel.currencyCode),
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: PassengerPalette.text(context),
          ),
        );

  Widget _fixedPrice(
    BuildContext context,
    _RideServiceChooserPanel p, {
    required bool busy,
    required bool selected,
    required num total,
    required num base,
    required num discount,
    required bool wallet,
  }) {
    if (p.quoting) return const _RideShimmer(width: 64, height: 18);
    if (busy) {
      return Text(
        'Sin tarifa',
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w800,
          color: PassengerPalette.muted(context),
        ),
      );
    }
    final price = Text(
      _rideMoney(total, p.currencyCode),
      style: TextStyle(
        fontSize: selected ? 20 : 15,
        fontWeight: selected ? FontWeight.w900 : FontWeight.w800,
        color: selected
            ? PassengerPalette.accent(context)
            : PassengerPalette.text(context),
      ),
    );
    if (discount <= 0) return price;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (!wallet)
          price
        else
          Row(
            key: const ValueKey('route-card-wallet-price'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                'Pagarás ',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: PassengerPalette.muted(context),
                ),
              ),
              price,
            ],
          ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: _greenSoft(context),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '−${_rideMoney(discount, p.currencyCode)}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: PassengerPalette.green,
                ),
              ),
            ),
            const SizedBox(width: 5),
            Text(
              _rideMoney(base, p.currencyCode),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                decoration: TextDecoration.lineThrough,
                color: PassengerPalette.muted(context),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// «Usar mi billetera»: con la oferta en pantalla, tocarla pasa a precio fijo.
  Widget _walletSwitch(
    BuildContext context,
    _RideServiceChooserPanel p, {
    required double amount,
    required bool onOffer,
    required ValueChanged<bool> onChanged,
  }) =>
      Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 10),
        child: Material(
          color: PassengerPalette.accentSoft(context),
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: SwitchListTile.adaptive(
            key: const ValueKey('mixed-wallet-toggle'),
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            activeTrackColor: PassengerPalette.blue,
            secondary: Icon(Icons.account_balance_wallet_rounded,
                color: PassengerPalette.accent(context)),
            title: Text(
              'Usar mi billetera · ${_rideMoney(amount, p.currencyCode)}',
              style: TextStyle(
                color: PassengerPalette.text(context),
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
            subtitle: onOffer
                ? Text(
                    'El viaje pasa a precio fijo',
                    style: TextStyle(
                        color: PassengerPalette.muted(context), fontSize: 12),
                  )
                : null,
            value: !onOffer && p.useWalletMixed,
            onChanged: onChanged,
          ),
        ),
      );

  Color _greenSoft(BuildContext context) => PassengerPalette.isDark(context)
      ? PassengerPalette.green.withValues(alpha: .18)
      : PassengerPalette.greenLight;

  Widget _couponBar(
    BuildContext context,
    _RideServiceChooserPanel p, {
    required bool busy,
    required bool applied,
    required bool onOffer,
  }) {
    final green = applied && !onOffer;
    final color =
        green ? PassengerPalette.green : PassengerPalette.accent(context);
    final text = !green
        ? 'Disfruta los cupones disponibles'
        : '${p.benefitCouponAuto ? 'Cupón de primer viaje' : 'Cupón ${p.benefitCouponCode}'} · '
            '−${_rideMoney(p.benefitCouponDiscount, p.currencyCode)}';
    return Material(
      color: green ? _greenSoft(context) : PassengerPalette.accentSoft(context),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: const ValueKey('route-card-coupon'),
        borderRadius: BorderRadius.circular(12),
        onTap: busy ? null : p.onCoupon,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 37),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.local_offer_rounded, size: 15, color: color),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (green) ...[
                  const SizedBox(width: 8),
                  Text(
                    'Cambiar',
                    style: TextStyle(
                      color: PassengerPalette.accent(context),
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// [fromWallet] es lo que se descuenta del saldo y [rest] lo que falta pagar.
  Widget _payAndWhen(
    BuildContext context,
    _RideServiceChooserPanel p, {
    required num fromWallet,
    required num rest,
  }) =>
      Row(
        children: [
          Expanded(
            child: InkWell(
              key: const ValueKey('route-card-payment'),
              borderRadius: BorderRadius.circular(12),
              onTap: p.onPayment,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
                child: Row(
                  children: [
                    Icon(
                      _paymentIcon(p.payment),
                      size: 22,
                      color: p.payment == 'cash'
                          ? PassengerPalette.green
                          : PassengerPalette.accent(context),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _paymentLabel(p.payment),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: PassengerPalette.text(context),
                            ),
                          ),
                          if (fromWallet > 0)
                            Text(
                              '−${_rideMoney(fromWallet, p.currencyCode)} de tu saldo'
                              '${rest > 0 ? ' · ${_rideMoney(rest, p.currencyCode)} en efectivo' : ''}',
                              key: const ValueKey('route-card-wallet-used'),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: PassengerPalette.green,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded,
                        color: PassengerPalette.muted(context)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          InkWell(
            key: const ValueKey('route-card-when'),
            borderRadius: BorderRadius.circular(12),
            onTap: p.onSchedule,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.schedule_rounded,
                      size: 19, color: PassengerPalette.muted(context)),
                  const SizedBox(width: 5),
                  Text(
                    p.scheduledFor == null
                        ? 'Ahora'
                        : _formatSchedule(p.scheduledFor!),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: PassengerPalette.text(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
}

IconData _paymentIcon(String value) {
  switch (value) {
    case 'driver_qr':
      return Icons.qr_code_2_rounded;
    case 'wallet':
      return Icons.account_balance_wallet_rounded;
    case 'card':
      return Icons.credit_card_rounded;
    case 'mach':
    case 'tenpo':
      return Icons.phone_android_rounded;
    case 'mercado_pago':
      return Icons.wallet_rounded;
    case 'pagorut':
    case 'santander':
      return Icons.account_balance_rounded;
    default:
      return Icons.payments_rounded;
  }
}

/// Contorno claro (oscuro en modo oscuro) para leer sobre el mapa sin fondo.
List<Shadow> _mapHalo(BuildContext context) {
  final color = PassengerPalette.surface(context);
  return [
    for (final offset in const [
      Offset(-1, -1),
      Offset(1, -1),
      Offset(-1, 1),
      Offset(1, 1),
    ])
      Shadow(color: color, offset: offset, blurRadius: 1),
    Shadow(color: color, blurRadius: 5),
  ];
}

/// Tiempo, distancia y hora de llegada en una sola línea, sin fondo.
class _RouteStatsPill extends StatelessWidget {
  final String text;

  const _RouteStatsPill({required this.text});

  @override
  Widget build(BuildContext context) => SizedBox(
        key: const ValueKey('route-stats-pill'),
        height: 32,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.route_rounded,
              size: 18,
              color: PassengerPalette.accent(context),
              shadows: _mapHalo(context),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  text,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: PassengerPalette.text(context),
                    shadows: _mapHalo(context),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}

class _StepButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _StepButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        enabled: onTap != null,
        child: InkResponse(
          onTap: onTap,
          radius: 22,
          child: SizedBox(
            width: 34,
            height: 44,
            child: Center(
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: onTap == null
                      ? PassengerPalette.soft(context)
                      : PassengerPalette.accentSoft(context),
                ),
                child: Icon(
                  icon,
                  size: 18,
                  color: onTap == null
                      ? PassengerPalette.muted(context).withValues(alpha: .6)
                      : PassengerPalette.accent(context),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Fila de precio: «Tú eliges tu precio» o «Precio fijo».
class _PriceRow extends StatelessWidget {
  final Map<String, dynamic> service;
  final String name;
  final bool parcel;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;
  final Widget trailing;

  const _PriceRow({
    super.key,
    required this.service,
    required this.name,
    required this.parcel,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final muted = PassengerPalette.muted(context);
    // Con letra grande en un teléfono angosto el dibujo cede su lugar al texto.
    final tight = MediaQuery.sizeOf(context).width <
        340 * MediaQuery.textScalerOf(context).scale(1);
    return Padding(
      // El anillo de la fila elegida ocupa 3 px alrededor.
      padding: const EdgeInsets.fromLTRB(3, 3, 3, 7),
      child: Semantics(
        button: onTap != null,
        selected: selected,
        child: Container(
          decoration: BoxDecoration(
            color: PassengerPalette.surface(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              width: 2,
              color: selected
                  ? (PassengerPalette.isDark(context)
                      ? PassengerPalette.accent(context)
                      : PassengerPalette.blueBorder)
                  : Colors.transparent,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: PassengerPalette.accentSoft(context),
                      spreadRadius: 3,
                    ),
                  ]
                : null,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                child: Row(
                  children: [
                    if (!tight) Container(
                      width: 54,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selected
                            ? PassengerPalette.accentSoft(context)
                            : PassengerPalette.soft(context),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: _VehicleArt(service: service, active: true),
                    ),
                    SizedBox(width: tight ? 4 : 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              children: [
                                Text(
                                  name,
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: PassengerPalette.text(context),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  parcel
                                      ? Icons.inventory_2_outlined
                                      : Icons.person_rounded,
                                  size: 13,
                                  color: muted,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  parcel
                                      ? 'Paquete'
                                      : '${_rideServiceSeats(service)}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (tight)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * .42),
                        child: FittedBox(
                            fit: BoxFit.scaleDown, child: trailing),
                      )
                    else
                      trailing,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Contador de demanda sobre la tarjeta: la barra se mueve y cambia de color
/// según la demanda (verde → rojo). Al tocarlo explica por qué.
class _DemandMeter extends StatelessWidget {
  final Map<String, dynamic> quote;
  final IconData icon;

  const _DemandMeter({required this.quote, required this.icon});

  @override
  Widget build(BuildContext context) {
    final info =
        _DemandLevelInfo.of(quote['demand_level']?.toString() ?? 'normal');
    return Semantics(
      button: true,
      label: '${info.title}. '
          '${expressDemandMultiplierBadge(asDouble(quote['demand_multiplier']))}',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const ValueKey('passenger-demand-meter'),
          customBorder: const StadiumBorder(),
          onTap: () => _showDemandExplanation(context, quote),
          child: SizedBox(
            height: 32,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 19,
                    color: PassengerPalette.text(context),
                    shadows: _mapHalo(context),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 50,
                    height: 22,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(end: info.position.clamp(0.0, 1.0)),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, _) => Stack(
                        alignment: Alignment.centerLeft,
                        children: [
                          Container(
                            height: 6,
                            decoration: BoxDecoration(
                              color: PassengerPalette.muted(context),
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                  color: PassengerPalette.surface(context)),
                            ),
                          ),
                          Container(
                            height: 6,
                            width: 28 * value + 11,
                            decoration: BoxDecoration(
                              color: info.color,
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                          Positioned(
                            left: 28 * value,
                            child: _DemandBadge(color: info.color, size: 22),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.emoji_people_rounded,
                    size: 19,
                    color: PassengerPalette.text(context),
                    shadows: _mapHalo(context),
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

/// Insignia redonda «$⚡» del color del nivel de demanda.
class _DemandBadge extends StatelessWidget {
  final Color color;
  final double size;

  const _DemandBadge({required this.color, required this.size});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              r'$',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: Colors.white,
                fontSize: size * .5,
                height: 1,
                fontWeight: FontWeight.w900,
              ),
            ),
            Icon(Icons.bolt_rounded, color: Colors.white, size: size * .42),
          ],
        ),
      );
}

/// Casilla de un servicio: la del carrusel de la tarjeta de ruta y la de
/// «Pedir sin destino».
class _ServiceTile extends StatelessWidget {
  final Map<String, dynamic> service;
  final bool on;
  final VoidCallback? onTap;

  const _ServiceTile({
    super.key,
    required this.service,
    required this.on,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final name = passengerServiceName(service);
    final color = on
        ? PassengerPalette.accent(context)
        : PassengerPalette.muted(context);
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on
            ? PassengerPalette.accentSoft(context)
            : PassengerPalette.soft(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: on ? PassengerPalette.accent(context) : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 64, minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    height: 27,
                    child: Center(
                        child: _VehicleArt(service: service, active: on)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    name,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                      color: color,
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

/// «Pedir sin destino», bajo la dirección del punto de encuentro: los servicios
/// (solo si hay más de uno) y quién pone el destino y el precio.
class _AgreedPickupExtra extends StatefulWidget {
  final List<Map<String, dynamic>> services;
  final String category;
  final ValueChanged<String> onCategory;

  const _AgreedPickupExtra({
    required this.services,
    required this.category,
    required this.onCategory,
  });

  @override
  State<_AgreedPickupExtra> createState() => _AgreedPickupExtraState();
}

class _AgreedPickupExtraState extends State<_AgreedPickupExtra> {
  late String category = widget.category;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.services.length > 1) ...[
            const SizedBox(height: 12),
            SingleChildScrollView(
              key: const ValueKey('agreed-pickup-carousel'),
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < widget.services.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    _ServiceTile(
                      key: ValueKey(
                          'agreed-service-${widget.services[i]['service_key']}'),
                      service: widget.services[i],
                      on: widget.services[i]['service_key'] == category,
                      onTap: () {
                        final key =
                            widget.services[i]['service_key'].toString();
                        setState(() => category = key);
                        widget.onCategory(key);
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Destino y precio: los acuerdas con el conductor. Le pagas directo.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: PassengerPalette.muted(context),
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ],
      );
}
