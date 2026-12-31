part of 'video_style_home.dart';

/// Lo que se muestra al llegar: destino, tarifa, descuentos y total.
class PassengerArrivalSummary {
  final String destination;
  final bool parcel;

  /// «Pedir sin destino»: no hay lugar ni montos, solo se califica.
  final bool agreed;
  final num fare;
  final num couponDiscount;
  final num walletPaid;
  final num total;
  final String currency;

  /// Moneda que trae el viaje, sin el valor por defecto de [currency].
  final String? rideCurrency;

  const PassengerArrivalSummary({
    required this.destination,
    required this.parcel,
    required this.fare,
    required this.couponDiscount,
    required this.walletPaid,
    required this.total,
    required this.currency,
    this.rideCurrency,
    this.agreed = false,
  });

  /// [trip] es la fila del viaje con `ride_requests`; si falta, se usa solo lo
  /// que trae la calificación pendiente.
  factory PassengerArrivalSummary.of(
    Map<String, dynamic> pending,
    Map<String, dynamic>? trip,
  ) {
    final ride = trip?['ride_requests'] is Map
        ? Map<String, dynamic>.from(trip!['ride_requests'] as Map)
        : const <String, dynamic>{};
    final coupon = asDouble(trip?['promotion_credit_amount']) ?? 0;
    final wallet = asDouble(trip?['wallet_paid_amount']) ?? 0;
    final due = asDouble(trip?['passenger_due_amount']);
    final charged =
        asDouble(trip?['final_fare']) ?? asDouble(pending['amount']) ?? 0;
    final fare = due == null ? charged : due + coupon + wallet;
    return PassengerArrivalSummary(
      destination: (ride['destination_address'] ??
              pending['destination_address'] ??
              '')
          .toString()
          .trim(),
      parcel: (ride['service_mode'] ?? pending['service_mode']) == 'parcel',
      agreed: rideIsAgreed(ride),
      fare: fare,
      couponDiscount: coupon,
      walletPaid: wallet,
      total: due ?? charged,
      currency: ride['currency']?.toString() ?? 'BOB',
      rideCurrency:
          (ride['currency'] ?? pending['currency'])?.toString(),
    );
  }
}

/// «Llegaste a …»: total del viaje, estrellas y, si aplica, la sombrilla.
/// Devuelve true si se guardó la calificación.
class PassengerArrivedPage extends StatefulWidget {
  final PassengerArrivalSummary summary;

  /// Solo si el conductor se ofreció con sombrilla.
  final bool askUmbrella;
  final Future<void> Function(int score) onRate;
  final Future<void> Function(bool had)? onUmbrella;

  /// Envío: la foto de la entrega (no ocupa espacio si no hay).
  final Widget? deliveryPhoto;

  const PassengerArrivedPage({
    super.key,
    required this.summary,
    required this.askUmbrella,
    required this.onRate,
    this.onUmbrella,
    this.deliveryPhoto,
  });

  @override
  State<PassengerArrivedPage> createState() => _PassengerArrivedPageState();
}

class _PassengerArrivedPageState extends State<PassengerArrivedPage> {
  int _score = 0;
  bool? _umbrella;
  bool _saving = false;
  bool _rated = false;
  String? _error;

  bool get _ready => _score > 0 && (!widget.askUmbrella || _umbrella != null);

  String? get _hint {
    final missingUmbrella = widget.askUmbrella && _umbrella == null;
    if (_score == 0 && missingUmbrella) {
      return 'Califica el viaje y responde lo de la sombrilla para continuar.';
    }
    if (_score == 0) {
      return widget.summary.parcel
          ? 'Califica al repartidor para continuar.'
          : 'Califica el viaje para continuar.';
    }
    if (missingUmbrella) {
      return 'Responde si el conductor tenía sombrilla para continuar.';
    }
    return null;
  }

  Future<void> _done() async {
    if (_saving || !_ready) return;
    if (_expressOfflineBlocked(context)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (!_rated) {
        await widget.onRate(_score);
        _rated = true;
      }
      final had = _umbrella;
      if (widget.askUmbrella && had != null) {
        try {
          await widget.onUmbrella?.call(had);
        } catch (_) {
          // La respuesta de la sombrilla no debe retener al pasajero.
        }
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error =
            friendlyActionError('No se pudo guardar la calificación', error);
      });
    }
  }

  Widget _line(String label, String value, {bool green = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: green ? FontWeight.w700 : FontWeight.w400,
                  color: green
                      ? PassengerPalette.green
                      : PassengerPalette.text(context),
                ),
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: green ? FontWeight.w700 : FontWeight.w400,
                color: green
                    ? PassengerPalette.green
                    : PassengerPalette.text(context),
              ),
            ),
          ],
        ),
      );

  Widget _box(Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: PassengerPalette.surface(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: PassengerPalette.border(context)),
        ),
        child: child,
      );

  Widget _answer(String label, bool value) {
    final on = _umbrella == value;
    final color =
        value ? PassengerPalette.accent(context) : PassengerPalette.red;
    return Expanded(
      child: OutlinedButton(
        onPressed: _saving ? null : () => setState(() => _umbrella = value),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          foregroundColor: on ? Colors.white : PassengerPalette.text(context),
          backgroundColor: on
              ? (value ? PassengerPalette.blue : PassengerPalette.red)
              : null,
          side: BorderSide(
              color: on ? color : PassengerPalette.border(context), width: 1.5),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle:
              const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        child: Text(label),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.summary;
    final text = PassengerPalette.text(context);
    final muted = PassengerPalette.muted(context);
    final place = s.destination.isEmpty ? 'tu destino' : s.destination;
    final hint = _hint;
    return Scaffold(
      backgroundColor: PassengerPalette.surface(context),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 28, 16, 16),
                child: Column(
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: PassengerPalette.isDark(context)
                            ? PassengerPalette.green.withValues(alpha: .18)
                            : PassengerPalette.greenLight,
                      ),
                      child: const Icon(Icons.check_rounded,
                          size: 36, color: PassengerPalette.green),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      s.agreed
                          ? 'Viaje finalizado'
                          : s.parcel
                              ? 'Paquete entregado en $place'
                              : 'Llegaste a $place',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 24,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        color: text,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.parcel
                          ? (ExpressParcelWording.isPanama(currency: s.rideCurrency)
                              ? 'Gracias por pedir tu mandado en Express'
                              : 'Gracias por enviar con Express')
                          : 'Gracias por viajar con Express',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: muted),
                    ),
                    if (!s.agreed) ...[
                      const SizedBox(height: 18),
                      _box(
                        Column(
                          children: [
                            _line('Tarifa', _rideMoney(s.fare, s.currency)),
                            if (s.couponDiscount > 0)
                              _line(
                                s.total <= 0 && s.walletPaid <= 0
                                    ? 'Viaje gratis'
                                    : 'Cupón',
                                '− ${_rideMoney(s.couponDiscount, s.currency)}',
                                green: true,
                              ),
                            if (s.walletPaid > 0)
                              _line(
                                'Billetera',
                                '− ${_rideMoney(s.walletPaid, s.currency)}',
                                green: true,
                              ),
                            Divider(
                                height: 18,
                                color: PassengerPalette.border(context)),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    s.parcel
                                        ? 'Total del ${parcelNoun(currency: s.rideCurrency)}'
                                        : 'Total del viaje',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: text,
                                    ),
                                  ),
                                ),
                                Text(
                                  _rideMoney(s.total, s.currency),
                                  key: const ValueKey('arrived-total'),
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: text,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (s.parcel && widget.deliveryPhoto != null)
                      widget.deliveryPhoto!,
                    const SizedBox(height: 22),
                    Text(
                      s.parcel
                          ? 'Califica al repartidor'
                          : '¿Cómo estuvo tu viaje?',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: text,
                      ),
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 1; i <= 5; i++)
                            IconButton(
                              key: ValueKey('arrived-star-$i'),
                              tooltip: '$i de 5',
                              onPressed: _saving || _rated
                                  ? null
                                  : () => setState(() => _score = i),
                              icon: Icon(
                                i <= _score
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                size: 34,
                                color: PassengerPalette.star,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (widget.askUmbrella) ...[
                      const SizedBox(height: 16),
                      _box(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '¿El conductor tenía sombrilla?',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: text,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              'El conductor se ofreció con sombrilla. Tu '
                              'respuesta ayuda a que el servicio sea confiable.',
                              style: TextStyle(
                                  fontSize: 13, height: 1.35, color: muted),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                _answer('No tenía', false),
                                const SizedBox(width: 8),
                                _answer('Sí, tenía', true),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: Column(
                children: [
                  if (_error != null || hint != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        _error ?? hint!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: _error != null ? PassengerPalette.red : muted,
                        ),
                      ),
                    ),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      key: const ValueKey('arrived-done'),
                      onPressed: _ready && !_saving ? _done : null,
                      style: _passengerMainButton(),
                      child: _saving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Listo'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
