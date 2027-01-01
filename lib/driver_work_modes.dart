import 'dart:async';

import 'package:flutter/material.dart';

import 'design/express_skeleton.dart';
import 'design/passenger_palette.dart';
import 'driver_home_pieces.dart' show DriverFloatPill;
import 'driver_notice_sheet.dart';
import 'driver_page_kit.dart';
import 'driver_subscription_page.dart';
import 'driver_wallet_gateway_dialog.dart';
import 'express_account_pages.dart' show DriverTopupForm;
import 'friendly_app_error.dart';
import 'services/express_service.dart';

// «Ofertado y precio fijo»: con plan el conductor elige qué viajes recibe, sin
// comisión; sin plan recibe todos, paga comisión sobre el precio acordado y
// puede deber hasta un límite; al llegar se pausan todos. «Pedir sin destino»
// no tiene precio en la app y no paga. Cupones, retos y adicionales son solo de
// precio fijo (docs/maquetas/flujo-conductor, pantalla 13). Con el interruptor
// `driver_work_modes_enabled` apagado nada de esto aparece ni llama al
// servidor. Los montos los calcula el servidor: la app solo los muestra.

const driverWorkModesKey = 'driver_work_modes_enabled';

/// Sube cuando se recarga o se cambia la elección, para refrescar las pantallas
/// que siguen abiertas.
final driverWorkModesRevision = ValueNotifier<int>(0);

double _number(Object? value) => double.tryParse('$value') ?? 0;

/// Respuesta de `my_driver_work_modes_v1`.
class DriverWorkModes {
  final bool enabled;

  /// Lo que recibe de verdad: sin plan, todos los viajes.
  final bool offered;
  final bool fixed;

  /// Con plan vigente elige qué recibe y no paga comisión.
  final bool canChoose;
  final double percent;

  /// Cuánto puede deber sin plan.
  final double debtLimit;
  final String currency;
  final double balance;

  /// 'off', 'ok', 'low' o 'paused'.
  final String fixedState;
  final bool planRequired;
  final bool planOk;
  final DateTime? planUntil;

  /// null, 'plan' o 'saldo'.
  final String? block;

  const DriverWorkModes({
    required this.enabled,
    this.offered = true,
    this.fixed = false,
    this.canChoose = true,
    this.percent = 0,
    this.debtLimit = 0,
    this.currency = 'BOB',
    this.balance = 0,
    this.fixedState = 'off',
    this.planRequired = false,
    this.planOk = true,
    this.planUntil,
    this.block,
  });

  static const off = DriverWorkModes(enabled: false);

  static DriverWorkModes parse(Object? raw) {
    if (raw is! Map || raw['enabled'] != true) return off;
    return DriverWorkModes(
      enabled: true,
      offered: raw['offered'] != false,
      fixed: raw['fixed'] == true,
      canChoose: raw['can_choose'] != false,
      percent: _number(raw['percent']),
      debtLimit: _number(raw['debt_limit']),
      currency: '${raw['currency'] ?? 'BOB'}',
      balance: _number(raw['balance']),
      fixedState: '${raw['fixed_state'] ?? 'off'}',
      planRequired: raw['plan_required'] == true,
      planOk: raw['plan_ok'] != false,
      planUntil: DateTime.tryParse('${raw['plan_until']}')?.toLocal(),
      block: raw['block']?.toString(),
    );
  }

  /// Sin plan la pausa y el aviso de deuda valen para todos los viajes.
  bool get paused =>
      enabled && (fixed || !canChoose) && fixedState == 'paused';
  bool get lowBalanceNow =>
      enabled && (fixed || !canChoose) && fixedState == 'low';

  /// Retos y adicionales solo valen en precio fijo.
  bool get showsBenefits => !enabled || fixed;

  /// En pausa el interruptor de precio fijo sale apagado.
  bool get fixedOn => fixed && !paused;
  bool get offeredOn => offered && !paused;

  /// «Ofertado», «Precio fijo» u «Ofertado y precio fijo», según lo que recibe.
  String get label => paused
      ? 'Viajes en pausa'
      : offeredOn && fixedOn
      ? 'Ofertado y precio fijo'
      : fixedOn
      ? 'Precio fijo'
      : offeredOn
      ? 'Ofertado'
      : 'Elige qué viajes recibir';
}

/// «10» o «7,5».
String driverPercent(num value) => value == value.roundToDouble()
    ? '${value.round()}'
    : '$value'.replaceAll('.', ',');

/// Montos de un viaje de precio fijo (`my_driver_ride_money_v1`).
class DriverRideMoney {
  final double value;
  final double passengerPays;
  final double coupon;
  final double commission;
  final double extra;
  final String extraName;
  final double net;
  const DriverRideMoney({
    required this.value,
    required this.passengerPays,
    required this.coupon,
    required this.commission,
    required this.net,
    this.extra = 0,
    this.extraName = '',
  });

  static DriverRideMoney? parse(Object? raw) {
    if (raw is! Map || _number(raw['value']) <= 0) return null;
    return DriverRideMoney(
      value: _number(raw['value']),
      passengerPays: _number(raw['passenger_pays']),
      coupon: _number(raw['coupon']),
      commission: _number(raw['commission']),
      net: _number(raw['net']),
      extra: _number(raw['extra']),
      extraName: '${raw['extra_name'] ?? ''}'.trim(),
    );
  }

  String? couponLine(Object? currency) => coupon <= 0
      ? null
      : 'El pasajero te paga ${driverMoney(passengerPays, currency)} · '
            'Express te pone ${driverMoney(coupon, currency)}';

  String? extraLabel(Object? currency) => extra <= 0
      ? null
      : '+ ${driverMoney(extra, currency)} adicional'
            '${extraName.isEmpty ? '' : ' $extraName'}';

  /// Sin comisión (con plan) solo se dice cuánto queda si hay cupón o
  /// adicional; si no, no hay línea.
  String? commissionLine(Object? currency) {
    final left = 'Te quedan ${driverMoney(net, currency)}';
    if (commission > 0) {
      return 'Comisión ${driverMoney(commission, currency)} · $left';
    }
    return coupon > 0 || extra > 0 ? left : null;
  }
}

/// «Comisión Bs X · Te quedan Bs Y» de un viaje ofertado, sobre el monto que
/// se ofrece. Solo sin plan; precio fijo usa los montos del servidor, y los
/// envíos, pedidos y «Pedir sin destino» no llevan esta línea.
String? driverOfferCommissionLine(
  DriverWorkModes modes,
  Map<String, dynamic> ride,
  num? amount,
) {
  final mode = ride['pricing_mode']?.toString();
  if (!modes.enabled ||
      modes.canChoose ||
      modes.percent <= 0 ||
      amount == null ||
      amount <= 0 ||
      mode == 'fixed' ||
      mode == 'agreed' ||
      ride['service_mode'] == 'parcel' ||
      ride['_express_delivery'] == true ||
      ride['marketplace_order_id'] != null) {
    return null;
  }
  final currency = ride['currency'] ?? modes.currency;
  double rounded(num value) => double.parse(
    value.toStringAsFixed('$currency'.toUpperCase() == 'CLP' ? 0 : 2),
  );
  final commission = rounded(amount * modes.percent / 100);
  return 'Comisión ${driverMoney(commission, currency)} · '
      'Te quedan ${driverMoney(rounded(amount - commission), currency)}';
}

/// null si no se pudo consultar. Con el interruptor apagado no se llama a
/// ninguna función nueva: solo se lee la configuración de la app.
Future<DriverWorkModes?> loadDriverWorkModes(ExpressService service) async {
  try {
    final settings = await service.appSettings();
    if (settings[driverWorkModesKey] != true) return DriverWorkModes.off;
    return DriverWorkModes.parse(await service.myDriverWorkModes());
  } catch (_) {
    return null;
  }
}

/// Estado de «Qué viajes recibo» mientras una pantalla lo necesita.
class DriverWorkModesController extends ChangeNotifier {
  final ExpressService service;
  DriverWorkModesController(this.service) {
    driverWorkModesRevision.addListener(_onRevision);
  }

  DriverWorkModes data = DriverWorkModes.off;
  bool loaded = false;
  bool failed = false;
  bool _loading = false;
  bool _again = false;
  bool _disposed = false;
  final Map<String, DriverRideMoney> _money = {};
  final Set<String> _asked = {};
  final Set<String> _wanted = {};

  void _onRevision() => unawaited(refresh());

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> refresh() async {
    if (_disposed) return;
    if (_loading) {
      _again = true;
      return;
    }
    _loading = true;
    try {
      do {
        _again = false;
        await _load();
      } while (_again && !_disposed);
    } finally {
      _loading = false;
    }
    await _fetchMoney();
  }

  Future<void> _load() async {
    final found = await loadDriverWorkModes(service);
    if (_disposed) return;
    failed = found == null;
    // Sin red se conserva lo último que se supo.
    if (found == null) {
      _changed();
      return;
    }
    apply(found);
  }

  void apply(DriverWorkModes next) {
    if (_disposed) return;
    final before = data;
    data = next;
    loaded = true;
    // Si cambia lo que se cobra, los montos se vuelven a consultar.
    if (before.fixed != next.fixed ||
        before.percent != next.percent ||
        before.canChoose != next.canChoose ||
        before.enabled != next.enabled ||
        before.balance != next.balance) {
      _asked.clear();
    }
    _changed();
  }

  Future<void> save(bool offered, bool fixed) async {
    final saved = DriverWorkModes.parse(
      await service.setMyDriverWorkModes(offered, fixed),
    );
    apply(saved);
    driverWorkModesRevision.value++;
  }

  /// Pide los montos de las solicitudes de precio fijo, sin frenar su aviso.
  /// Los pedidos de locales no tienen comisión.
  Future<void> ensureRides(Iterable<Map<String, dynamic>> rides) async {
    for (final ride in rides) {
      final id = ride['id']?.toString();
      if (id != null &&
          ride['pricing_mode'] == 'fixed' &&
          ride['_express_delivery'] != true &&
          ride['marketplace_order_id'] == null) {
        _wanted.add(id);
      }
    }
    await _fetchMoney();
  }

  Future<void> _fetchMoney() async {
    if (_disposed || !data.enabled || !data.fixed) return;
    final ids = [
      for (final id in _wanted)
        if (!_asked.contains(id)) id,
    ];
    if (ids.isEmpty) return;
    final batch = ids.length > 50 ? ids.sublist(ids.length - 50) : ids;
    _asked.addAll(batch);
    try {
      final rows = await service.myDriverRideMoney(batch);
      for (final id in batch) {
        final money = DriverRideMoney.parse(rows[id]);
        if (money == null) {
          _money.remove(id);
        } else {
          _money[id] = money;
        }
      }
      _changed();
    } catch (_) {
      _asked.removeAll(batch);
    }
  }

  /// null: no se muestra comisión.
  DriverRideMoney? moneyFor(Map<String, dynamic> ride) =>
      data.enabled && data.fixed ? _money[ride['id']?.toString()] : null;

  @override
  void dispose() {
    _disposed = true;
    driverWorkModesRevision.removeListener(_onRevision);
    super.dispose();
  }
}

/// Cuentas de Prueba: el saldo entra al momento y no se cobra nada.
Future<void> simulateDriverTopup(
  BuildContext context,
  ExpressService service,
  num amount,
) async {
  final messenger = ScaffoldMessenger.of(context);
  await service.simulateDriverTopup(amount);
  driverWorkModesRevision.value++;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text('Recarga simulada en Prueba; no hubo cobro real.'),
      ),
    );
}

/// Recarga de siempre: pide el monto y abre el pago.
Future<void> openDriverRecharge(
  BuildContext context,
  ExpressService service, {
  required String currency,
}) async {
  final amount = await showDriverSheet<num>(
    context,
    builder: (_) => [DriverTopupForm(currency: currency)],
  );
  if (amount == null || !context.mounted) return;
  try {
    if (service.runtimeChannel != 'production') {
      await simulateDriverTopup(context, service, amount);
      return;
    }
    // Si había una recarga sin pagar, el servidor la reemplaza por esta.
    final checkout = await service.createDriverWalletGateway(amount);
    if (!context.mounted) return;
    await showDriverSheet<void>(
      context,
      dismissible: false,
      builder: (_) => [
        DriverWalletGatewayDialog(
          service: service,
          checkout: checkout,
          sheet: true,
          onApproved: () async => driverWorkModesRevision.value++,
        ),
      ],
    );
    driverWorkModesRevision.value++;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(friendlyActionError('No se pudo iniciar el pago', e)),
        ),
      );
    }
  }
}

/// Etiqueta del inicio con lo que recibe el conductor; al tocarla se cambia.
class DriverWorkModesPill extends StatelessWidget {
  final DriverWorkModes modes;
  final VoidCallback onTap;
  const DriverWorkModesPill({
    super.key,
    required this.modes,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ink = PassengerPalette.text(context);
    return DriverFloatPill(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.swap_vert_rounded,
            size: 18,
            color: PassengerPalette.accent(context),
          ),
          const SizedBox(width: 5),
          Text(
            modes.label,
            style: TextStyle(
              color: ink,
              fontSize: 14,
              fontWeight: FontWeight.w900,
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 20, color: ink),
        ],
      ),
    );
  }
}

/// Aviso del inicio: cerca del límite (13d) o viajes en pausa (13e).
class DriverWorkModesNotice extends StatelessWidget {
  final DriverWorkModes modes;
  final VoidCallback onRecharge;
  const DriverWorkModesNotice({
    super.key,
    required this.modes,
    required this.onRecharge,
  });

  static bool visible(DriverWorkModes modes) =>
      modes.paused || modes.lowBalanceNow;

  @override
  Widget build(BuildContext context) {
    if (!visible(modes)) return const SizedBox.shrink();
    final paused = modes.paused;
    final wait = driverToneColors(context, DriverTone.wait);
    final background = paused ? wait.$1 : PassengerPalette.surface(context);
    final ink = paused ? wait.$2 : PassengerPalette.text(context);
    final icon = Icon(
      paused
          ? Icons.pause_circle_filled_rounded
          : Icons.account_balance_wallet_rounded,
      color: paused ? ink : PassengerPalette.accent(context),
    );
    final texts = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          paused
              ? 'Viajes en pausa'
              : 'Debes ${driverMoney(-modes.balance, modes.currency)} '
                    'de comisiones',
          style: TextStyle(
            color: ink,
            fontSize: 14.5,
            height: 1.3,
            fontWeight: FontWeight.w900,
          ),
        ),
        Text(
          paused
              ? 'Recarga o compra un plan'
              : 'Al llegar a '
                    '${driverMoney(modes.debtLimit, modes.currency)} se pausa',
          style: TextStyle(color: ink, fontSize: 13),
        ),
      ],
    );
    final button = FilledButton(
      onPressed: onRecharge,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        backgroundColor: PassengerPalette.blue,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
      ),
      child: const Text(
        'Recargar',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x29000000),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          child: LayoutBuilder(
            builder: (context, box) {
              // Con letra grande en un teléfono angosto el botón va debajo.
              final narrow =
                  box.maxWidth / MediaQuery.textScalerOf(context).scale(1) <
                  240;
              return Row(
                children: [
                  icon,
                  const SizedBox(width: 11),
                  Expanded(
                    child: narrow
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              texts,
                              const SizedBox(height: 8),
                              button,
                            ],
                          )
                        : texts,
                  ),
                  if (!narrow) ...[const SizedBox(width: 8), button],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Encabezado de una tarjeta: nombre, qué significa y su interruptor.
class _ModeHeader extends StatelessWidget {
  final String title;
  final String text;
  final bool value;
  final VoidCallback? onTap;
  const _ModeHeader({
    super.key,
    required this.title,
    required this.text,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    toggled: value,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: PassengerPalette.text(context),
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    text,
                    style: TextStyle(
                      color: PassengerPalette.muted(context),
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            ExcludeSemantics(
              child: Switch(
                value: value,
                activeThumbColor: Colors.white,
                activeTrackColor: PassengerPalette.blue,
                onChanged: onTap == null ? null : (_) => onTap!(),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Perfil › Dinero › «Qué viajes recibo» (13b, 13c, 13d y 13e).
class DriverWorkModesPage extends StatefulWidget {
  final ExpressService service;
  final WidgetBuilder? plansPage;
  const DriverWorkModesPage({super.key, required this.service, this.plansPage});

  @override
  State<DriverWorkModesPage> createState() => _DriverWorkModesPageState();
}

class _DriverWorkModesPageState extends State<DriverWorkModesPage>
    with WidgetsBindingObserver {
  late final DriverWorkModesController _modes = DriverWorkModesController(
    widget.service,
  );
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_modes.refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_modes.refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _modes.dispose();
    super.dispose();
  }

  void _say(String text, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(text), action: action, persist: false),
      );
  }

  /// Con plan: cada interruptor se apaga o enciende; queda al menos uno.
  /// Sin plan no se elige: se explica.
  Future<void> _toggleOffered() async {
    if (_saving) return;
    final data = _modes.data;
    if (!data.canChoose) return _withoutPlan();
    if (data.offered && !data.fixed) return _say('Elige al menos uno');
    await _save(!data.offered, data.fixed);
  }

  Future<void> _toggleFixed() async {
    if (_saving) return;
    final data = _modes.data;
    if (!data.canChoose) return _withoutPlan();
    if (data.fixed && !data.offered) return _say('Elige al menos uno');
    await _save(data.offered, !data.fixed);
  }

  /// Nunca solo un «no puedes»: en pausa abre la recarga; si no, ofrece planes.
  Future<void> _withoutPlan() async {
    if (_modes.data.paused) return _recharge();
    _say(
      'Sin plan recibes todos los viajes. Con un plan eliges y no pagas comisión.',
      action: SnackBarAction(label: 'Ver planes', onPressed: _plans),
    );
  }

  Future<void> _save(bool offered, bool fixed) async {
    setState(() => _saving = true);
    try {
      await _modes.save(offered, fixed);
    } catch (e) {
      if (mounted) _say(friendlyActionError('No se pudo guardar', e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _recharge() async {
    await openDriverRecharge(
      context,
      widget.service,
      currency: _modes.data.currency,
    );
    await _modes.refresh();
  }

  Future<void> _plans() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: widget.plansPage ?? (_) => const DriverSubscriptionPage(),
      ),
    );
    if (mounted) await _modes.refresh();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _modes,
    builder: (context, _) {
      final data = _modes.data;
      return DriverPage(
        title: 'Qué viajes recibo',
        tabBar: false,
        onRefresh: _modes.refresh,
        body: !_modes.loaded && !_modes.failed
            ? const ExpressSkeleton(ExpressSkeletonKind.wallet)
            : null,
        children: [
          if (_modes.failed && !data.enabled)
            DriverBanner(
              tone: DriverTone.bad,
              icon: Icons.cloud_off_rounded,
              title: 'No se pudo cargar',
              text: 'Revisa tu conexión e inténtalo de nuevo.',
              action: 'Reintentar',
              onAction: () => unawaited(_modes.refresh()),
            ),
          if (data.enabled) ..._content(data),
        ],
      );
    },
  );

  List<Widget> _content(DriverWorkModes data) {
    final until = data.planUntil;
    final debt = data.balance < 0;
    final limit = driverMoney(data.debtLimit, data.currency);
    // En una ciudad sin plan obligatorio no se nombra un plan que no tiene.
    final hasPlan = data.planRequired || until != null;
    String two(int v) => v.toString().padLeft(2, '0');
    final balanceRow = DriverRow(
      key: const ValueKey('work-mode-balance'),
      icon: data.paused
          ? Icons.pause_circle_filled_rounded
          : Icons.account_balance_wallet_rounded,
      tone: data.paused ? DriverTone.wait : DriverTone.blue,
      title: debt
          ? 'Debes ${driverMoney(-data.balance, data.currency)}'
          : 'Saldo ${driverMoney(data.balance, data.currency)}',
      // En pausa lo dice esta misma fila, sin otro aviso aparte.
      subtitle: data.canChoose
          ? null
          : data.paused
          ? 'En pausa hasta que recargues'
          : 'Puedes deber hasta $limit',
      chip: 'Recargar',
      chipTone: DriverTone.blue,
      onTap: () => unawaited(_recharge()),
    );
    final offered = DriverSheetCard(
      children: [
        _ModeHeader(
          key: const ValueKey('work-mode-offered'),
          title: 'Ofertado',
          text: data.canChoose
              ? '${hasPlan ? 'Con tu plan' : 'Sin comisión'}. Sin beneficios.'
              : 'Pagas ${driverPercent(data.percent)} % por viaje. '
                    'Sin cupones ni adicionales.',
          value: data.offeredOn,
          onTap: _saving ? null : () => unawaited(_toggleOffered()),
        ),
        if (!data.canChoose)
          DriverRow(
            icon: Icons.workspace_premium_rounded,
            tone: DriverTone.wait,
            title: 'Sin plan vigente',
            chip: 'Ver planes',
            chipTone: DriverTone.blue,
            onTap: _plans,
          )
        // Sin plan obligatorio en la ciudad no hay plan que mostrar.
        else if (hasPlan)
          DriverRow(
            icon: Icons.workspace_premium_rounded,
            tone: DriverTone.ok,
            title: 'Plan activo',
            subtitle: until == null
                ? null
                : 'Hasta el ${two(until.day)}/${two(until.month)}',
            chevron: true,
            onTap: _plans,
          ),
      ],
    );
    final fixed = DriverSheetCard(
      children: [
        _ModeHeader(
          key: const ValueKey('work-mode-fixed'),
          title: 'Precio fijo',
          text: data.canChoose
              ? 'Sin comisión${hasPlan ? ' con tu plan' : ''}. '
                    'Con cupones y adicionales.'
              : 'Pagas ${driverPercent(data.percent)} % por viaje. '
                    'Con cupones y adicionales.',
          value: data.fixedOn,
          onTap: _saving ? null : () => unawaited(_toggleFixed()),
        ),
        // Con plan el saldo solo importa si quedó una deuda.
        if (!data.canChoose || debt) balanceRow,
      ],
    );
    if (data.canChoose) return [offered, fixed];
    return [fixed, offered];
  }
}
