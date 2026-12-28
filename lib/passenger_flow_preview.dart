part of 'video_style_home.dart';

/// Piezas privadas del recorrido del pasajero con datos de ejemplo, para las
/// pruebas de diseño. La app no lo usa.
@visibleForTesting
class PassengerFlowPreview {
  const PassengerFlowPreview._();

  static const Map<String, dynamic> ride = {
    'id': 'r1',
    'category': 'motorcycle',
    'service_mode': 'ride',
    'currency': 'CLP',
    'proposed_fare': 2500,
    'pickup_address': 'Calle Arturo Pérez Canto 2062',
    'destination_address': 'Mall Zofri',
    'scheduled_for': '2026-12-21T19:30:00',
  };

  static const Map<String, dynamic> driver = {
    'id': 'd1',
    'full_name': 'Juan Pérez',
  };
  static const Map<String, dynamic> driverProfile = {
    'rating': 4.9,
    'completed_trips': 312,
    'vehicle_summary': 'Honda CB 125',
  };

  static Widget routeCard({
    String serviceType = 'ride',
    List<Map<String, dynamic>> services = const [
      {
        'service_key': 'motorcycle',
        'name': 'Moto Express',
        'vehicle_type': 'motorcycle',
        'capacity': 1,
      },
    ],
    String priceChoice = 'offer',
    bool offerOnly = false,
    // Cotizaciones de cada precio.
    double fixedQuoteAmount = 2500,
    double offerQuoteAmount = 2500,
    String category = 'motorcycle',
    // Formas nuevas de pedir; sin esto la tarjeta es la de siempre.
    bool lowFareAllowed = false,
    bool driverPrice = false,
    ValueChanged<String>? onPriceMode,
    num fare = 2500,
    ValueChanged<String>? onCategory,
    // Cómo cotiza el envío: 'fixed', 'both' u 'offer' (ciudad sin cambiar).
    String parcelMode = 'fixed',
    String couponCode = '',
    double couponDiscount = 0,
    String payment = 'cash',
    ValueChanged<num>? onFare,
    VoidCallback? onCreate,
    VoidCallback? onDetails,
    VoidCallback? onCoupon,
    ExpressService? service,
    bool useWallet = false,
    ValueChanged<bool>? onUseWallet,
  }) =>
      _RouteCard(
        onDetails: onDetails,
        panel: _RideServiceChooserPanel(
          service: service,
          useWalletMixed: useWallet,
          onUseWalletMixed: onUseWallet,
          serviceType: serviceType,
          parcelAvailable: true,
          parcelKind: 'moto',
          onParcelKind: (_) {},
          parcelSenderName: TextEditingController(),
          parcelSenderPhone: TextEditingController(),
          parcelRecipientName: TextEditingController(),
          parcelRecipientPhone: TextEditingController(),
          parcelDescription: TextEditingController(),
          parcelPhotoCount: 0,
          parcelPhotosUploading: false,
          onAddParcelPhotos: () {},
          onType: (_) {},
          services: services,
          settings: const {},
          zoneName: 'Iquique',
          currencyCode: 'CLP',
          category: category,
          payment: payment,
          fare: fare,
          minimumFare: 2000,
          lowFareAllowed: lowFareAllowed,
          driverPrice: driverPrice,
          onPriceMode: onPriceMode,
          fareReady: true,
          serviceFares: const {'motorcycle': 2500, 'economy': 3400},
          couponsAllowed: !offerOnly,
          fixedPrice: serviceType == 'delivery' && parcelMode != 'offer',
          priceChoice: offerOnly ||
                  (serviceType == 'delivery' && parcelMode != 'both')
              ? null
              : RidePriceChoice(
                  selected:
                      serviceType == 'delivery' ? 'fixed' : priceChoice,
                  fixedAmount: fixedQuoteAmount,
                  offerAmount: offerQuoteAmount,
                ),
          demandQuote: const {
            'dynamic_pricing_enabled': true,
            'demand_level': 'normal',
          },
          scheduledFor: null,
          routeDistanceKm: 3.4,
          routeDurationMinutes: 9,
          routing: false,
          quoting: false,
          creating: false,
          onReviewRoute: () {},
          onRetryFare: () {},
          onCategory: onCategory ?? (_) {},
          onFare: onFare ?? (_) {},
          onEditFare: () {},
          onSchedule: () {},
          onPayment: () {},
          benefitCouponCode: couponCode,
          benefitCouponDiscount: couponDiscount,
          onCoupon: onCoupon ?? () {},
          onCreate: onCreate ?? () {},
        ),
      );

  static Widget parcelDetails({bool complete = true, VoidCallback? onCreate}) =>
      _ParcelDetailsSecondPanel(
        senderName: TextEditingController(text: complete ? 'Ana Soto' : ''),
        senderPhone: TextEditingController(text: complete ? '912345678' : ''),
        recipientName: TextEditingController(text: complete ? 'Luis Vera' : ''),
        recipientPhone:
            TextEditingController(text: complete ? '987654321' : ''),
        description: TextEditingController(),
        photoCount: 0,
        photosUploading: false,
        creating: false,
        quoting: false,
        fareReady: true,
        onPhotos: () {},
        onBack: () {},
        onCreate: onCreate ?? () {},
      );

  /// El viaje de «Pedir sin destino»: sin destino ni precio.
  static const Map<String, dynamic> agreedRide = {
    'id': 'r2',
    'category': 'motorcycle',
    'service_mode': 'taxi',
    'currency': 'CLP',
    'pricing_mode': agreedPricingMode,
    'pickup_address': 'Calle Arturo Pérez Canto 2062',
  };

  static Widget agreedPickupExtra(List<Map<String, dynamic>> services) =>
      _AgreedPickupExtra(
        services: services,
        category: services.first['service_key'].toString(),
        onCategory: (_) {},
      );

  static Widget driverTrip({
    required String status,
    bool agreed = true,
    String? primaryLabel,
  }) =>
      _DriverActiveTripCard(
        trip: {
          'id': '',
          'status': status,
          'ride_requests': agreed ? agreedRide : ride,
        },
        passenger: const {'full_name': 'Camila Rojas'},
        onMap: () {},
        onChat: () {},
        onCall: () {},
        onEmergency: () {},
        primaryLabel: primaryLabel ??
            _driverTripNextLabel(status, agreed: agreed),
        onPrimary: () {},
        onCancel: agreed && status == 'driver_waiting' ? null : () {},
      );

  static Widget searching({bool agreed = false}) => _PanelShell(
        controller: null,
        soft: true,
        children: [
          _PassengerSearchStatusCard(
            ride: {
              ...(agreed ? agreedRide : ride),
              'scheduled_for': null,
              'expires_at': DateTime.now()
                  .toUtc()
                  .add(const Duration(seconds: 173))
                  .toIso8601String(),
            },
            viewedCount: 0,
            viewers: const [],
            nearbyCount: 10,
            autoAcceptNearest: false,
            onAutoAcceptNearest: (_) {},
            onCancel: () {},
          ),
        ],
      );

  static Widget offers({bool umbrellaHours = true}) => Column(
        children: [
          _OffersHeaderV2(
            worker: 'conductor',
            count: 2,
            onCancel: () {},
          ),
          const SizedBox(height: 12),
          for (final umbrella in [true, false]) ...[
            _PassengerDriverOfferCardV2(
              offer: {
                'id': umbrella ? 'o1' : 'o2',
                'proposed_fare': umbrella ? 2500 : 3000,
                'eta_minutes': 3,
                'driver_distance_km': .8,
                'moto_umbrella': umbrella,
                'driver_user': driver,
                'driver_profiles': driverProfile,
              },
              currency: 'CLP',
              remainingSeconds: umbrella ? 24 : 7,
              passengerFare: 2500,
              serviceKey: 'motorcycle',
              umbrellaHours: umbrellaHours,
              onAccept: () {},
              onReject: () {},
            ),
            const SizedBox(height: 10),
          ],
        ],
      );

  static Widget trip({
    String status = 'driver_arriving',
    bool parcel = false,
    bool agreed = false,
  }) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
        child: _PassengerActiveTripCard(
          trip: {
            'id': '',
            'status': status,
            if (!agreed) 'boarding_pin': '4826',
            if (!agreed) 'final_fare': 2500,
            if (!agreed) 'passenger_due_amount': 2500,
            'driver_waiting_since': DateTime.now().toUtc().toIso8601String(),
            'ride_requests': {
              ...(agreed ? agreedRide : ride),
              if (parcel) 'service_mode': 'parcel',
              'category': parcel ? 'motorcycle' : 'motorcycle_comfort',
            },
          },
          driver: driver,
          driverProfile: driverProfile,
          vehicle: const {
            'color': 'Roja',
            'brand': 'Honda',
            'model': 'CB 125',
            'plate': 'ABCD12',
          },
          adSettings: const {},
          onMap: () {},
          onChat: () {},
          onCall: () {},
          onShare: () {},
          onEmergency: () {},
          onPassengerOnWay: () async => true,
          onCancel: () {},
        ),
      );

  static Widget scheduled({bool accepted = false}) => _PanelShell(
        controller: null,
        handle: true,
        children: [
          accepted
              ? _ReservedScheduledRideCard(
                  ride: ride,
                  driver: driver,
                  driverProfile: driverProfile,
                  onCancel: () {},
                )
              : _ScheduledRideCard(ride: ride, onCancel: () {}),
        ],
      );

  static Widget coupons({String applied = ''}) => _CouponSheet(
        appliedCode: applied,
        appliedInfo: null,
        appliedDiscount: applied.isEmpty ? 0 : 1000,
        available: const [
          {
            'code': 'BIENVENIDA',
            'discount_type': 'fixed',
            'value': 1000,
            'discount': 1000,
            'expires_at': '2026-12-31T12:00:00Z',
          },
          {
            'code': 'GRATIS',
            'discount_type': 'fixed',
            'value': 3000,
            'discount': 3000,
            'cash_only': true,
          },
        ],
        currency: 'CLP',
      );
}
