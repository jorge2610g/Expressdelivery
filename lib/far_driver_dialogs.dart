// Aviso de «conductor lejos» (3 km o más) y suspensión por cancelar después de aceptar esperar.
// El servidor decide la sanción (interruptor far_driver_warning_enabled); aquí solo se muestra.
import 'dart:async';

import 'package:flutter/material.dart';

import 'driver_notice_sheet.dart';
import 'services/express_service.dart';

const String farDriverSwitchKey = 'far_driver_warning_enabled';
const double farDriverThresholdKm = 3;

/// Con un decimal, como la distancia que se muestra (y como lo mide el servidor).
double _oneDecimal(num km) => (km * 10).round() / 10;

bool isFarDriverDistance(num? km) =>
    km != null && _oneDecimal(km) >= farDriverThresholdKm;

/// Minutos aproximados: 3,3 + 2 × km redondeado, sacado de viajes reales.
int farDriverEtaMinutes(num km) => ((33 + (_oneDecimal(km) * 20).round()) / 10).round();

/// «Hoy a las 15:40», «Mañana a las 15:40» o la fecha, en la hora del teléfono.
String waitSuspensionUntilText(DateTime until, DateTime now) {
  final u = until.toLocal();
  final n = now.toLocal();
  final days = DateTime.utc(u.year, u.month, u.day)
      .difference(DateTime.utc(n.year, n.month, n.day))
      .inDays;
  final day = days == 0
      ? 'Hoy'
      : days == 1
          ? 'Mañana'
          : 'El ${u.day}/${u.month}';
  String two(int v) => v.toString().padLeft(2, '0');
  return '$day a las ${two(u.hour)}:${two(u.minute)}';
}

String _firstName(String? name, String fallback) {
  final first = (name ?? '').trim().split(RegExp(r'\s+')).first;
  return first.isEmpty ? fallback : first;
}

enum FarDriverChoice { proceed, other, expired }

class _FarColors {
  final bool dark;
  _FarColors(BuildContext context)
      : dark = Theme.of(context).brightness == Brightness.dark;
  Color get card => dark ? const Color(0xFF1F2937) : Colors.white;
  Color get page => dark ? const Color(0xFF111827) : Colors.white;
  Color get text => dark ? const Color(0xFFF9FAFB) : const Color(0xFF111827);
  Color get muted => dark ? const Color(0xFFC3CAD5) : const Color(0xFF4B5563);
  Color get line => dark ? const Color(0xFF374151) : const Color(0xFFE5E7EB);
  Color get soft => dark ? const Color(0xFF374151) : const Color(0xFFF1F3F6);
  Color get blue => dark ? const Color(0xFF2F6FE4) : const Color(0xFF0B57D0);
  Color get link => dark ? const Color(0xFF8AB4F8) : const Color(0xFF0B57D0);
  Color get red => dark ? const Color(0xFFF87171) : const Color(0xFFD92D20);
  Color get amberBack => dark ? const Color(0xFF3B2F12) : const Color(0xFFFEF3C7);
  Color get amberIcon => dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
  Color get amberBox => dark ? const Color(0xFF3B2F12) : const Color(0xFFFFF7E0);
  Color get amberText => dark ? const Color(0xFFFDE68A) : const Color(0xFF7C4A03);
  Color get redBox => dark ? const Color(0xFF3F1D1D) : const Color(0xFFFEF2F2);
  Color get redText => dark ? const Color(0xFFFECACA) : const Color(0xFF9F1D14);
  Color get redBack => dark ? const Color(0xFF3F1D1D) : const Color(0xFFFEE2E2);
  Color get greenBack => dark ? const Color(0xFF123524) : const Color(0xFFDCFCE7);
  Color get greenIcon => dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
}

Widget _circle(IconData icon, Color back, Color color, double size) => Center(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: back, shape: BoxShape.circle),
        child: Icon(icon, color: color, size: size / 2),
      ),
    );

Widget _title(String text, _FarColors c, {double size = 22}) => Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
          color: c.text, fontSize: size, height: 1.25, fontWeight: FontWeight.w800),
    );

Widget _paragraph(String text, _FarColors c, {double size = 15}) => Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(color: c.muted, fontSize: size, height: 1.45),
    );

Widget _box(String text, Color back, Color color) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration:
          BoxDecoration(color: back, borderRadius: BorderRadius.circular(14)),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
            color: color, fontSize: 14, height: 1.45, fontWeight: FontWeight.w600),
      ),
    );

Widget _primary(String text, _FarColors c, VoidCallback onPressed) => SizedBox(
      width: double.infinity,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: c.blue,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          shape: const StadiumBorder(),
        ),
        onPressed: onPressed,
        child: Text(text,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ),
    );

Widget _secondary(String text, _FarColors c, VoidCallback onPressed) => SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.text,
          side: BorderSide(color: c.dark ? const Color(0xFF6B7280) : const Color(0xFF9CA3AF), width: 1.5),
          minimumSize: const Size.fromHeight(52),
          shape: const StadiumBorder(),
        ),
        onPressed: onPressed,
        child: Text(text,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ),
    );

Widget _link(String text, Color color, VoidCallback onPressed) => TextButton(
      style: TextButton.styleFrom(foregroundColor: color),
      onPressed: onPressed,
      child: Text(text,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
    );

Widget _numbers(double km, String kmLabel, _FarColors c) {
  Widget cell(String big, String small) => Expanded(
        child: Column(children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(big,
                style: TextStyle(
                    color: c.text, fontSize: 36, fontWeight: FontWeight.w800)),
          ),
          Text(small,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.muted, fontSize: 13)),
        ]),
      );
  return IntrinsicHeight(
    child: Row(children: [
      cell('${_oneDecimal(km).toStringAsFixed(1)} km', kmLabel),
      VerticalDivider(width: 1, color: c.line),
      cell('${farDriverEtaMinutes(km)} min', 'en llegar, aprox.'),
    ]),
  );
}

/// Tarjeta de las ventanas. Con [available] se cierra sola cuando deja de valer.
class _FarDialog extends StatefulWidget {
  final bool bottom;
  final bool Function()? available;
  final List<Widget> Function(BuildContext context, _FarColors colors) body;
  const _FarDialog({this.bottom = false, this.available, required this.body});

  @override
  State<_FarDialog> createState() => _FarDialogState();
}

class _FarDialogState extends State<_FarDialog> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.available == null) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || widget.available!()) return;
      final route = ModalRoute.of(context);
      if (route == null || !route.isCurrent) return;
      timer.cancel();
      Navigator.of(context).pop(FarDriverChoice.expired);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = _FarColors(context);
    return Dialog(
      alignment: widget.bottom ? Alignment.bottomCenter : Alignment.center,
      backgroundColor: colors.card,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.fromLTRB(20, 24, 20, 18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: colors.dark ? BorderSide(color: colors.line) : BorderSide.none,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: widget.body(context, colors),
          ),
        ),
      ),
    );
  }
}

/// Ventana con dos opciones; el botón Atrás no la cierra (hay que elegir o esperar).
Future<FarDriverChoice?> _showChoice(
  BuildContext context, {
  required bool bottom,
  required bool Function() available,
  required List<Widget> Function(BuildContext, _FarColors) body,
}) =>
    showDialog<FarDriverChoice>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: _FarDialog(bottom: bottom, available: available, body: body),
      ),
    );

/// Pasajero, al tocar Aceptar. [FarDriverChoice.proceed] = «Sí, lo espero».
Future<FarDriverChoice?> showPassengerFarDriverDialog(
  BuildContext context, {
  required double distanceKm,
  required bool Function() available,
}) =>
    _showChoice(context, bottom: true, available: available, body: (context, c) => [
          _circle(Icons.schedule_rounded, c.amberBack, c.amberIcon, 60),
          const SizedBox(height: 14),
          _title('Este conductor está lejos', c),
          const SizedBox(height: 18),
          _numbers(distanceKm, 'de tu ubicación', c),
          const SizedBox(height: 18),
          Text('¿Puedes esperarlo?',
              style: TextStyle(
                  color: c.text, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          _box(
              'Si lo aceptas y después cancelas por la espera, tu cuenta se suspende por 1 día.',
              c.amberBox,
              c.amberText),
          const SizedBox(height: 18),
          _primary('Buscar otro conductor', c,
              () => Navigator.pop(context, FarDriverChoice.other)),
          const SizedBox(height: 10),
          _secondary('Sí, lo espero', c,
              () => Navigator.pop(context, FarDriverChoice.proceed)),
        ]);

/// Conductor, antes de ofertar o, con [fixedPrice], antes de aceptar un precio
/// fijo. [FarDriverChoice.proceed] = «Sí, voy a ir».
Future<FarDriverChoice?> showDriverFarPickupDialog(
  BuildContext context, {
  required double distanceKm,
  required bool Function() available,
  bool fixedPrice = false,
}) =>
    _showChoice(context, bottom: true, available: available, body: (context, c) => [
          _circle(Icons.schedule_rounded, c.amberBack, c.amberIcon, 60),
          const SizedBox(height: 14),
          _title(
              fixedPrice
                  ? 'Este pasajero está muy lejos'
                  : 'Estás lejos del pasajero',
              c),
          const SizedBox(height: 18),
          _numbers(distanceKm, 'hasta la recogida', c),
          const SizedBox(height: 12),
          if (fixedPrice)
            Text('¿Quieres aceptar el viaje?',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: c.text, fontSize: 16, fontWeight: FontWeight.w700))
          else
            _paragraph(
                'Si ofertas, el pasajero verá que tardas unos ${farDriverEtaMinutes(distanceKm)} minutos.',
                c),
          const SizedBox(height: 16),
          _box(
              fixedPrice
                  ? 'Si cancelas, o si el pasajero cancela por la espera, quedas inactivo por 1 día.'
                  : 'Oferta solo si vas a ir directo a recogerlo.',
              c.amberBox,
              c.amberText),
          const SizedBox(height: 18),
          _primary('Sí, voy a ir', c,
              () => Navigator.pop(context, FarDriverChoice.proceed)),
          const SizedBox(height: 10),
          _secondary('Dejar pasar', c,
              () => Navigator.pop(context, FarDriverChoice.other)),
        ]);

/// Conductor, cuando el pasajero confirma el viaje.
Future<void> showDriverWaitAcceptedDialog(
  BuildContext context, {
  required String? passengerName,
  required int minutes,
}) =>
    showDialog<void>(
      context: context,
      builder: (_) => _FarDialog(body: (context, c) => [
            _circle(Icons.check_circle_outline_rounded, c.greenBack,
                c.greenIcon, 60),
            const SizedBox(height: 14),
            _title(
                '${_firstName(passengerName, 'El pasajero')} aceptó esperarte', c),
            const SizedBox(height: 12),
            _paragraph(
                'Ya sabe que estás a $minutes minutos. Sal ahora para llegar a tiempo.',
                c),
            const SizedBox(height: 18),
            _primary('Ir a la recogida', c, () => Navigator.pop(context)),
          ]),
    );

/// Conductor inactivo por cancelar un precio fijo lejano (hoja de avisos).
Future<void> showDriverFarSuspensionNotice(
  BuildContext context, {
  required DateTime? until,
  required bool requiresAdmin,
  bool passengerCancelled = false,
  required VoidCallback onSupport,
}) async {
  var back = '';
  if (until != null) {
    final when = waitSuspensionUntilText(until, DateTime.now());
    back = ' Podrás volver a conectarte '
        '${when[0].toLowerCase()}${when.substring(1)}.';
  }
  final support = await showDriverNotice(
    context,
    icon: Icons.gpp_bad_rounded,
    danger: true,
    title: requiresAdmin ? 'Cuenta suspendida' : 'Estás inactivo por 1 día',
    message: requiresAdmin
        ? 'Se cancelaron varios viajes lejanos que aceptaste. Un administrador va a revisar tu cuenta.'
        : passengerCancelled
            ? 'El pasajero canceló por la espera un viaje lejano que aceptaste.$back'
            : 'Cancelaste un viaje lejano después de aceptarlo.$back',
    primaryLabel: 'Escribir a soporte',
    secondaryLabel: 'Entendido',
  );
  if (support) onSupport();
}

/// Antes de cancelar un viaje. Devuelve false si el pasajero decide seguir esperando.
/// Si la consulta falla se sigue con la cancelación de siempre.
Future<bool> confirmFarDriverTripCancel(
    BuildContext context, ExpressService service, String tripId) async {
  Map<String, dynamic> notice;
  try {
    notice = await service
        .farDriverCancelNotice(tripId)
        .timeout(const Duration(seconds: 6));
  } catch (_) {
    return true;
  }
  if (notice['suspends'] != true) return true;
  if (!context.mounted) return false;
  final name = _firstName(notice['driver_name']?.toString(), 'el conductor');
  final minutes = (notice['eta_minutes'] as num?)?.toInt();
  final cancel = await showDialog<bool>(
    context: context,
    builder: (_) => _FarDialog(body: (context, c) => [
          _title('¿Cancelar el viaje?', c),
          const SizedBox(height: 12),
          _paragraph(
              'Te avisamos que $name estaba a ${minutes ?? 'varios'} minutos y aceptaste esperarlo. Ya va en camino.',
              c),
          const SizedBox(height: 16),
          _box(
              notice['one_day'] == false
                  ? 'Si cancelas ahora, tu cuenta se suspende.'
                  : 'Si cancelas ahora, tu cuenta se suspende por 1 día.',
              c.redBox,
              c.redText),
          const SizedBox(height: 18),
          _primary('Seguir esperando', c, () => Navigator.pop(context, false)),
          const SizedBox(height: 8),
          _link('Cancelar de todos modos', c.red,
              () => Navigator.pop(context, true)),
        ]),
  );
  return cancel == true;
}

/// Pantalla de cuenta suspendida (en lugar del inicio del pasajero).
class PassengerWaitSuspendedView extends StatelessWidget {
  final DateTime? until;
  final bool requiresAdmin;
  final VoidCallback onSupport;
  final VoidCallback onSignOut;
  const PassengerWaitSuspendedView({
    super.key,
    required this.until,
    required this.requiresAdmin,
    required this.onSupport,
    required this.onSignOut,
  });

  @override
  Widget build(BuildContext context) {
    final c = _FarColors(context);
    return Material(
      color: c.page,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                requiresAdmin
                    ? _circle(Icons.lock_outline_rounded, c.redBack, c.red, 96)
                    : _circle(
                        Icons.schedule_rounded, c.amberBack, c.amberIcon, 96),
                const SizedBox(height: 20),
                _title(
                    requiresAdmin
                        ? 'Cuenta suspendida'
                        : 'Cuenta suspendida por 1 día',
                    c,
                    size: 26),
                const SizedBox(height: 14),
                _paragraph(
                    requiresAdmin
                        ? 'Cancelaste varios viajes después de aceptar esperar al conductor. Un administrador va a revisar tu cuenta.'
                        : 'Cancelaste un viaje después de aceptar esperar al conductor.',
                    c,
                    size: 16),
                if (!requiresAdmin && until != null) ...[
                  const SizedBox(height: 24),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                        color: c.soft, borderRadius: BorderRadius.circular(16)),
                    child: Column(children: [
                      Text('Podrás volver a pedir',
                          style: TextStyle(
                              color: c.muted,
                              fontSize: 14,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                            waitSuspensionUntilText(until!, DateTime.now()),
                            style: TextStyle(
                                color: c.text,
                                fontSize: 28,
                                fontWeight: FontWeight.w800)),
                      ),
                    ]),
                  ),
                ],
                const SizedBox(height: 40),
                _primary('Escribir a soporte', c, onSupport),
                const SizedBox(height: 8),
                _link('Cerrar sesión', c.link, onSignOut),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Envuelve el inicio del pasajero. Consulta al entrar, al volver a la app y cuando
/// [ExpressService.waitSuspensionSignal] avisa (cancelación o pedido rechazado).
/// Con un viaje, envío o pedido abierto («busy») no tapa nada.
class PassengerWaitSuspensionGate extends StatefulWidget {
  final ExpressService service;
  final Widget child;
  final VoidCallback onSupport;
  final VoidCallback onSignOut;
  final VoidCallback? onBlocked;
  const PassengerWaitSuspensionGate({
    super.key,
    required this.service,
    required this.child,
    required this.onSupport,
    required this.onSignOut,
    this.onBlocked,
  });

  @override
  State<PassengerWaitSuspensionGate> createState() =>
      _PassengerWaitSuspensionGateState();
}

class _PassengerWaitSuspensionGateState
    extends State<PassengerWaitSuspensionGate> with WidgetsBindingObserver {
  bool _suspended = false;
  bool _busy = false;
  bool _requiresAdmin = false;
  DateTime? _until;
  Timer? _poll;
  Timer? _expiry;
  int _request = 0;
  bool _wasBlocked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ExpressService.waitSuspensionSignal.addListener(_refresh);
    _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ExpressService.waitSuspensionSignal.removeListener(_refresh);
    _poll?.cancel();
    _expiry?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final request = ++_request;
    final Map<String, dynamic> state;
    try {
      state = await widget.service.myWaitSuspension();
    } catch (_) {
      return;
    }
    if (!mounted || request != _request) return;
    _poll?.cancel();
    _expiry?.cancel();
    final suspended = state['suspended'] == true;
    final requiresAdmin = state['requires_admin'] == true;
    final until = DateTime.tryParse(state['until']?.toString() ?? '');
    setState(() {
      _suspended = suspended;
      _busy = state['busy'] == true;
      _requiresAdmin = requiresAdmin;
      _until = until;
    });
    if (!suspended) return;
    // Para quitarse sola (vencida, levantada) y para salir al terminar lo abierto.
    _poll = Timer(const Duration(seconds: 30), _refresh);
    if (!requiresAdmin && until != null) {
      final left = until.difference(DateTime.now());
      if (!left.isNegative) {
        _expiry = Timer(left + const Duration(seconds: 1), () {
          if (!mounted) return;
          setState(() => _suspended = false);
          _refresh();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final blocked = _suspended &&
        !_busy &&
        (_requiresAdmin || _until == null || _until!.isAfter(DateTime.now()));
    if (blocked && !_wasBlocked && widget.onBlocked != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onBlocked!();
      });
    }
    _wasBlocked = blocked;
    if (!blocked) return widget.child;
    return PassengerWaitSuspendedView(
      until: _until,
      requiresAdmin: _requiresAdmin,
      onSupport: widget.onSupport,
      onSignOut: widget.onSignOut,
    );
  }
}
