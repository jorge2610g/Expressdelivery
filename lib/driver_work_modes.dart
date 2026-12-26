import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

// «Ofertado y precio fijo»: el conductor elige qué viajes recibe
// (docs/maquetas/flujo-conductor, pantalla 13). Con el interruptor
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
  final bool offered;
  final bool fixed;
  final double percent;
  final double minBalance;
  final double lowBalance;
  final String currency;
  final double balance;

  /// 'off', 'ok', 'low' o 'paused'.
  final String fixedState;
  final bool planRequired;
  final bool planOk;
  final DateTime? planUntil;

  /// null, 'plan', 'saldo' o 'ambos'.
  final String? block;

  const DriverWorkModes({
    required this.enabled,
    this.offered = true,
    this.fixed = false,
    this.percent = 0,
    this.minBalance = 0,
    this.lowBalance = 0,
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
      percent: _number(raw['percent']),
      minBalance: _number(raw['min_balance']),
      lowBalance: _number(raw['low_balance']),
      currency: '${raw['currency'] ?? 'BOB'}',
      balance: _number(raw['balance']),
      fixedState: '${raw['fixed_state'] ?? 'off'}',
      planRequired: raw['plan_required'] == true,
      planOk: raw['plan_ok'] != false,
      planUntil: DateTime.tryParse('${raw['plan_until']}')?.toLocal(),
      block: raw['block']?.toString(),
    );
  }

  bool get paused => enabled && fixed && fixedState == 'paused';
  bool get lowBalanceNow => enabled && fixed && fixedState == 'low';

  /// Retos y adicionales solo valen en precio fijo.
  bool get showsBenefits => !enabled || fixed;

  /// Lo elegido y pagado: sin plan o sin saldo el interruptor sale apagado
  /// (propietario, 2026-12-26). La elección se conserva y vuelve al pagar.
  bool get offeredOn => offered && (!planRequired || planOk);
  bool get fixedOn => fixed && !paused;

  /// «Ofertado», «Precio fijo» u «Ofertado y precio fijo», según lo que recibe.
  String get label => offeredOn && fixedOn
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

  String commissionLine(Object? currency) =>
      'Comisión ${driverMoney(commission, currency)} · '
      'Te quedan ${driverMoney(net, currency)}';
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

// La recarga pedida para empezar: al entrar, precio fijo se enciende solo.
String _pendingKey(ExpressService service) =>
    'driver_fixed_pending_${service.userId}';
const _pendingLife = Duration(hours: 24);

Future<void> setDriverFixedPending(ExpressService service, bool value) async {
  final preferences = await SharedPreferences.getInstance();
  if (value) {
    await preferences.setInt(
      _pendingKey(service),
      DateTime.now().millisecondsSinceEpoch,
    );
  } else {
    await preferences.remove(_pendingKey(service));
  }
}

Future<bool> _driverFixedPending(ExpressService service) async {
  final preferences = await SharedPreferences.getInstance();
  final since = preferences.getInt(_pendingKey(service));
  return since != null &&
      DateTime.now().millisecondsSinceEpoch - since <
          _pendingLife.inMilliseconds;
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
    var next = found;
    if (next.enabled && !next.fixed && next.balance >= next.minBalance) {
      try {
        if (await _driverFixedPending(service)) {
          final saved = DriverWorkModes.parse(
            await service.setMyDriverWorkModes(next.offered, true),
          );
          await setDriverFixedPending(service, false);
          next = saved;
          driverWorkModesRevision.value++;
        }
      } catch (_) {
        // Se vuelve a intentar en la próxima actualización.
      }
    }
    apply(next);
  }

  void apply(DriverWorkModes next) {
    if (_disposed) return;
    final before = data;
    data = next;
    loaded = true;
    // Si cambia lo que se cobra, los montos se vuelven a consultar.
    if (before.fixed != next.fixed ||
        before.percent != next.percent ||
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

/// Recarga de siempre. Con [amount] va directo al pago; sin él pide el monto.
/// Devuelve false si no se llegó a abrir el pago.
Future<bool> openDriverRecharge(
  BuildContext context,
  ExpressService service, {
  required String currency,
  num? amount,
}) async {
  amount ??= await showDriverSheet<num>(
    context,
    builder: (_) => [DriverTopupForm(currency: currency)],
  );
  if (amount == null || !context.mounted) return false;
  try {
    if (service.runtimeChannel != 'production') {
      await simulateDriverTopup(context, service, amount);
      return true;
    }
    final pending = await service.pendingDriverWalletGateway();
    final checkout = pending != null && pending['purpose'] == 'wallet_topup'
        ? pending
        : await service.createDriverWalletGateway(amount);
    if (!context.mounted) return false;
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
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(friendlyActionError('No se pudo iniciar el pago', e)),
        ),
      );
    }
    return false;
  }
}

/// Montos sugeridos para empezar: el mínimo, el doble y el cuádruple.
List<num> driverStartAmounts(double minBalance) {
  final base = minBalance < 1 ? 1.0 : minBalance;
  return {
    for (final times in const [1, 2, 4])
      if (base * times <= 5000)
        base * times == (base * times).roundToDouble()
            ? (base * times).round()
            : base * times,
  }.toList();
}

/// Hoja «Recarga para empezar» (13c). Devuelve el monto elegido.
Future<num?> showDriverStartRecharge(
  BuildContext context,
  DriverWorkModes modes,
) {
  final amounts = driverStartAmounts(modes.minBalance);
  if (amounts.isEmpty) return Future.value(5000);
  var selected = amounts.last;
  return showDriverSheet<num>(
    context,
    builder: (context) => [
      const DriverSheetTitle('Recarga para empezar'),
      DriverText(
        'Mínimo ${driverMoney(modes.minBalance, modes.currency)}. De tu '
        'saldo sale el ${driverPercent(modes.percent)} % de cada viaje.',
      ),
      const SizedBox(height: 12),
      StatefulBuilder(
        builder: (context, setLocal) => DriverSegments<num>(
          options: [
            for (final a in amounts) (a, driverMoney(a, modes.currency)),
          ],
          value: selected,
          onChanged: (a) => setLocal(() => selected = a),
        ),
      ),
      const SizedBox(height: 14),
      DriverSheetButton(
        label: 'Recargar',
        onPressed: () => Navigator.pop(context, selected),
      ),
      const SizedBox(height: 8),
      DriverSheetButton(
        label: 'Ahora no',
        outlined: true,
        onPressed: () => Navigator.pop(context),
      ),
    ],
  );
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

/// Aviso del inicio: saldo bajo (13d) o precio fijo en pausa (13e).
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
          child: Row(
            children: [
              Icon(
                paused
                    ? Icons.pause_circle_filled_rounded
                    : Icons.account_balance_wallet_rounded,
                color: paused ? ink : PassengerPalette.accent(context),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      paused
                          ? 'Precio fijo en pausa'
                          : 'Te quedan '
                                '${driverMoney(modes.balance, modes.currency)} '
                                'para comisiones',
                      style: TextStyle(
                        color: ink,
                        fontSize: 14.5,
                        height: 1.3,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (paused)
                      Text(
                        'Recarga '
                        '${driverMoney(modes.minBalance, modes.currency)} o más',
                        style: TextStyle(color: ink, fontSize: 13),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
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
              ),
            ],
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

/// Perfil › Dinero › «Qué viajes recibo» (13b, 13e y 13f).
class DriverWorkModesPage extends StatefulWidget {
  final ExpressService service;
  final WidgetBuilder? plansPage;
  const DriverWorkModesPage({
    super.key,
    required this.service,
    this.plansPage,
  });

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

  void _say(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _toggleOffered() async {
    if (_saving) return;
    final data = _modes.data;
    if (data.offeredOn) {
      if (!data.fixedOn) {
        _say('Elige al menos uno');
        return;
      }
      await _save(false, true);
      return;
    }
    // Se guarda la elección: en cuanto tenga plan sale encendido.
    if (!data.offered && !await _save(true, data.fixed)) return;
    if (data.planRequired && !data.planOk && mounted) await _plans();
  }

  Future<void> _toggleFixed() async {
    if (_saving) return;
    final data = _modes.data;
    if (data.fixedOn) {
      if (!data.offeredOn) {
        _say('Elige al menos uno');
        return;
      }
      await _save(true, false);
      return;
    }
    if (data.balance >= data.minBalance) {
      await _save(data.offered, true);
      return;
    }
    setState(() => _saving = true);
    try {
      final amount = await showDriverStartRecharge(context, data);
      if (amount == null || !mounted) return;
      await _recharge(amount: amount, start: !data.fixed);
    } catch (e) {
      if (mounted) _say(friendlyActionError('No se pudo guardar', e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _save(bool offered, bool fixed) async {
    setState(() => _saving = true);
    try {
      await setDriverFixedPending(widget.service, false);
      await _modes.save(offered, fixed);
      return true;
    } catch (e) {
      if (mounted) _say(friendlyActionError('No se pudo guardar', e));
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _recharge({num? amount, bool start = false}) async {
    if (start) await setDriverFixedPending(widget.service, true);
    if (!mounted) return;
    final opened = await openDriverRecharge(
      context,
      widget.service,
      currency: _modes.data.currency,
      amount: amount,
    );
    if (start && !opened) {
      await setDriverFixedPending(widget.service, false);
    }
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
    final active = data.planRequired ? data.planOk : until != null;
    String two(int v) => v.toString().padLeft(2, '0');
    final money = driverMoney(data.balance, data.currency);
    return [
      DriverSheetCard(
        children: [
          _ModeHeader(
            key: const ValueKey('work-mode-offered'),
            title: 'Ofertado',
            text: 'Pagas tu plan. Sin beneficios.',
            value: data.offeredOn,
            onTap: _saving ? null : () => unawaited(_toggleOffered()),
          ),
          // Sin plan obligatorio en la ciudad, no se pide.
          if (active || data.planRequired)
            DriverRow(
              icon: Icons.workspace_premium_rounded,
              tone: active ? DriverTone.ok : DriverTone.wait,
              title: active ? 'Plan activo' : 'Sin plan vigente',
              subtitle: active && until != null
                  ? 'Hasta el ${two(until.day)}/${two(until.month)}'
                  : null,
              chevron: true,
              onTap: _plans,
            ),
        ],
      ),
      if (data.offered && data.planRequired && !data.planOk)
        DriverBanner(
          tone: DriverTone.wait,
          icon: Icons.info_rounded,
          title: 'Elige un plan para recibir ofertados',
          action: 'Ver planes',
          onAction: _plans,
          // El servidor exige al menos uno elegido.
          secondary: data.fixed ? 'Apagar ofertado' : null,
          onSecondary: _saving ? null : () => unawaited(_save(false, true)),
        ),
      DriverSheetCard(
        children: [
          _ModeHeader(
            key: const ValueKey('work-mode-fixed'),
            title: 'Precio fijo',
            text:
                'Pagas ${driverPercent(data.percent)} % por viaje, de tu '
                'saldo. Con cupones y adicionales.',
            value: data.fixedOn,
            onTap: _saving ? null : () => unawaited(_toggleFixed()),
          ),
          DriverRow(
            key: const ValueKey('work-mode-balance'),
            icon: Icons.account_balance_wallet_rounded,
            title: 'Saldo $money',
            chip: 'Recargar',
            chipTone: DriverTone.blue,
            onTap: () => unawaited(_recharge()),
          ),
        ],
      ),
      if (data.paused)
        DriverBanner(
          tone: DriverTone.wait,
          icon: Icons.pause_circle_filled_rounded,
          title: 'Precio fijo en pausa',
          text: 'Recarga ${driverMoney(data.minBalance, data.currency)} o más',
          secondary: data.offered ? 'Apagar precio fijo' : null,
          onSecondary: _saving ? null : () => unawaited(_save(true, false)),
        ),
    ];
  }
}
