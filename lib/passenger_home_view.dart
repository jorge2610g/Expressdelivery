import 'package:flutter/material.dart';

import 'design/passenger_palette.dart';
import 'passenger_nearby.dart';
import 'passenger_service_bar.dart';

/// Fila de lugar del inicio (Casa, Trabajo, reciente).
class PassengerHomePlace {
  final IconData icon;
  final String name;
  final String address;
  final VoidCallback onTap;
  const PassengerHomePlace({
    required this.icon,
    required this.name,
    required this.address,
    required this.onTap,
  });
}

/// Casa y Trabajo guardados. El servidor guarda el nombre que escribió la
/// persona, así que se reconoce por el texto.
Map<String, dynamic>? passengerSavedPlace(
  List<Map<String, dynamic>> saved,
  String name,
) {
  for (final row in saved) {
    if (row['label']?.toString().trim().toLowerCase() == name) return row;
  }
  return null;
}

/// Inicio del pasajero: pantalla blanca, sin mapa de fondo.
/// Especificación: docs/maquetas/flujo-pasajero/ESPECIFICACION.md, 4.1.
class PassengerHomeView extends StatelessWidget {
  final Widget? bell;
  final String whenLabel;
  final VoidCallback onWhen;
  final VoidCallback onSearch;
  final List<PassengerHomePlace> places;

  /// Servicios activos de la zona, en el orden del panel.
  final List<String> services;
  final ValueChanged<String> onService;
  final Widget Function(String key) artBuilder;
  final NearbyCard? nearby;
  final bool freeTrip;

  /// Avisos que ya tenía el inicio (viaje activo, calificación pendiente,
  /// lluvia, anuncios del panel). Cada uno se oculta solo si no aplica.
  final List<Widget> notices;
  final List<Widget> footer;

  const PassengerHomeView({
    super.key,
    this.bell,
    required this.whenLabel,
    required this.onWhen,
    required this.onSearch,
    required this.places,
    required this.services,
    required this.onService,
    required this.artBuilder,
    this.nearby,
    this.freeTrip = false,
    this.notices = const [],
    this.footer = const [],
  });

  static const EdgeInsets _side = EdgeInsets.symmetric(horizontal: 18);

  Widget _title(BuildContext context, String text) => Semantics(
        header: true,
        child: Text(
          text,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: PassengerPalette.text(context),
          ),
        ),
      );

  Widget _search(BuildContext context) {
    final text = PassengerPalette.text(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
      child: Material(
        color: PassengerPalette.soft(context),
        borderRadius: BorderRadius.circular(29),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('passenger-home-search'),
          onTap: onSearch,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 58),
            child: Padding(
              padding: const EdgeInsets.only(left: 18, right: 6),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, size: 24, color: text),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '¿A dónde vas?',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: text,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Material(
                    color: PassengerPalette.surface(context),
                    borderRadius: BorderRadius.circular(22),
                    child: InkWell(
                      key: const ValueKey('passenger-home-when'),
                      borderRadius: BorderRadius.circular(22),
                      onTap: onWhen,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.schedule_rounded, size: 17, color: text),
                            const SizedBox(width: 6),
                            Text(
                              whenLabel,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _place(BuildContext context, PassengerHomePlace place) => InkWell(
        onTap: place.onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: PassengerPalette.isDark(context)
                    ? PassengerPalette.border(context)
                    : const Color(0xFFF0F1F3),
              ),
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: PassengerPalette.soft(context),
                child: Icon(place.icon,
                    size: 20, color: PassengerPalette.text(context)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: PassengerPalette.text(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      place.address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: PassengerPalette.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  size: 22, color: PassengerPalette.muted(context)),
            ],
          ),
        ),
      );

  Widget _tile(BuildContext context, String key) {
    final name = passengerServiceBarLabels[key] ?? key;
    return Semantics(
      button: true,
      label: name,
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('passenger-service-$key'),
        borderRadius: BorderRadius.circular(26),
        onTap: () => onService(key),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 84,
              width: double.infinity,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 62,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: PassengerPalette.soft(context),
                        borderRadius: BorderRadius.circular(26),
                      ),
                    ),
                  ),
                  Positioned.fill(child: Center(child: artBuilder(key))),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              name,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: PassengerPalette.text(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _services(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
        child: Column(
          key: const ValueKey('passenger-home-services'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _title(context, 'Servicios'),
            for (var i = 0; i < services.length; i += 2) ...[
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _tile(context, services[i])),
                  const SizedBox(width: 10),
                  Expanded(
                    child: i + 1 < services.length
                        ? _tile(context, services[i + 1])
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ],
          ],
        ),
      );

  Widget _freeTrip() => Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
        child: Material(
          color: PassengerPalette.blueDark,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const ValueKey('passenger-home-free-trip'),
            onTap: onSearch,
            child: Container(
              constraints: const BoxConstraints(minHeight: 96),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Tu próximo viaje es gratis',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Se aplica solo al pedir tu viaje',
                          style:
                              TextStyle(fontSize: 13, color: Color(0xFFDCE6FA)),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          constraints: const BoxConstraints(minHeight: 30),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: const Text(
                            'Pedir viaje',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: PassengerPalette.blueDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  const CircleAvatar(
                    radius: 30,
                    backgroundColor: Color(0x24FFFFFF),
                    child: Icon(Icons.card_giftcard_rounded,
                        size: 30, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Material(
      key: const ValueKey('passenger-home-view'),
      color: PassengerPalette.surface(context),
      child: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            bottom: passengerBarClearance + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                child: SizedBox(
                  height: 44,
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Express',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -.52,
                                color: PassengerPalette.text(context),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (bell != null) bell!,
                    ],
                  ),
                ),
              ),
              _search(context),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
                child: Column(
                  children: [
                    for (final place in places) _place(context, place),
                  ],
                ),
              ),
              for (final notice in notices) Padding(padding: _side, child: notice),
              // Con un solo servicio activo no hay nada que elegir.
              if (services.length > 1) _services(context),
              if (nearby != null) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                  child: _title(context, 'Cerca de ti'),
                ),
                Padding(padding: _side, child: nearby!),
              ],
              if (freeTrip) _freeTrip(),
              for (final item in footer) Padding(padding: _side, child: item),
            ],
          ),
        ),
      ),
    );
  }
}
