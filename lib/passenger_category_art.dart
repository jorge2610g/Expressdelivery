import 'dart:async';

import 'package:flutter/material.dart';

import 'design/passenger_palette.dart';

/// Primer día de los dibujos y el arranque navideños (1 de diciembre).
/// Fechas provisionales: pendiente D20c del propietario.
const int passengerChristmasStartMonth = 12;
const int passengerChristmasStartDay = 1;

/// Último día (6 de enero, inclusive). Fechas provisionales: D20c.
const int passengerChristmasEndMonth = 1;
const int passengerChristmasEndDay = 6;

/// Verdadero del 1 de diciembre al 6 de enero, ambos inclusive.
bool passengerChristmasSeason(DateTime now) {
  if (now.month == passengerChristmasStartMonth) {
    return now.day >= passengerChristmasStartDay;
  }
  if (now.month == passengerChristmasEndMonth) {
    return now.day <= passengerChristmasEndDay;
  }
  return false;
}

/// Dibujo de una categoría del inicio (maqueta 4.24 punto 1).
/// [serviceKey]: 'ride', 'delivery', 'restaurants' o 'markets'.
/// En Viajes la persona queda fija y el vehículo sale de [rideVehicles]
/// (lista ordenada de 'moto' y/o 'car' activos en la zona): con uno solo no
/// hay movimiento; con los dos se turnan cada 3 s; con «reducir movimiento»
/// se queda el primero.
class PassengerCategoryArt extends StatefulWidget {
  final String serviceKey;
  final List<String> rideVehicles;
  final double height;

  /// Solo para pruebas: fecha usada para decidir si es Navidad.
  final DateTime? now;

  const PassengerCategoryArt({
    super.key,
    required this.serviceKey,
    this.rideVehicles = const ['moto'],
    this.height = 84,
    this.now,
  });

  @override
  State<PassengerCategoryArt> createState() => _PassengerCategoryArtState();
}

class _PassengerCategoryArtState extends State<PassengerCategoryArt> {
  static const _turn = Duration(seconds: 3);
  Timer? _timer;
  int _index = 0;

  List<String> get _vehicles => [
        for (final v in widget.rideVehicles)
          if (v == 'moto' || v == 'car') v,
      ];

  bool get _rotates => widget.serviceKey == 'ride' && _vehicles.length > 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant PassengerCategoryArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  // Enciende o apaga el temporizador según haya movimiento permitido.
  void _sync() {
    final moving = _rotates &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (!moving) {
      _timer?.cancel();
      _timer = null;
      if (_index != 0 && !_rotates) _index = 0;
      if (MediaQuery.disableAnimationsOf(context)) _index = 0;
      return;
    }
    _timer ??= Timer.periodic(_turn, (_) {
      if (!mounted) return;
      setState(() => _index = (_index + 1) % _vehicles.length);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _asset(String layer, bool xmas) =>
      'assets/categorias/cat_$layer${xmas ? '_navidad' : ''}.webp';

  Widget _layer(String layer, bool xmas, {Key? key}) => Image.asset(
        _asset(layer, xmas),
        key: key,
        fit: BoxFit.contain,
        alignment: Alignment.bottomCenter,
        excludeFromSemantics: true,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );

  @override
  Widget build(BuildContext context) {
    final xmas = passengerChristmasSeason(widget.now ?? DateTime.now());
    final Widget picture;
    if (widget.serviceKey == 'ride') {
      final list = _vehicles;
      final current = list.isEmpty ? null : list[_index % list.length];
      Widget? vehicle;
      if (current != null) {
        final child = _layer(current == 'moto' ? 'rmoto' : 'rcar', xmas,
            key: ValueKey('vehiculo-$current'));
        vehicle = _rotates
            ? AnimatedSwitcher(
                duration: const Duration(milliseconds: 500),
                layoutBuilder: (cur, prev) => Stack(
                  fit: StackFit.expand,
                  children: [...prev, if (cur != null) cur],
                ),
                transitionBuilder: (c, a) => AnimatedBuilder(
                  animation: a,
                  builder: (_, w) {
                    // Entra por detrás de la persona (izquierda) y sale por la derecha.
                    final out = a.status == AnimationStatus.reverse;
                    final dx = out ? 18 * (1 - a.value) : -22 * (1 - a.value);
                    return Opacity(
                      opacity: a.value.clamp(0.0, 1.0),
                      child: Transform.translate(offset: Offset(dx, 0), child: w),
                    );
                  },
                  child: c,
                ),
                child: child,
              )
            : child;
      }
      picture = Stack(
        fit: StackFit.expand,
        children: [
          if (vehicle != null) vehicle,
          _layer('rperson', xmas, key: const ValueKey('persona')),
        ],
      );
    } else {
      picture = _layer(widget.serviceKey, xmas);
    }
    return Semantics(
      excludeSemantics: true,
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: widget.height * 62 / 84,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: PassengerPalette.soft(context),
                  borderRadius: BorderRadius.circular(26),
                ),
              ),
            ),
            Positioned(
              left: 4,
              right: 4,
              top: 0,
              bottom: 3,
              child: picture,
            ),
          ],
        ),
      ),
    );
  }
}
