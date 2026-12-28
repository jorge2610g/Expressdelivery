import 'driver_floating_offer_policy.dart';
import 'driver_floating_offers.dart';
import 'driver_merchant_logo.dart';
import 'driver_request_passenger.dart';
import 'map_provider.dart';
import 'ride_price_mode.dart';

double? _floatingNumber(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString().trim().replaceAll(',', '.'));
}

/// Reglas de contraoferta de una solicitud, compartidas por la ventana de la
/// app y la tarjeta nativa. Función pura: sin contexto ni red.
class DriverCounterOfferRules {
  const DriverCounterOfferRules({
    required this.fare,
    required this.steps,
    required this.sequentialFixed,
    required this.fixedCoupon,
    required this.couponFree,
    required this.marketplaceDelivery,
  });

  final double fare;

  /// Tres incrementos (los de `quick_offer_steps` o los de respaldo).
  final List<double> steps;
  final bool sequentialFixed;
  final bool fixedCoupon;
  final bool couponFree;
  final bool marketplaceDelivery;

  /// Precio fijo (uno a uno, cupón fijo o cupón gratis): solo se acepta.
  bool get fixedMode => sequentialFixed || fixedCoupon || couponFree;

  /// La ventana muestra «Pedir más por este viaje». Un pedido de restaurante
  /// es siempre precio fijo: nunca la muestra.
  bool get showCounter => !fixedMode && !marketplaceDelivery;

  /// El conductor puede contraofertar de verdad (no un pedido de restaurante).
  bool get allowed => showCounter && !marketplaceDelivery;
}

DriverCounterOfferRules driverCounterOfferRules(Map<String, dynamic> ride) {
  final fare = _floatingNumber(ride['proposed_fare']) ?? 0;
  final discount = _floatingNumber(ride['benefit_discount_amount']) ?? 0;
  final fixedCoupon = ride['pricing_mode'] == 'fixed' && discount > 0;
  // Cupón del 100 %: el servidor deja el descuento en 0 y la tarifa completa.
  final couponFree = ride['pricing_mode'] == 'fixed' &&
      discount <= 0 &&
      fare > 0 &&
      (ride['benefit_user_coupon_id'] != null ||
          ride['benefit_coupon_program_id'] != null);
  final backend = ride['quick_offer_steps'];
  final fallback = ride['currency']?.toString().toUpperCase() == 'CLP'
      ? const <double>[250, 500, 750]
      : const <double>[1, 2, 3];
  final steps = backend is List && backend.length == 3
      ? backend.map((v) => _floatingNumber(v) ?? 0).toList()
      : fallback;
  return DriverCounterOfferRules(
    fare: fare,
    steps: steps,
    sequentialFixed: ride['dispatch_style'] == 'sequential',
    fixedCoupon: fixedCoupon,
    couponFree: couponFree,
    marketplaceDelivery: ride['_express_delivery'] == true &&
        ride['marketplace_order_id'] != null,
  );
}

/// «6,8 km» (una decimal, coma decimal).
String driverFloatingKmLabel(double km) =>
    '${km.toStringAsFixed(1).replaceAll('.', ',')} km';

/// «900 m» bajo 1 km; «1,2 km» desde 1 km.
String driverFloatingPickupLabel(double km) => km < 1
    ? '${(km * 1000).round()} m'
    : driverFloatingKmLabel(km);

String _floatingCategory(Map<String, dynamic> row, FloatingOfferService service) {
  if (service == FloatingOfferService.delivery ||
      row['service_mode'] == 'parcel') {
    return 'ENVÍOS';
  }
  final category = row['category']?.toString().trim();
  if (category == null || category.isEmpty) return 'TAXI';
  if (category == 'motorcycle_comfort') return 'MOTO PLUS';
  if (category == 'motorcycle') return 'MOTO EXPRESS';
  return category.toUpperCase();
}

/// Converts only currently authorized and unexpired driver-list rows.
/// Missing expiry or ID fails closed; do not fabricate a deadline.
FloatingOfferCard? driverFloatingCardFromRow(
  Map<String, dynamic> row,
  FloatingOfferService service,
  DateTime now, {
  required String Function(Object amount, String currency) formatPrice,
  double? pickupDistanceKm,
  String Function(String)? paymentLabel,
  String Function(String)? categoryLabel,
  String? Function(Map<String, dynamic> row)? noteOf,
  bool? rideTable,
}) {
  // Pedido de restaurante o supermercado: precio fijo, se acepta o se rechaza.
  final market = service != FloatingOfferService.taxi &&
      row['marketplace_order_id'] != null;
  final id = row['id']?.toString().trim() ?? '';
  var expiry = DateTime.tryParse(row['expires_at']?.toString() ?? '')?.toUtc();
  if (service != FloatingOfferService.taxi && expiry == null) {
    // Verified DB contract (2026-10-15): delivery_requests has created_at but
    // NO expires_at. Cap only the floating card to 3 minutes; this does NOT
    // expire the backend request or assume that the delivery was cancelled.
    final created =
        DateTime.tryParse(row['created_at']?.toString() ?? '')?.toUtc();
    if (created != null) {
      expiry = created.add(const Duration(minutes: 3));
    }
  }
  // Precio fijo uno a uno: el plazo real es el turno de ESTE conductor, el mismo
  // que usa la ventana de la oferta dentro de la app. Sin turno, la app no la
  // muestra, así que la barra tampoco.
  if (row['dispatch_style'] == 'sequential') {
    final turn = DateTime.tryParse(
        row['fixed_attempt_expires_at']?.toString() ?? '')?.toUtc();
    if (turn == null) return null;
    if (expiry == null || turn.isBefore(expiry)) expiry = turn;
  }
  if (id.isEmpty || expiry == null || !expiry.isAfter(now.toUtc())) return null;
  const terminal = <String>{
    'cancelled', 'canceled', 'completed', 'delivered', 'expired',
    'assigned', 'rejected', 'accepted',
  };
  if (terminal.contains(row['status']?.toString().toLowerCase())) return null;

  String? label(Object? raw) {
    final result = raw?.toString().trim();
    return isExpressPlaceholderAddress(result) ? null : result;
  }

  final pickup = label(row['pickup_address']) ?? 'Ubicación de recogida';
  final agreed = rideIsAgreed(row);
  final destination = agreed
      ? agreedDestinationLabel
      : label(service != FloatingOfferService.taxi
              ? (row['dropoff_address'] ?? row['destination_address'])
              : row['destination_address']) ??
          'Ubicación de destino';
  final currency = label(row['currency']);
  final amount = row['proposed_fare'];
  // La moneda ISO-4217 de la solicitud manda, no la ubicación del teléfono.
  // El texto es el mismo formateador de la oferta dentro de la app (Bs 15,
  // $ 2.570), para que la barra y la app digan lo mismo.
  final ownPrice = rideAwaitsDriverPrice(row);
  String priceLabel = agreed
      ? agreedPriceLabel
      : ownPrice
          ? driverOwnPriceLabel
          : 'Precio no disponible';
  final isoCurrency = currency?.toUpperCase();
  if (isoCurrency != null &&
      isoCurrency.length == 3 &&
      isoCurrency.codeUnits.every((unit) => unit >= 65 && unit <= 90) &&
      amount != null &&
      double.tryParse(amount.toString()) != null) {
    priceLabel = formatPrice(amount, isoCurrency);
  }

  // Pasajero solo en viajes y envíos propios; restaurante/marketplace no lo muestra.
  // La ventana nativa solo pinta texto de ruta: el resumen va delante de ella.
  final passenger = row['marketplace_order_id'] == null &&
          row['_express_delivery'] != true
      ? DriverRequestPassenger.fromRide(row)
      : null;
  final passengerPrefix =
      passenger == null || passenger.firstName == null
          ? ''
          : '${passenger.floatingSummary} · ';

  // Datos de la tarjeta inferior. Solo los viajes de ride_requests con precio
  // válido actúan desde la tarjeta; envíos de delivery_requests solo abren.
  final fixedPrice = row['dispatch_style'] == 'sequential';
  final rules = driverCounterOfferRules(row);
  final priceValid =
      !ownPrice && !agreed && priceLabel != 'Precio no disponible';
  // rideTable: la fila viene de ride_requests (taxi o envío tipo parcel).
  // Un pedido (market) también: se toma con el mismo botón de la app.
  final fromRides = (rideTable ?? service == FloatingOfferService.taxi) &&
      row['_express_delivery'] != true &&
      row['marketplace_order_id'] == null;
  final full = (fromRides || market) &&
      priceValid &&
      (_floatingNumber(amount) ?? 0) > 0;
  final parcel = !market &&
      (service == FloatingOfferService.delivery ||
          row['service_mode'] == 'parcel');
  final merchant = row['merchant_name']?.toString().trim() ?? '';
  final category = row['category']?.toString().trim() ?? '';
  final tripKm = _floatingNumber(row['route_distance_km']);
  final payment = row['payment_method']?.toString().trim();
  final chipParts = <String>[
    fixedPrice ? 'PRECIO FIJO' : _floatingCategory(row, service),
    if (passenger != null && passenger.hasRating)
      '★ ${passenger.rating!.toStringAsFixed(1).replaceAll('.', ',')}',
    if (passenger?.firstName != null) passenger!.firstName!.toUpperCase(),
  ];
  final canCounter = full && fromRides && rules.allowed;
  final counterLabels = canCounter
      ? <String>[
          for (final step in rules.steps)
            '+ ${formatPrice(step, isoCurrency ?? 'BOB')}',
        ]
      : const <String>[];

  final note = noteOf?.call(row)?.trim();
  final shop = driverOfferMerchant(row);
  return FloatingOfferCard(
    offerId: id,
    service: market ? FloatingOfferService.market : service,
    priceLabel: priceLabel,
    routeLabel: '$passengerPrefix$pickup → $destination',
    expiresAt: expiry,
    passengerPhotoUrl: shop == null ? passengerPhotoFor(passenger) : null,
    merchantLogoUrl: shop == null ? null : shop.logoUrl ?? '',
    pickupLabel: pickup,
    destinationLabel: destination,
    passengerChip: chipParts.join(' · '),
    dispatchStyle: fixedPrice ? 'sequential' : 'bidding',
    tripLabel: tripKm == null ? null : driverFloatingKmLabel(tripKm),
    pickupDistanceLabel: pickupDistanceKm == null
        ? null
        : driverFloatingPickupLabel(pickupDistanceKm),
    paymentLabel: agreed || payment == null || payment.isEmpty
        ? null
        : (paymentLabel ?? (value) => value)(payment),
    fareAmount: amount?.toString(),
    counterLabels: counterLabels,
    counterTotals: canCounter
        ? <String>[
            for (final step in rules.steps)
              formatPrice(rules.fare + step, isoCurrency ?? 'BOB'),
          ]
        : const <String>[],
    personName: market
        ? (merchant.isEmpty ? null : merchant)
        : passenger?.displayName ?? (parcel ? 'Envíos' : null),
    personSub: market
        ? 'Recoger pedido'
        : (shop == null ? passenger?.shortRatingLabel : null) ??
            (parcel ? 'Llevar un paquete' : null),
    personVerified: passenger?.verified == true,
    // Sin precio del pasajero no «ofrece» nada.
    priceCaption: agreed
        ? 'Precio:'
        : ownPrice
        ? 'Solicitud'
        : driverFloatingPriceCaption(rules, market: market, parcel: parcel),
    serviceTag: market
        ? (row['merchant_category'] == 'markets' ? 'Supermercado' : 'Restaurante')
        : parcel || category.isEmpty
            ? null
            : (categoryLabel ?? (value) => value)(category),
    note: note == null || note.isEmpty ? null : note,
    acceptLabel: full ? 'Aceptar · $priceLabel' : null,
    actions: full ? 'full' : 'open_only',
  );
}

/// Texto sobre el precio, igual en la oferta de la app y en la tarjeta flotante.
String driverFloatingPriceCaption(
  DriverCounterOfferRules rules, {
  required bool market,
  required bool parcel,
}) {
  if (rules.fixedCoupon) return 'Paga el pasajero';
  if (rules.couponFree) return 'Express te paga';
  if (market) return 'Tarifa del pedido';
  if (parcel) return 'Tarifa del envío';
  return rules.sequentialFixed ? 'Precio fijo' : 'Ofrece';
}

/// Foto https del pasajero para la tarjeta; null si no hay pasajero o no es válida.
String? passengerPhotoFor(DriverRequestPassenger? passenger) {
  final url = passenger?.avatarUrl;
  if (url == null || !url.startsWith('https://')) return null;
  return url;
}

/// Viajes, envíos y pedidos que el servidor ya autorizó para este conductor.
FloatingOfferCard? firstDriverFloatingCard({
  required List<Map<String, dynamic>> rides,
  required List<Map<String, dynamic>> deliveries,
  required DateTime now,
  required String Function(Object amount, String currency) formatPrice,
  double? Function(Map<String, dynamic> row)? pickupDistanceKmOf,
  String Function(String)? paymentLabel,
  String Function(String)? categoryLabel,
  String? Function(Map<String, dynamic> row)? noteOf,
}) {
  for (final ride in rides) {
    final service = ride['service_mode'] == 'parcel'
        ? FloatingOfferService.delivery : FloatingOfferService.taxi;
    final card = driverFloatingCardFromRow(
      ride, service, now, formatPrice: formatPrice,
      pickupDistanceKm: pickupDistanceKmOf?.call(ride),
      paymentLabel: paymentLabel, categoryLabel: categoryLabel,
      noteOf: noteOf, rideTable: true);
    if (card != null) return card;
  }
  for (final delivery in deliveries) {
    final card = driverFloatingCardFromRow(
      delivery, FloatingOfferService.delivery, now, formatPrice: formatPrice,
      pickupDistanceKm: pickupDistanceKmOf?.call(delivery),
      paymentLabel: paymentLabel, categoryLabel: categoryLabel, noteOf: noteOf);
    if (card != null) return card;
  }
  return null;
}

/// Rejects late actions using a newly fetched, authorized row.
bool driverFloatingOfferMatches(
  Map<String, dynamic> row,
  String offerId,
  FloatingOfferService service,
  DateTime now,
) => driverFloatingCardFromRow(
      row, service, now, formatPrice: (amount, currency) => '$currency $amount',
    )?.offerId == offerId;


/// A native accept is held only briefly while the existing driver screen
/// resumes. A new screen or driver account cannot inherit an old action.
bool driverFloatingActionIsRecent(DateTime acceptedAt, DateTime now) {
  final elapsed = now.toUtc().difference(acceptedAt.toUtc());
  return !elapsed.isNegative && elapsed <= const Duration(minutes: 2);
}
