import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'design/express_skeleton.dart';
import 'benefits_service.dart';
import 'design/passenger_palette.dart';
import 'friendly_app_error.dart';
import 'money_format.dart';
import 'services/express_service.dart';

typedef _P = PassengerPalette;

const _months = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', //
  'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];

String _money(Object? value, Object? currency) {
  final text = expressMoney(value, currency);
  return text.startsWith('CLP ') ? '\$ ${text.substring(4)}' : text;
}

double _number(Object? raw) => expressMoneyDouble(raw) ?? 0;

String _shortDate(DateTime d) =>
    '${d.day} ${_months[d.month - 1].substring(0, 3)}';

/// Último día en que sirve: si vence a las 00:00, es el día anterior.
DateTime? _lastDay(Object? raw) => DateTime.tryParse(raw?.toString() ?? '')
    ?.toLocal()
    .subtract(const Duration(minutes: 1));

/// Un cupón listo para mostrar. Los de viaje y los de comida se ven igual.
class PassengerCoupon {
  const PassengerCoupon({
    required this.code,
    required this.name,
    required this.food,
    required this.percent,
    required this.value,
    required this.currency,
    this.cap,
    this.lastDay,
    this.serviceType,
  });

  final String code;
  final String name;
  final bool food;
  final bool percent;
  final double value;
  final double? cap;
  final Object? currency;
  final DateTime? lastDay;
  final String? serviceType;

  factory PassengerCoupon.ride(Map<String, dynamic> row, Object? currency) =>
      PassengerCoupon(
        code: row['code']?.toString() ?? '',
        name: row['name']?.toString() ?? 'Cupón',
        food: false,
        percent: row['discount_type'] == 'percent',
        value: _number(row['value']),
        cap: expressMoneyDouble(row['max_discount']),
        currency: currency,
        lastDay: _lastDay(row['expires_at']),
        serviceType: row['service_type']?.toString(),
      );

  factory PassengerCoupon.food(Map<String, dynamic> row) => PassengerCoupon(
        code: row['code']?.toString() ?? '',
        name: row['title']?.toString().trim().isNotEmpty == true
            ? row['title'].toString()
            : 'Cupón de comida',
        food: true,
        percent: row['discount_type'] == 'percent',
        value: _number(row['discount_value']),
        cap: expressMoneyDouble(row['max_discount']),
        currency: row['currency_code'],
        lastDay: _lastDay(row['ends_at']),
      );

  bool get free => !food && percent && value >= 100;

  String get _percentText =>
      '${value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1)} %';

  String get big =>
      free ? 'GRATIS' : (percent ? _percentText : _money(value, currency));

  String get small =>
      free && cap != null ? 'hasta ${_money(cap, currency)}' : 'de descuento';

  String get what {
    final limit = cap == null ? '' : ', hasta ${_money(cap, currency)}';
    if (free) return 'Viaje gratis$limit';
    return '$big en tu ${food ? 'pedido' : 'viaje'}${percent ? limit : ''}';
  }

  String get where => food
      ? 'Restaurantes'
      : passengerBenefitIsMoto(serviceType)
          ? 'Mototaxi con precio fijo'
          : 'Viajes con precio fijo';

  int? daysLeft(DateTime now) {
    final day = lastDay;
    if (day == null) return null;
    return DateTime.utc(day.year, day.month, day.day)
        .difference(DateTime.utc(now.year, now.month, now.day))
        .inDays;
  }

  bool soon(DateTime now) => (daysLeft(now) ?? 9) <= 1;

  String endText(DateTime now) {
    final days = daysLeft(now);
    if (days == null) return 'No vence';
    if (days <= 0) return 'Vence hoy';
    if (days == 1) return 'Vence mañana';
    return 'Vence en $days días';
  }

  String get untilText {
    final day = lastDay;
    return day == null
        ? 'No vence'
        : '${day.day} de ${_months[day.month - 1]} de ${day.year}';
  }
}

bool passengerBenefitIsMoto(String? serviceType) =>
    const {'moto', 'motorcycle', 'motorcycle_comfort'}.contains(serviceType);

/// De dónde salen los datos; las pruebas usan uno propio.
class PassengerBenefitsSource {
  const PassengerBenefitsSource({
    required this.load,
    required this.foodCoupons,
    required this.claimGift,
    required this.saveFood,
  });

  factory PassengerBenefitsSource.live(ExpressService service) {
    final benefits = BenefitsService();
    return PassengerBenefitsSource(
      load: benefits.passengerBenefits,
      foodCoupons: service.deliveryMyCoupons,
      claimGift: benefits.claimGiftCoupon,
      saveFood: service.deliverySaveCoupon,
    );
  }

  final Future<Map<String, dynamic>> Function() load;
  final Future<List<Map<String, dynamic>>> Function() foodCoupons;
  final Future<Map<String, dynamic>> Function(String code) claimGift;
  final Future<Map<String, dynamic>> Function(String code) saveFood;
}

/// «Cupones y beneficios» del pasajero (ESPECIFICACION.md, sección 4.28).
/// El conductor tiene `DriverChallengesPage` y `DriverReferralsPage`.
class PassengerBenefitsPage extends StatefulWidget {
  const PassengerBenefitsPage({
    super.key,
    required this.source,
    required this.onUseRide,
    required this.onUseFood,
    this.now,
  });

  final PassengerBenefitsSource source;

  /// Abre «Fija tu destino» con el cupón puesto. La página ya se cerró.
  final ValueChanged<String> onUseRide;

  /// Abre los restaurantes; null si la zona no los tiene.
  final VoidCallback? onUseFood;
  final DateTime Function()? now;

  @override
  State<PassengerBenefitsPage> createState() => _PassengerBenefitsPageState();
}

class _PassengerBenefitsPageState extends State<PassengerBenefitsPage> {
  final _code = TextEditingController();
  Map<String, dynamic>? _data;
  List<PassengerCoupon> _coupons = const [];
  bool _loading = true, _failed = false, _adding = false, _usedOpen = false;
  String? _codeError;

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _data == null;
      _failed = false;
    });
    try {
      final food = widget.onUseFood == null
          ? Future.value(const <Map<String, dynamic>>[])
          // Sin los de comida se ven igual los de viaje.
          : widget.source
              .foodCoupons()
              .catchError((Object _) => const <Map<String, dynamic>>[]);
      final data = await widget.source.load();
      final foodRows = await food;
      if (!mounted) return;
      final rides = data['coupons'] is List ? data['coupons'] as List : const [];
      setState(() {
        _data = data;
        _coupons = [
          for (final row in rides.whereType<Map>())
            PassengerCoupon.ride(
                Map<String, dynamic>.from(row), data['currency']),
          for (final row in foodRows)
            if (row['status'] == 'available') PassengerCoupon.food(row),
        ];
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = _data == null;
      });
      if (_data != null) _toast('No se pudieron actualizar tus beneficios.');
    }
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  void _use(PassengerCoupon coupon) {
    if (coupon.food) {
      final open = widget.onUseFood;
      Navigator.of(context).pop();
      open?.call();
    } else {
      _useRide(coupon.code);
    }
  }

  void _useRide(String code) {
    Navigator.of(context).pop();
    widget.onUseRide(code);
  }

  Future<void> _add() async {
    final code = _code.text.trim().toUpperCase();
    if (code.isEmpty || _adding) return;
    setState(() {
      _adding = true;
      _codeError = null;
    });
    String? error;
    String done = 'Cupón guardado en tu cuenta.';
    try {
      final gift = await widget.source.claimGift(code);
      if (gift['status'] == 'not_gift') {
        // No es un regalo: puede ser un cupón de viaje para todos o uno de comida.
        if (_coupons.any((c) => c.code.toUpperCase() == code)) {
          error = 'Este cupón ya está en tu cuenta.';
        } else {
          // Sin restaurantes activos en la zona no se nombra ni guarda comida.
          final food = widget.onUseFood == null
              ? const <String, dynamic>{}
              : await widget.source.saveFood(code);
          if (food['ok'] == true) {
            done = 'Cupón de comida guardado en tu cuenta.';
          } else {
            error = food['message']?.toString() ??
                'Ese código no existe. Revísalo e inténtalo de nuevo.';
          }
        }
      } else if (gift['status'] == 'claimed') {
        done = 'Cupón de regalo guardado en tu cuenta.';
      } else {
        error = gift['message']?.toString() ?? 'No se pudo agregar el cupón.';
      }
    } catch (e) {
      error = friendlyActionError('No se pudo agregar el cupón', e);
    }
    if (!mounted) return;
    setState(() {
      _adding = false;
      _codeError = error;
      if (error == null) _code.clear();
    });
    if (error == null) {
      FocusScope.of(context).unfocus();
      _toast(done);
      await _load();
    }
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w900,
            color: _P.text(context),
          ),
        ),
      );

  BoxDecoration _card({double radius = 18}) => BoxDecoration(
        color: _P.surface(context),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: _P.border(context)),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: _P.soft(context),
        appBar: AppBar(
          toolbarHeight: 56,
          backgroundColor: _P.surface(context),
          foregroundColor: _P.text(context),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          automaticallyImplyLeading: false,
          leadingWidth: 50,
          leading: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: IconButton(
              tooltip: 'Volver',
              onPressed: () => Navigator.maybePop(context),
              icon: const Icon(Icons.arrow_back),
              color: _P.text(context),
            ),
          ),
          titleSpacing: 4,
          title: Text(
            'Cupones y beneficios',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: _P.text(context),
            ),
          ),
        ),
        body: _loading
            ? const ExpressSkeleton(ExpressSkeletonKind.cards)
            : _failed
                ? _error()
                : RefreshIndicator(onRefresh: _load, child: _content()),
      );

  Widget _error() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_rounded, size: 44, color: _P.muted(context)),
              const SizedBox(height: 10),
              Text(
                'No se pudieron cargar tus beneficios.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _P.text(context),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _load,
                style: _pill(_P.blue, Colors.white),
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );

  Widget _content() {
    final free = _data?['free_trip'];
    final history = [
      for (final row in (_data?['history'] as List? ?? const []))
        if (row is Map) Map<String, dynamic>.from(row),
    ];
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
          16, 14, 16, 28 + MediaQuery.paddingOf(context).bottom),
      children: [
        if (free is Map && _number(free['threshold']) > 0)
          _FreeTripCard(
            data: Map<String, dynamic>.from(free),
            currency: free['currency'] ?? _data?['currency'],
            onUse: (free['code']?.toString() ?? '').isEmpty
                ? null
                : () => _useRide(free['code'].toString()),
          ),
        _heading(_coupons.isEmpty
            ? 'Tus cupones'
            : 'Tus cupones (${_coupons.length})'),
        if (_coupons.isEmpty) _empty(),
        for (final (i, coupon) in _coupons.indexed) ...[
          if (i > 0) const SizedBox(height: 10),
          _Ticket(
            coupon: coupon,
            now: _now,
            onOpen: () => _details(coupon),
            onUse: () => _use(coupon),
          ),
        ],
        _heading('¿Tienes un código?'),
        _codeRow(),
        if (_codeError != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _codeError!,
                key: const ValueKey('benefits-code-error'),
                style: const TextStyle(
                    fontSize: 14, height: 1.4, color: _P.red),
              ),
            ),
          ),
        _heading('Cómo funcionan'),
        Container(
          decoration: _card(),
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              _how(Icons.sell, 'Los cupones de viaje valen solo con precio fijo.'),
              _how(Icons.confirmation_number, 'Se usa un cupón por viaje.'),
              _how(Icons.payments, 'Paga lo que quede en efectivo o con QR.'),
            ],
          ),
        ),
        if (history.isNotEmpty) ..._used(history),
      ],
    );
  }

  Widget _how(IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            Icon(icon, size: 22, color: _P.accent(context)),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                    fontSize: 14, height: 1.4, color: _P.text(context)),
              ),
            ),
          ],
        ),
      );

  Widget _empty() => Container(
        key: const ValueKey('benefits-empty'),
        decoration: _card(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
        child: Column(
          children: [
            const Icon(Icons.confirmation_number,
                size: 36, color: _P.blueBorder),
            const SizedBox(height: 6),
            Text(
              'Ahora no tienes cupones',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _P.text(context),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Cuando ganes uno o agregues un código, aparecerá aquí.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 13.5, height: 1.45, color: _P.muted(context)),
            ),
          ],
        ),
      );

  Widget _codeRow() => ValueListenableBuilder(
        valueListenable: _code,
        builder: (context, value, _) {
          final ready = value.text.trim().isNotEmpty && !_adding;
          return Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('benefits-code'),
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  enableSuggestions: false,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(64),
                    TextInputFormatter.withFunction((_, next) =>
                        next.copyWith(text: next.text.toUpperCase())),
                  ],
                  onChanged: (_) {
                    if (_codeError != null) setState(() => _codeError = null);
                  },
                  onSubmitted: (_) => _add(),
                  style: TextStyle(fontSize: 15, color: _P.text(context)),
                  decoration: InputDecoration(
                    hintText: 'Escribe tu código',
                    filled: true,
                    fillColor: _P.surface(context),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 14),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: _P.isDark(context)
                            ? _P.border(context)
                            : _P.fieldLine,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide:
                          BorderSide(color: _P.accent(context), width: 2),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: ready ? _add : null,
                style: _pill(_P.blue, Colors.white, height: 50),
                child: Text(_adding ? 'Agregando…' : 'Agregar'),
              ),
            ],
          );
        },
      );

  List<Widget> _used(List<Map<String, dynamic>> history) => [
        const SizedBox(height: 10),
        Semantics(
          button: true,
          expanded: _usedOpen,
          child: InkWell(
            onTap: () => setState(() => _usedOpen = !_usedOpen),
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 48,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Cupones usados',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: _P.text(context),
                      ),
                    ),
                  ),
                  Icon(
                    _usedOpen
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    color: _P.muted(context),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_usedOpen)
          Container(
            decoration: _card(),
            child: Column(
              children: [
                for (final (i, row) in history.indexed)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    decoration: i == 0
                        ? null
                        : BoxDecoration(
                            border: Border(
                                top: BorderSide(color: _P.border(context)))),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                row['name']?.toString() ?? 'Cupón',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: _P.text(context),
                                ),
                              ),
                              Text(
                                _usedDate(row['created_at']),
                                style: TextStyle(
                                    fontSize: 12.5, color: _P.muted(context)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Ahorraste ${_money(row['amount'], row['currency'] ?? _data?['currency'])}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _P.green,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ];

  String _usedDate(Object? raw) {
    final d = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    return d == null ? '' : '${_shortDate(d)} ${d.year}';
  }

  Future<void> _details(PassengerCoupon coupon) async {
    final use = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: _P.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => _CouponDetails(coupon: coupon),
    );
    if (use == true && mounted) _use(coupon);
  }
}

ButtonStyle _pill(Color background, Color foreground, {double height = 44}) =>
    FilledButton.styleFrom(
      backgroundColor: background,
      foregroundColor: foreground,
      disabledBackgroundColor: _P.line,
      disabledForegroundColor: _P.disabledInk,
      minimumSize: Size(0, height),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      shape: const StadiumBorder(),
      textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
    );

/// Una casilla por viaje y el regalo al final.
class _FreeTripCard extends StatelessWidget {
  const _FreeTripCard(
      {required this.data, required this.currency, required this.onUse});

  final Map<String, dynamic> data;
  final Object? currency;
  final VoidCallback? onUse;

  static const _soft = Color(0xFFDCE6FA);
  static const _ordinals = [
    'primero', 'segundo', 'tercero', 'cuarto', 'quinto', //
    'sexto', 'séptimo', 'octavo', 'noveno', 'décimo',
  ];

  @override
  Widget build(BuildContext context) {
    final goal = _number(data['threshold']).toInt();
    final ready = onUse != null;
    final done = ready
        ? goal
        : _number(data['progress']).toInt().clamp(0, goal).toInt();
    final left = goal - done;
    final cap = expressMoneyDouble(data['free_trip_cap']);
    final end = _lastDay(ready
        ? data['expires_at'] ?? data['ends_at']
        : data['ends_at']);
    final next = goal < 10 ? 'el ${_ordinals[goal]}' : 'el siguiente';
    final viajes = goal == 1 ? 'viaje' : 'viajes';
    final small = [
      passengerBenefitIsMoto(data['service_type']?.toString())
          ? 'En mototaxi'
          : 'En tus viajes',
      if (cap != null) 'hasta ${_money(cap, currency)}',
      if (end != null) 'válido hasta el ${_shortDate(end)}',
    ].join(' · ');
    return Container(
      key: const ValueKey('benefits-free-trip'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _P.blueDark,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            ready
                ? '¡Tu próximo viaje es gratis!'
                : left == 1
                    ? 'Te falta 1 viaje para uno gratis'
                    : 'Te faltan $left viajes para uno gratis',
            style: const TextStyle(
              fontSize: 20,
              height: 1.2,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            ready
                ? 'Completaste $goal $viajes. Después de usarlo, la cuenta empieza de nuevo.'
                : 'Haz $goal $viajes pagados y $next es gratis.',
            style: const TextStyle(fontSize: 14, height: 1.4, color: _soft),
          ),
          const SizedBox(height: 14),
          Semantics(
            label: '$done de $goal viajes hechos',
            excludeSemantics: true,
            child: goal > 6
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: done / goal,
                      minHeight: 10,
                      color: Colors.white,
                      backgroundColor: const Color(0x40FFFFFF),
                    ),
                  )
                : Row(
                    children: [
                      for (var n = 1; n <= goal + 1; n++) ...[
                        if (n > 1) const Spacer(),
                        Flexible(
                          flex: 12,
                          child: _Stamp(
                            number: n,
                            filled: n <= goal ? n <= done : ready,
                            gift: n > goal,
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
          if (ready) ...[
            const SizedBox(height: 14),
            FilledButton(
              onPressed: onUse,
              style: _pill(Colors.white, _P.blueDark, height: 48).copyWith(
                textStyle: const WidgetStatePropertyAll(
                    TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              child: const Text('Usar mi viaje gratis'),
            ),
          ],
          const SizedBox(height: 14),
          Text(small, style: const TextStyle(fontSize: 12.5, color: _soft)),
        ],
      ),
    );
  }
}

class _Stamp extends StatelessWidget {
  const _Stamp(
      {required this.number, required this.filled, required this.gift});

  final int number;
  final bool filled;
  final bool gift;

  @override
  Widget build(BuildContext context) {
    final ink = filled ? _P.blueDark : Colors.white;
    return AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(
        painter: _StampPainter(filled: filled, dashed: gift && !filled),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: gift
              ? Icon(Icons.card_giftcard, size: 22, color: ink)
              : filled
                  ? Icon(Icons.check, size: 22, color: ink)
                  : Text(
                      '$number',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFDCE6FA),
                      ),
                    ),
        ),
      ),
    );
  }
}

class _StampPainter extends CustomPainter {
  const _StampPainter({required this.filled, required this.dashed});
  final bool filled;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 1;
    if (filled) {
      canvas.drawCircle(center, radius + 1, Paint()..color = Colors.white);
      return;
    }
    final line = Paint()
      ..color = const Color(0x73FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    if (!dashed) {
      canvas.drawCircle(center, radius, line);
      return;
    }
    const pieces = 16;
    const step = 2 * 3.141592653589793 / pieces;
    for (var i = 0; i < pieces; i++) {
      canvas.drawArc(Rect.fromCircle(center: center, radius: radius),
          i * step, step * .6, false, line);
    }
  }

  @override
  bool shouldRepaint(_StampPainter old) =>
      old.filled != filled || old.dashed != dashed;
}

/// Cupón con forma de boleto.
class _Ticket extends StatelessWidget {
  const _Ticket({
    required this.coupon,
    required this.now,
    required this.onOpen,
    required this.onUse,
  });

  final PassengerCoupon coupon;
  final DateTime now;
  final VoidCallback onOpen;
  final VoidCallback onUse;

  @override
  Widget build(BuildContext context) {
    final dark = _P.isDark(context);
    final accent = dark ? _P.accent(context) : _P.blueDark;
    Widget notch({double? top, double? bottom}) => Positioned(
          left: 97,
          top: top,
          bottom: bottom,
          child: Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: _P.soft(context),
              shape: BoxShape.circle,
              border: Border.all(color: _P.border(context)),
            ),
          ),
        );
    return Material(
      color: _P.surface(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: _P.border(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Stack(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 112),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      width: 104,
                      color: _P.accentSoft(context),
                      child: CustomPaint(
                        foregroundPainter: _DashedEdge(
                            dark ? _P.border(context) : _P.blueBorder),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  coupon.big,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: coupon.big.length > 5 ? 19 : 27,
                                    height: 1.1,
                                    fontWeight: FontWeight.w900,
                                    color: accent,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                coupon.small,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 6, 14),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              coupon.name,
                              style: TextStyle(
                                fontSize: 16,
                                height: 1.2,
                                fontWeight: FontWeight.w800,
                                color: _P.text(context),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              coupon.where,
                              style: TextStyle(
                                  fontSize: 13,
                                  height: 1.35,
                                  color: _P.muted(context)),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              coupon.endText(now),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: coupon.soon(now)
                                    ? _P.amber
                                    : _P.muted(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Center(
                        child: Semantics(
                          label: 'Usar ${coupon.name}',
                          excludeSemantics: true,
                          button: true,
                          onTap: onUse,
                          child: FilledButton(
                            onPressed: onUse,
                            style: _pill(_P.blue, Colors.white),
                            child: const Text('Usar'),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            notch(top: -8),
            notch(bottom: -8),
          ],
        ),
      ),
    );
  }
}

class _DashedEdge extends CustomPainter {
  const _DashedEdge(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..strokeWidth = 2;
    for (var y = 8.0; y < size.height - 4; y += 8) {
      canvas.drawLine(
          Offset(size.width - 1, y), Offset(size.width - 1, y + 4), line);
    }
  }

  @override
  bool shouldRepaint(_DashedEdge old) => old.color != color;
}

class _CouponDetails extends StatelessWidget {
  const _CouponDetails({required this.coupon});
  final PassengerCoupon coupon;

  @override
  Widget build(BuildContext context) {
    Widget row(IconData icon, String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 22, color: _P.accent(context)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: TextStyle(
                            fontSize: 12.5, color: _P.muted(context))),
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.35,
                        fontWeight: FontWeight.w700,
                        color: _P.text(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          20, 10, 20, 24 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: _P.fieldLine,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            coupon.name,
            style: TextStyle(
              fontSize: 22,
              height: 1.2,
              fontWeight: FontWeight.w900,
              color: _P.text(context),
            ),
          ),
          const SizedBox(height: 8),
          row(Icons.sell, 'Descuento', coupon.what),
          row(Icons.place, 'Dónde vale', coupon.where),
          row(Icons.event, 'Vence', coupon.untilText),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
            decoration: BoxDecoration(
              color: _P.accentSoft(context),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    coupon.code,
                    style: TextStyle(
                      fontSize: 15,
                      letterSpacing: .5,
                      fontWeight: FontWeight.w800,
                      color: _P.text(context),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    await Clipboard.setData(ClipboardData(text: coupon.code));
                    messenger
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                          const SnackBar(content: Text('Código copiado.')));
                  },
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    foregroundColor: _P.accent(context),
                    textStyle: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                  child: const Text('Copiar'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: _pill(_P.blue, Colors.white, height: 52).copyWith(
              shape: WidgetStatePropertyAll(RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14))),
              textStyle: const WidgetStatePropertyAll(
                  TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            ),
            child:
                Text(coupon.food ? 'Ver restaurantes' : 'Usar en un viaje'),
          ),
        ],
      ),
    );
  }
}
