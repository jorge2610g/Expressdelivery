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
    final both = choice != null && !forcedFixed;
    final couponApplied = !parcel &&
        p.couponsAllowed &&
        !busy &&
        p.benefitCouponDiscount > 0 &&
        p.benefitCouponCode.isNotEmpty;
    // El precio ofertado nunca lleva cupón: solo descuenta en «Precio fijo».
    final offerOnly = choice == null && !p.fixedPrice && !busy;
    final offerSelected = both ? choice.selected == 'offer' : offerOnly;
    final modeUnknown = choice == null && !p.fixedPrice && busy;
    final fixedBase = both ? (choice.fixedAmount ?? p.fare) : p.fare;
    final fixedTotal =
        couponApplied ? fixedBase - p.benefitCouponDiscount : fixedBase;

    // Lo que falta por pagar: el cupón solo baja el precio fijo.
    final toPay = offerSelected ? p.fare : (fixedTotal < 0 ? 0 : fixedTotal);

    final current =
        parcel ? _currentParcel(p.parcelKind ?? 'moto') : p.selectedService;
    final name = passengerServiceName(current);
    final tiles = parcel ? expressParcelVehicleCards : _rideTiles(p);
    final arrival = p.routeDurationMinutes == null
        ? null
        : DateTime.now().add(Duration(minutes: p.routeDurationMinutes!));

    void chooseMode(String mode) {
      choice!.onSelect(mode);
      // La oferta de moto es una sola: Moto Plus solo existe a precio fijo.
      if (mode == 'offer' && p.category == 'motorcycle_comfort') {
        p.onCategory('motorcycle');
      }
    }

    final offerRow = _PriceRow(
      key: const ValueKey('route-card-offer'),
      service: current,
      name: name,
      parcel: parcel,
      subtitle: 'Tú eliges tu precio',
      selected: offerSelected,
      onTap: offerSelected || busy || !both ? null : () => chooseMode('offer'),
      trailing: offerSelected
          ? _stepper(context, p, busy)
          : _plainPrice(context, choice?.offerAmount ?? p.fare, busy),
    );
    final fixedRow = _PriceRow(
      key: const ValueKey('route-card-fixed'),
      service: current,
      name: name,
      parcel: parcel,
      subtitle: 'Precio fijo',
      selected: !offerSelected,
      onTap: !offerSelected || busy || !both ? null : () => chooseMode('fixed'),
      trailing: _fixedPrice(
        context,
        p,
        busy: busy,
        selected: !offerSelected,
        total: fixedTotal,
        base: fixedBase,
        coupon: couponApplied,
      ),
    );

    final rows = <Widget>[
      if (modeUnknown)
        const Padding(
          padding: EdgeInsets.only(bottom: 6),
          child: _RideShimmer(height: 64, radius: 18),
        )
      else ...[
        if (both || offerOnly)
          offerSelected ? offerRow : _whenOpen(offerRow),
        if (both || !offerOnly)
          offerSelected ? _whenOpen(fixedRow) : fixedRow,
      ],
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (p.fareReady && !parcel)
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
                          title: '${p.routeDurationMinutes} min · '
                              '${p.routeDistanceKm!.toStringAsFixed(1)} km',
                          detail: 'Llegada ${_clock(arrival)}',
                        ),
                ),
              ),
              if (p.demandQuote?['dynamic_pricing_enabled'] == true) ...[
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
                              '$name · mínimo '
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
                        _payAndWhen(context, p),
                      ],
                    ),
                  ),
                  if (p.service != null && p.payment == 'wallet' && !parcel)
                    _WalletPaymentSummary(
                      key: const ValueKey('wallet-payment-summary-v2'),
                      service: p.service!,
                      zoneId: p.zoneId,
                      fare: toPay,
                      currency: p.currencyCode,
                    ),
                  if (p.service != null &&
                      p.onUseWalletMixed != null &&
                      !parcel &&
                      (p.payment == 'cash' || p.payment == 'driver_qr'))
                    _MixedWalletToggle(
                      key: const ValueKey('mixed-wallet-toggle'),
                      service: p.service!,
                      zoneId: p.zoneId,
                      fare: toPay,
                      currency: p.currencyCode,
                      value: p.useWalletMixed,
                      onChanged: p.onUseWalletMixed!,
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
                                  offer: offerSelected || modeUnknown,
                                  coupon: couponApplied,
                                  fixedTotal: fixedTotal),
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
    required bool offer,
    required bool coupon,
    required num fixedTotal,
  }) {
    if (!p.selectedAvailable) return 'Servicio no disponible';
    if (parcel) return 'Ingresar detalles';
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
          (key == p.category || service['passenger_visible'] != false);
    }).toList();
    if (!listed.any((s) => s['service_key']?.toString() == p.category)) {
      listed.insert(0, p.selectedService);
    }
    // Los «Muy pronto» van al final.
    return [
      ...listed.where((s) => s['coming_soon'] != true),
      ...listed.where((s) => s['coming_soon'] == true),
    ];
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
    final soon = service['coming_soon'] == true;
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
          key: ValueKey('route-card-service-$key'),
          borderRadius: BorderRadius.circular(14),
          onTap: on || service['enabled'] == false
              ? null
              : soon
                  ? () => ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(
                      content: Text('$name llega muy pronto.'),
                      duration: const Duration(seconds: 2),
                    ))
                  : parcel
                      ? () => p.onParcelKind(key)
                      : () {
                          final choice = p.priceChoice;
                          if (key == 'motorcycle_comfort' &&
                              choice != null &&
                              choice.selected == 'offer' &&
                              !p.quoting) {
                            choice.onSelect('fixed');
                          }
                          p.onCategory(key);
                        },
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
                  if (soon)
                    Text(
                      'Muy pronto',
                      style: TextStyle(
                        fontSize: 9.5,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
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

  Widget _stepper(
    BuildContext context,
    _RideServiceChooserPanel p,
    bool busy,
  ) {
    if (busy) return const _RideShimmer(width: 110, height: 22);
    final step = p.currencyCode.toUpperCase() == 'CLP' ? 100.0 : 0.50;
    final atMinimum = p.fare.toDouble() <= p.minimumFare.toDouble() + .001;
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
    required bool coupon,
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
    if (!coupon) return price;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        price,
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
                '−${_rideMoney(p.benefitCouponDiscount, p.currencyCode)}',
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
    final text = !applied
        ? (onOffer
            ? 'Cupones solo con precio fijo'
            : 'Disfruta los cupones disponibles')
        : onOffer
            ? 'Tu cupón se aplica al precio fijo'
            : 'Cupón aplicado · '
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

  Widget _payAndWhen(BuildContext context, _RideServiceChooserPanel p) => Row(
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
                      child: Text(
                        _paymentLabel(p.payment),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: PassengerPalette.text(context),
                        ),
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

/// Botón flotante de la ruta: tiempo, distancia y hora de llegada.
class _RouteStatsPill extends StatelessWidget {
  final String title;
  final String detail;

  const _RouteStatsPill({required this.title, required this.detail});

  @override
  Widget build(BuildContext context) => Material(
        key: const ValueKey('route-stats-pill'),
        color: PassengerPalette.surface(context),
        elevation: 4,
        shadowColor: const Color(0x55000000),
        borderRadius: BorderRadius.circular(26),
        child: SizedBox(
          height: 52,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 18, 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.route_rounded,
                    size: 24, color: PassengerPalette.accent(context)),
                const SizedBox(width: 10),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.2,
                            fontWeight: FontWeight.w900,
                            color: PassengerPalette.text(context),
                          ),
                        ),
                        Text(
                          detail,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                            color: PassengerPalette.muted(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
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
        color: PassengerPalette.surface(context),
        elevation: 4,
        shadowColor: const Color(0x55000000),
        shape: const StadiumBorder(),
        child: InkWell(
          key: const ValueKey('passenger-demand-meter'),
          customBorder: const StadiumBorder(),
          onTap: () => _showDemandExplanation(context, quote),
          child: SizedBox(
            height: 52,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 26, color: PassengerPalette.text(context)),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 66,
                    height: 30,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(end: info.position.clamp(0.0, 1.0)),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, _) => Stack(
                        alignment: Alignment.centerLeft,
                        children: [
                          Container(
                            height: 8,
                            decoration: BoxDecoration(
                              color: PassengerPalette.border(context),
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                          Container(
                            height: 8,
                            width: 36 * value + 15,
                            decoration: BoxDecoration(
                              color: info.color,
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                          Positioned(
                            left: 36 * value,
                            child: _DemandBadge(color: info.color, size: 30),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.emoji_people_rounded,
                      size: 26, color: PassengerPalette.text(context)),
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
