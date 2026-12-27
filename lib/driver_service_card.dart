import 'package:flutter/material.dart';

import 'design/passenger_palette.dart';
import 'driver_request_card.dart';

// Servicio en curso del conductor (docs/maquetas/flujo-conductor, pantalla 3).
// Una sola tarjeta para viaje, envío, restaurante y supermercado. Aquí solo se
// dibuja: los datos y las reglas llegan ya resueltos.

/// Un solo aviso de dinero: qué cobra y qué le llega a su billetera. Null si
/// el pasajero lo paga todo, porque el precio ya lo dice.
String? driverMoneyNote({
  required double? due,
  required double wallet,
  required double coupon,
  required String? method,
  required String Function(num amount) money,
}) {
  if (due == null || wallet + coupon <= 0) return null;
  final how = switch (method) {
    'driver_qr' => ' por QR',
    'cash' => ' en efectivo',
    _ => '',
  };
  final credit = [
    if (wallet > 0) '${money(wallet)} de su billetera',
    if (coupon > 0) '${money(coupon)} del cupón',
  ].join(' y ');
  return '${due > 0 ? 'Cobra ${money(due)}$how.' : 'No cobres.'} '
      '$credit van a ${wallet > 0 ? 'la tuya' : 'tu billetera'}.';
}

class DriverServiceAction {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
  const DriverServiceAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });
}

class DriverServiceCard extends StatefulWidget {
  /// Foto o iniciales de la persona, o icono del paquete o del local.
  final Widget avatar;
  final String title;
  final bool titleDanger;
  final String subtitle;
  final String? price;
  final List<Widget> notes;

  /// Va hacia A (recogida) o hacia B (destino).
  final bool toPickup;
  final String pointLabel;
  final String pointAddress;

  /// Falso cuando ya no hay a dónde ir (viaje sin destino ya en curso).
  final bool showPoint;
  final List<DriverServiceAction> actions;
  final String? help;

  /// Se despliega al deslizar: solo lo que no está ya a la vista. Sin nada
  /// que desplegar, la tarjeta no lleva asa.
  final List<Widget> details;
  final String? primaryLabel;
  final VoidCallback? onPrimary;

  /// Navegando: tarjeta corta con tiempo, distancia y «Salir».
  final bool navigating;
  final String? navSummary;
  final VoidCallback? onExitNavigation;
  final Key? exitKey;

  /// Avisos que se mantienen también navegando (SOS).
  final List<Widget> navigationNotes;

  const DriverServiceCard({
    super.key,
    required this.avatar,
    required this.title,
    this.titleDanger = false,
    required this.subtitle,
    this.price,
    this.notes = const [],
    required this.toPickup,
    required this.pointLabel,
    required this.pointAddress,
    this.showPoint = true,
    required this.actions,
    this.help,
    this.details = const [],
    this.primaryLabel,
    this.onPrimary,
    this.navigating = false,
    this.navSummary,
    this.onExitNavigation,
    this.exitKey,
    this.navigationNotes = const [],
  });

  @override
  State<DriverServiceCard> createState() => _DriverServiceCardState();
}

class _DriverServiceCardState extends State<DriverServiceCard>
    with SingleTickerProviderStateMixin {
  // 0 = cerrada (compacta), 1 = abierta. Sigue al dedo al arrastrar.
  late final AnimationController _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  final GlobalKey _detailsKey = GlobalKey();

  double get _detailsHeight {
    final h = (_detailsKey.currentContext?.size?.height) ?? 0;
    return h > 40 ? h : 200;
  }

  void _settle({double velocity = 0}) {
    final target = velocity.abs() > 300
        ? (velocity < 0 ? 1.0 : 0.0)
        : (_open.value > .5 ? 1.0 : 0.0);
    _open.animateTo(target, curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final middle = <Widget>[
      if (w.navigating)
        ...w.navigationNotes
      else ...[
        ...w.notes,
        if (w.showPoint) DriverServicePoint(
          toPickup: w.toPickup,
          label: w.pointLabel,
          address: w.pointAddress,
        ),
        if (w.actions.isNotEmpty)
          Row(
            children: [
              for (var i = 0; i < w.actions.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _Action(w.actions[i])),
              ],
            ],
          ),
        if (w.help != null)
          Text(
            w.help!,
            style: TextStyle(
              color: PassengerPalette.muted(context),
              fontSize: 13.5,
              height: 1.35,
            ),
          ),
      ],
    ];
    final expandable = !w.navigating && w.details.isNotEmpty;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragUpdate: !expandable ? null : (d) {
        _open.value =
            (_open.value - d.delta.dy / _detailsHeight).clamp(0.0, 1.0);
      },
      onVerticalDragEnd: !expandable
          ? null
          : (d) => _settle(velocity: d.primaryVelocity ?? 0),
      child: Container(
        padding: EdgeInsets.fromLTRB(16, expandable ? 6 : 16, 16, 16),
        decoration: BoxDecoration(
          color: PassengerPalette.surface(context),
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [
            BoxShadow(
              color: Color(0x3D111827),
              blurRadius: 24,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (expandable) ...[
              _Grip(
                open: _open,
                onTap: () => _settle(velocity: _open.value > .5 ? 400 : -400),
              ),
              const SizedBox(height: 4),
            ],
            _header(context),
            Flexible(
              child: DriverFadeScroll(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final child in middle) ...[
                      const SizedBox(height: 12),
                      child,
                    ],
                    // Detalle: sube y baja con la tarjeta.
                    if (expandable) AnimatedBuilder(
                      animation: _open,
                      builder: (context, child) => ExcludeSemantics(
                        excluding: _open.value == 0,
                        child: ClipRect(
                          child: Align(
                            alignment: Alignment.topCenter,
                            heightFactor: _open.value,
                            child: Opacity(opacity: _open.value, child: child),
                          ),
                        ),
                      ),
                      child: Column(
                        key: _detailsKey,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final child in w.details) ...[
                            const SizedBox(height: 12),
                            child,
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (w.navigating) _navigation(context) else _primary(),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final w = widget;
    // Con letra grande el precio baja a su propia línea.
    final large = MediaQuery.textScalerOf(context).scale(10) > 12;
    final price = w.price == null
        ? null
        : Text(
            w.price!,
            style: TextStyle(
              color: PassengerPalette.accent(context),
              fontSize: large ? 20 : 17,
              fontWeight: FontWeight.w900,
            ),
          );
    final row = Row(
      children: [
        w.avatar,
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  w.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: w.titleDanger
                        ? PassengerPalette.red
                        : PassengerPalette.text(context),
                    fontSize: 18,
                    height: 1.2,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                w.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: PassengerPalette.muted(context),
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
        if (price != null && !large) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: PassengerPalette.accentSoft(context),
              borderRadius: BorderRadius.circular(14),
            ),
            child: price,
          ),
        ],
      ],
    );
    if (price == null || !large) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [row, const SizedBox(height: 8), price],
    );
  }

  Widget _primary() {
    final w = widget;
    if (w.primaryLabel == null) return const SizedBox.shrink();
    return _PrimaryButton(label: w.primaryLabel!, onPressed: w.onPrimary);
  }

  Widget _navigation(BuildContext context) {
    final w = widget;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (w.navSummary != null) ...[
          Text(
            w.navSummary!,
            style: TextStyle(
              color: PassengerPalette.text(context),
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: w.exitKey,
                onPressed: w.onExitNavigation,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: PassengerPalette.red,
                  side: const BorderSide(color: PassengerPalette.red, width: 2),
                  shape: const StadiumBorder(),
                ),
                child: const Text(
                  'Salir',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                ),
              ),
            ),
            if (w.primaryLabel != null) ...[
              const SizedBox(width: 10),
              Expanded(
                child: _PrimaryButton(
                    label: w.primaryLabel!, onPressed: w.onPrimary),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// Cuadro gris del detalle.
class DriverServiceBox extends StatelessWidget {
  final List<Widget> children;
  const DriverServiceBox({super.key, required this.children});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: PassengerPalette.soft(context),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
}

/// Círculo de la izquierda: foto, inicial o icono.
class DriverServiceAvatar extends StatelessWidget {
  final String? photoUrl;
  final String? initial;
  final IconData icon;
  const DriverServiceAvatar({
    super.key,
    this.photoUrl,
    this.initial,
    this.icon = Icons.person_rounded,
  });

  @override
  Widget build(BuildContext context) {
    final color = PassengerPalette.isDark(context)
        ? PassengerPalette.accent(context)
        : PassengerPalette.blueDark;
    final fallback = initial == null || initial!.isEmpty
        ? Icon(icon, color: color, size: 25)
        : Text(
            initial!,
            textScaler: TextScaler.noScaling,
            style: TextStyle(
                color: color, fontSize: 18, fontWeight: FontWeight.w900),
          );
    return Container(
      width: 48,
      height: 48,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: PassengerPalette.accentSoft(context),
        shape: BoxShape.circle,
      ),
      child: photoUrl == null || photoUrl!.isEmpty
          ? fallback
          : Image.network(
              photoUrl!,
              width: 48,
              height: 48,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => fallback,
            ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  const _PrimaryButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          backgroundColor: PassengerPalette.blue,
          foregroundColor: Colors.white,
          disabledBackgroundColor: PassengerPalette.border(context),
          disabledForegroundColor: PassengerPalette.muted(context),
          shape: const StadiumBorder(),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontSize: 17, height: 1.15, fontWeight: FontWeight.w900),
        ),
      );
}

/// Un punto del servicio (A recogida, B destino) con su dirección.
class DriverServicePoint extends StatelessWidget {
  final bool toPickup;
  final String label;
  final String address;
  const DriverServicePoint({
    super.key,
    required this.toPickup,
    required this.label,
    required this.address,
  });

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: toPickup ? PassengerPalette.blue : PassengerPalette.blueDark,
              shape: BoxShape.circle,
            ),
            child: Text(
              toPickup ? 'A' : 'B',
              textScaler: TextScaler.noScaling,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                      color: PassengerPalette.muted(context), fontSize: 12),
                ),
                Text(
                  address,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: PassengerPalette.text(context),
                    fontSize: 15.5,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
}

class _Action extends StatelessWidget {
  final DriverServiceAction action;
  const _Action(this.action);

  @override
  Widget build(BuildContext context) {
    final dark = PassengerPalette.isDark(context);
    final color = action.danger
        ? (dark ? const Color(0xFFFDA29B) : PassengerPalette.red)
        : PassengerPalette.text(context);
    return Material(
      color: action.danger
          ? (dark ? const Color(0xFF3B1512) : const Color(0xFFFEF2F2))
          : PassengerPalette.soft(context),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: action.onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(action.icon, size: 23, color: color),
              const SizedBox(height: 3),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    action.label,
                    style: TextStyle(
                      color: color,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asa, texto guía y toque para abrir o cerrar. El arrastre lo maneja la
/// tarjeta entera.
class _Grip extends StatelessWidget {
  final Animation<double> open;
  final VoidCallback onTap;
  const _Grip({required this.open, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 34),
            child: AnimatedBuilder(
              animation: open,
              builder: (context, _) {
                final isOpen = open.value > .5;
                final muted = PassengerPalette.muted(context);
                return Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: PassengerPalette.isDark(context)
                            ? PassengerPalette.border(context)
                            : PassengerPalette.fieldLine,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          isOpen
                              ? Icons.keyboard_arrow_down_rounded
                              : Icons.keyboard_arrow_up_rounded,
                          size: 16,
                          color: muted,
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            isOpen
                                ? 'Desliza hacia abajo para ocultar'
                                : 'Desliza hacia arriba para ver más',
                            style: TextStyle(
                              color: muted,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
}
