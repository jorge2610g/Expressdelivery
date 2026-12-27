import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'core/runtime_channel.dart';
import 'design/express_tokens.dart';
import 'money_format.dart';
import 'restaurant_alarm_player.dart';
import 'restaurant_receipt.dart';
import 'restaurant_ui.dart';
import 'services/express_service.dart';

/// Sonidos para elegir: archivo `assets/sounds/pedido_<clave>.mp3`, nombre y descripción.
const restaurantAlarmSounds = <(String, String, String)>[
  ('campanas', 'Campanas', 'Campanas claras que suben y responden.'),
  ('marimba', 'Marimba', 'Melodía alegre y con ritmo.'),
  ('tienda', 'Timbre de tienda', '«Din-don» de puerta, tres veces.'),
  ('mostrador', 'Campanilla de mostrador', 'Toques de campanilla de recepción.'),
  ('caja', 'Caja registradora', 'Caja que se abre y campana de venta.'),
  ('melodia', 'Melodía', 'Frase de llegada con acorde final.'),
];

/// ¿El local todavía no aceptó este pedido? Solo cuenta lo que ya puede atender: efectivo,
/// pagado, o una transferencia que espera sus datos. Lo de hace más de 3 horas no suena.
bool restaurantOrderNeedsAccept(Map<String, dynamic> o, {DateTime? now}) {
  // Un servidor anterior no manda la fecha de aceptación: sin ella no hay alarma.
  if (!o.containsKey('accepted_at') || o['accepted_at'] != null) return false;
  final created = DateTime.tryParse(o['created_at']?.toString() ?? '');
  if (created == null || (now ?? DateTime.now()).difference(created).inHours >= 3) return false;
  final method = o['payment_method']?.toString();
  final paid = o['payment_status']?.toString() == 'paid';
  return switch (o['status']?.toString()) {
    'awaiting_merchant' => true,
    'pending' => method == 'cash' || paid,
    'confirmed' => method != 'transfer',
    // Asignación automática: ya se prepara, falta que alguien confirme que lo vio.
    'preparing' || 'ready' || 'searching_driver' || 'driver_assigned' => method != 'transfer',
    _ => false,
  };
}

/// Pantalla «¡Pedido nuevo!»: tapa todo hasta aceptar el pedido o silenciarlo un minuto.
class RestaurantAlarmView extends StatelessWidget {
  const RestaurantAlarmView({
    super.key,
    required this.order,
    required this.code,
    required this.waiting,
    required this.currency,
    this.items = const [],
    this.busy = false,
    required this.onAccept,
    required this.onView,
    required this.onReject,
  });

  final Map<String, dynamic> order;
  final String code;
  final int waiting;
  final String currency;
  final List<Map<String, dynamic>> items;
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onView;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final status = order['status']?.toString();
    final transfer = status == 'awaiting_merchant';
    final started = !const {'pending', 'confirmed', 'awaiting_merchant'}.contains(status);
    final paid = order['payment_status']?.toString() == 'paid';
    final customer = order['customer_name']?.toString().trim() ?? '';
    return _Pulse(
      builder: (context, bell) => SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 480),
              padding: const EdgeInsets.all(22),
              decoration:
                  BoxDecoration(color: ExpressColors.surface, borderRadius: BorderRadius.circular(18)),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                bell(Container(
                  width: 72,
                  height: 72,
                  decoration: const BoxDecoration(color: Color(0xFFFFF1C2), shape: BoxShape.circle),
                  child: const Icon(Icons.notifications_active_rounded, size: 42, color: RUi.amber),
                )),
                const SizedBox(height: 10),
                const Text('¡Pedido nuevo!',
                    style: TextStyle(fontSize: 26, height: 1.15, fontWeight: FontWeight.w900, color: ExpressColors.text)),
                if (waiting > 1) ...[
                  const SizedBox(height: 6),
                  RChip('$waiting pedidos esperando', color: RUi.red),
                ],
                const SizedBox(height: 6),
                Text(customer.isEmpty ? '#$code' : '#$code · $customer',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: ExpressColors.textMuted)),
                Text(expressMoney(num.tryParse('${order['total_amount']}') ?? 0, currency),
                    style: const TextStyle(
                        fontSize: 34, height: 1.2, fontWeight: FontWeight.w900, color: ExpressColors.text)),
                const SizedBox(height: 4),
                RChip(
                    '${receiptPaymentLabel(order['payment_method']?.toString())} · ${paid ? 'Pagado' : 'Pendiente'}',
                    color: paid ? RUi.green : ExpressColors.textSoft),
                if (items.isNotEmpty)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 14),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration:
                        BoxDecoration(color: ExpressColors.ground, borderRadius: BorderRadius.circular(12)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (final i in items)
                        Text.rich(TextSpan(
                          text: '${i['quantity'] ?? 1}× ${i['product_name'] ?? 'Producto'}',
                          style: const TextStyle(fontWeight: FontWeight.w800, color: ExpressColors.text),
                          children: [
                            if ((i['customer_note']?.toString().trim() ?? '').isNotEmpty)
                              TextSpan(
                                  text: ' «${i['customer_note'].toString().trim()}»',
                                  style: const TextStyle(color: RUi.amber)),
                          ],
                        )),
                    ]),
                  ),
                const SizedBox(height: 14),
                ValueListenableBuilder<bool>(
                  valueListenable: restaurantAlarmBlocked,
                  builder: (_, blocked, __) => blocked
                      ? const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: Text('El navegador tiene el sonido bloqueado: toca la pantalla para que suene.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontWeight: FontWeight.w700, color: RUi.red)),
                        )
                      : const SizedBox.shrink(),
                ),
                if (started)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text('Asignación automática: ya pasó a Preparando.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF166534))),
                  ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const ValueKey('alarm-accept'),
                    style: FilledButton.styleFrom(
                      backgroundColor: RUi.green,
                      minimumSize: const Size.fromHeight(52),
                      textStyle: TextStyle(
                          fontFamily: ExpressType.family, fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    onPressed: busy ? null : onAccept,
                    icon: const Icon(Icons.check_rounded),
                    label: Text(transfer ? 'Aceptar y enviar mis datos' : 'Aceptar pedido'),
                  ),
                ),
                const SizedBox(height: 6),
                TextButton(
                    onPressed: busy ? null : onView,
                    child: const Text('Ver pedido (silencia 1 minuto)')),
                TextButton(
                    style: TextButton.styleFrom(foregroundColor: RUi.red),
                    onPressed: busy ? null : onReject,
                    child: const Text('No puedo atenderlo')),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fondo que late y campana que se balancea. Con las animaciones apagadas en el
/// equipo queda fijo.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.builder});
  final Widget Function(BuildContext context, Widget Function(Widget) bell) builder;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final _beat = AnimationController(vsync: this, duration: const Duration(seconds: 1));
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (_still) {
      _beat.stop();
    } else if (!_beat.isAnimating) {
      _beat.repeat();
    }
  }

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  /// Ida y vuelta de 0 a 1 en cada segundo.
  double get _wave => Curves.ease.transform(1 - (2 * _beat.value - 1).abs());

  @override
  Widget build(BuildContext context) {
    Widget bell(Widget child) => _still
        ? child
        : AnimatedBuilder(
            animation: _beat,
            child: child,
            builder: (_, child) =>
                Transform.rotate(angle: (2 * _wave - 1) * 14 * 3.14159265 / 180, child: child),
          );
    final body = widget.builder(context, bell);
    return AnimatedBuilder(
      animation: _beat,
      child: body,
      builder: (_, child) => Material(
        color: _still
            ? const Color(0xCC991B1B)
            : Color.lerp(const Color(0xB8B45309), const Color(0xDBB91C1C), _wave),
        child: child,
      ),
    );
  }
}

/// Opción con círculo de selección, usada en el sonido y en el motivo.
class _Option extends StatelessWidget {
  const _Option(
      {required this.label, this.sub, required this.selected, required this.onTap, this.trailing, this.reason = false});
  final String label;
  final String? sub;
  final bool selected;
  final VoidCallback onTap;
  final Widget? trailing;

  /// Fila de motivo de cancelación: algo más baja y con radio 12.
  final bool reason;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: reason ? 7 : 8),
        child: Material(
          color: selected ? ExpressColors.blueInk : ExpressColors.surface,
          shape: RoundedRectangleBorder(
            side: BorderSide(
                color: selected ? ExpressColors.blue : ExpressColors.border, width: selected ? 2 : 1),
            borderRadius: BorderRadius.circular(reason ? 12 : 14),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: reason
                    ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
                    : const EdgeInsets.fromLTRB(14, 6, 8, 6),
                child: Row(children: [
                  Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                      size: reason ? 21 : 22, color: selected ? ExpressColors.blue : ExpressColors.textMuted),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(label,
                          style: const TextStyle(fontWeight: FontWeight.w800, color: ExpressColors.text)),
                      if (sub != null)
                        Text(sub!, style: const TextStyle(fontSize: 13, color: ExpressColors.textMuted)),
                    ]),
                  ),
                  if (trailing != null) trailing!,
                ]),
              ),
            ),
          ),
        ),
      );
}

/// Ventana «Sonido de pedidos». Lo elegido se avisa al momento con [onChanged].
Future<void> showRestaurantSoundDialog(
  BuildContext context, {
  required bool on,
  required String sound,
  required void Function(bool on, String sound) onChanged,
}) async {
  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, set) {
        void change(bool o, String s) {
          set(() {
            on = o;
            sound = s;
          });
          onChanged(o, s);
        }

        return AlertDialog(
          constraints: const BoxConstraints(minWidth: 280, maxWidth: 520),
          titlePadding: const EdgeInsets.fromLTRB(22, 14, 14, 6),
          contentPadding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          title: Row(children: [
            const Expanded(child: Text('Sonido de pedidos')),
            IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded)),
          ]),
          content: SizedBox(
            width: 476,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  const Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Sonar cuando llega un pedido', style: TextStyle(fontWeight: FontWeight.w700)),
                      Text('Suena fuerte y sin parar hasta que lo aceptes.',
                          style: TextStyle(fontSize: 13, color: ExpressColors.textMuted)),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  RSwitch(
                    value: on,
                    onChanged: (v) {
                      if (!v) restaurantAlarmStop();
                      change(v, sound);
                    },
                  ),
                ]),
                const SizedBox(height: 14),
                for (final (key, name, hint) in restaurantAlarmSounds)
                  _Option(
                    label: name,
                    sub: hint,
                    selected: sound == key,
                    onTap: () {
                      restaurantAlarmPlay(key);
                      change(on, key);
                    },
                    trailing: OutlinedButton.icon(
                      onPressed: () => restaurantAlarmPlay(key),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Oír'),
                    ),
                  ),
                const Text(
                    'Sube al máximo el volumen del equipo o del parlante. Se guarda en este equipo.',
                    style: TextStyle(fontSize: 13, color: ExpressColors.textMuted)),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
          ],
        );
      },
    ),
  );
  restaurantAlarmStop();
}

const restaurantCancelReasons = [
  'Producto no disponible',
  'Estamos cerrados en este momento',
  'Muchos pedidos, no alcanzamos',
  'No logramos contactar al cliente',
  'El cliente pidió cancelar',
  'Otro motivo',
];

/// Qué hacer con el dinero de un pedido pagado que se cancela.
String restaurantRefundText(Map<String, dynamic> order) => order['collector'] == 'merchant'
    ? 'El dinero está en tu cuenta: tienes que devolvérselo.'
    : 'Lo cobró Express: escribe a Soporte para la devolución.';

/// Ventana «Cancelar pedido»: pide el motivo y cancela. Verdadero si quedó cancelado.
Future<bool> cancelRestaurantOrder(
  BuildContext context, {
  required ExpressService service,
  required Map<String, dynamic> order,
  required String code,
  required String customer,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) =>
          RestaurantCancelDialog(service: service, order: order, code: code, customer: customer),
    ) ??
    false;

class RestaurantCancelDialog extends StatefulWidget {
  const RestaurantCancelDialog({
    super.key,
    required this.service,
    required this.order,
    required this.code,
    required this.customer,
    this.debugReason,
  });
  final ExpressService service;
  final Map<String, dynamic> order;
  final String code;
  final String customer;

  /// Solo capturas.
  final String? debugReason;

  @override
  State<RestaurantCancelDialog> createState() => _RestaurantCancelDialogState();
}

class _RestaurantCancelDialogState extends State<RestaurantCancelDialog> {
  late String? _reason = widget.debugReason;
  final _other = TextEditingController();
  bool _busy = false;
  String? _error;

  /// Devolución automática `{auto, ask}`. Vacío = la ventana de siempre.
  Map<String, dynamic> _refund = const {};
  bool _checking = false;

  /// No se pudo saber si la devolución es automática.
  bool _unknown = false;

  /// Segundo paso: «¿Reembolsar al cliente?».
  bool _asking = false;

  bool get _auto => _refund['auto'] == true;
  bool get _ask => _auto && _refund['ask'] == true;

  String get _total => expressMoney(num.tryParse('${widget.order['total_amount']}') ?? 0,
      widget.order['currency_code']?.toString() ?? 'CLP');

  String get _who => widget.customer.isEmpty ? 'El cliente' : widget.customer;

  @override
  void initState() {
    super.initState();
    if (widget.order['payment_status'] == 'paid' && widget.order['payment_method'] == 'mercado_pago') {
      _checking = true;
      _loadRefund().then((_) {
        if (mounted) setState(() => _checking = false);
      });
    }
  }

  Future<void> _loadRefund() async {
    try {
      final view = await widget.service
          .marketplaceOrderRefundView(widget.order['id'].toString())
          .timeout(const Duration(seconds: 8));
      if (mounted) {
        setState(() {
          _refund = view;
          _unknown = false;
        });
      }
    } catch (e) {
      // Servidor sin esta función (PGRST202): como siempre. Con otro fallo no se pide devolver a
      // mano: el servidor puede devolver solo y el cliente cobraría dos veces.
      if (e is PostgrestException && e.code == 'PGRST202') return;
      if (mounted && _refund.isEmpty) setState(() => _unknown = true);
    }
  }

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  /// Con el motivo elegido pasa a la pregunta del reembolso.
  void _continue() {
    final other = _reason == restaurantCancelReasons.last;
    if ((other ? _other.text.trim() : _reason ?? '').isEmpty) {
      setState(() => _error = other ? 'Escribe el motivo.' : 'Elige un motivo.');
      return;
    }
    setState(() {
      _error = null;
      _asking = true;
    });
  }

  Future<void> _confirm([String? refund]) async {
    final other = _reason == restaurantCancelReasons.last;
    final reason = other ? _other.text.trim() : _reason ?? '';
    if (reason.isEmpty) {
      setState(() => _error = other ? 'Escribe el motivo.' : 'Elige un motivo.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (refund == null && (_auto || _unknown)) {
        // Puede haber entrado un repartidor con la ventana abierta.
        await _loadRefund();
        if (!mounted) return;
        if (_ask) {
          setState(() {
            _busy = false;
            _asking = true;
          });
          return;
        }
      }
      final status = await widget.service.marketplaceMerchantCancelOrder(
          orderId: widget.order['id'].toString(), reason: reason, refund: refund);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      final message = switch (status) {
        'processing' => 'Pedido cancelado. La devolución de $_total está en proceso.',
        'refunded' => 'Pedido cancelado. Devolvimos $_total a $_who.',
        'none' => 'Pedido cancelado sin reembolso. Avisamos al cliente y a Express.',
        'pending' => 'Pedido cancelado. Express decide la devolución.',
        _ => 'Pedido cancelado. Avisamos al cliente con el motivo.',
      };
      Navigator.pop(context, true);
      messenger?.showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = ExpressRuntimeChannel.userSafeError(e, fallback: 'No se pudo cancelar. Intenta de nuevo.');
      });
    }
  }

  /// Con repartidor asignado el local decide si reembolsa (maqueta C23).
  Widget _askDialog() => AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
        contentPadding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
        title: const Text('¿Reembolsar al cliente?'),
        content: SizedBox(
          width: 416,
          child: SingleChildScrollView(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Se devolverán $_total a $_who por el pedido #${widget.code}, '
                      'desde tu Mercado Pago.'),
                  Container(
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    decoration: BoxDecoration(
                        color: const Color(0xFFF1F4F9), borderRadius: BorderRadius.circular(12)),
                    child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(Icons.support_agent_outlined, size: 20, color: Color(0xFF334155)),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            text: 'Si no reembolsas, ',
                            style:
                                TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF334155)),
                            children: [
                              TextSpan(
                                  text: 'el cliente queda sin pedido y sin su dinero. Express recibe '
                                      'un aviso y el cliente puede escribirte o ir a soporte.',
                                  style: TextStyle(fontWeight: FontWeight.w500)),
                            ],
                          ),
                        ),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                      onPressed: _busy ? null : () => _confirm('yes'),
                      child: const Text('Cancelar y reembolsar')),
                  const SizedBox(height: 8),
                  OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: RUi.red),
                      onPressed: _busy ? null : () => _confirm('no'),
                      child: const Text('Cancelar sin reembolsar')),
                  const SizedBox(height: 8),
                  TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                _asking = false;
                                _error = null;
                              }),
                      child: const Text('Volver')),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(_error!, style: const TextStyle(color: RUi.red)),
                    ),
                ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_asking) return _askDialog();
    final o = widget.order;
    final paid = o['payment_status']?.toString() == 'paid';
    final green = _auto && !_ask;
    final boxColor = green ? const Color(0xFF14532D) : const Color(0xFF93370D);
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
      contentPadding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
      title: Text('Cancelar pedido #${widget.code}'),
      content: SizedBox(
        width: 416,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Elige el motivo. El cliente lo verá.',
                style: TextStyle(color: ExpressColors.textMuted)),
            const SizedBox(height: 12),
            for (final r in restaurantCancelReasons)
              _Option(
                  reason: true,
                  label: r,
                  selected: _reason == r,
                  onTap: () => setState(() {
                        _reason = r;
                        _error = null;
                      })),
            if (_reason == restaurantCancelReasons.last)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: TextField(
                  controller: _other,
                  maxLines: 2,
                  maxLength: 200,
                  decoration: const InputDecoration(
                      labelText: 'Escribe el motivo', border: OutlineInputBorder()),
                ),
              ),
            if (_checking)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: LinearProgressIndicator(),
              )
            else if (paid)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration:
                    BoxDecoration(
                        color: green ? const Color(0xFFE6F4EA) : const Color(0xFFFEF0C7),
                        borderRadius: BorderRadius.circular(12)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.payments_outlined, size: 20, color: green ? boxColor : RUi.amber),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: '$_who ya pagó $_total. ',
                        style: TextStyle(fontWeight: FontWeight.w800, color: boxColor),
                        children: [
                          TextSpan(
                              text: _ask
                                  ? 'Como ya tiene repartidor, en el siguiente paso eliges si se lo reembolsas.'
                                  : _auto
                                      ? 'Se le devolverá el total por Mercado Pago, desde tu cuenta.'
                                      : _unknown
                                          ? 'No pudimos comprobar la devolución. Cancela y abre el pedido antes de devolver dinero.'
                                          : restaurantRefundText(o),
                              style: const TextStyle(fontWeight: FontWeight.w500)),
                        ],
                      ),
                    ),
                  ),
                ]),
              ),
            if (o['assigned_driver_id'] != null)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('También se avisa al repartidor y queda libre.',
                    style: TextStyle(fontSize: 13, color: ExpressColors.textMuted)),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: const TextStyle(color: RUi.red)),
              ),
          ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Volver')),
        FilledButton(
            style: FilledButton.styleFrom(backgroundColor: RUi.red),
            onPressed: _busy || _checking
                ? null
                : _ask
                    ? _continue
                    : _confirm,
            child: Text(_ask ? 'Continuar' : 'Cancelar pedido')),
      ],
    );
  }
}
