import 'parcel_wording.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import 'design/passenger_palette.dart';
import 'map_provider.dart' show isExpressPlaceholderAddress;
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

double? _coordinate(Object? value) => double.tryParse('${value ?? ''}');

/// Último destino distinto de Casa y Trabajo; null si no hay.
Map<String, dynamic>? passengerRecentRide(
  List<Map<String, dynamic>> rides,
  List<Map<String, dynamic>> saved,
) {
  final known = {
    for (final name in const ['casa', 'trabajo'])
      passengerSavedPlace(saved, name)?['address']?.toString(),
  };
  for (final ride in rides) {
    final address = ride['destination_address']?.toString().trim() ?? '';
    if (ride['service_mode'] == 'parcel' ||
        isExpressPlaceholderAddress(address) ||
        known.contains(address) ||
        _coordinate(ride['destination_latitude']) == null ||
        _coordinate(ride['destination_longitude']) == null) {
      continue;
    }
    return ride;
  }
  return null;
}

/// Filas Casa, Trabajo y el último destino. [onPick] recibe el lugar tocado y
/// [onAdd] se llama si Casa o Trabajo todavía no están guardados.
List<PassengerHomePlace> passengerHomePlaces({
  required List<Map<String, dynamic>> saved,
  required Map<String, dynamic>? recent,
  required VoidCallback onAdd,
  required ValueChanged<Map<String, dynamic>> onPick,
}) {
  PassengerHomePlace fixed(String key, String name, IconData icon) {
    final row = passengerSavedPlace(saved, key);
    return PassengerHomePlace(
      icon: icon,
      name: name,
      address: row?['address']?.toString() ?? 'Agregar',
      onTap: row == null ? onAdd : () => onPick(row),
    );
  }

  final parts = (recent?['destination_address']?.toString() ?? '').split(',');
  return [
    fixed('casa', 'Casa', Icons.home_outlined),
    fixed('trabajo', 'Trabajo', Icons.work_outline_rounded),
    if (recent != null)
      PassengerHomePlace(
        icon: Icons.history_rounded,
        name: parts.first.trim(),
        address: parts.length > 1
            ? parts.skip(1).join(',').trim()
            : 'Destino reciente',
        onTap: () => onPick({
          'address': recent['destination_address'],
          'latitude': recent['destination_latitude'],
          'longitude': recent['destination_longitude'],
        }),
      ),
  ];
}

/// Inicio del pasajero: pantalla blanca, sin mapa de fondo.
/// Especificación: docs/maquetas/flujo-pasajero/ESPECIFICACION.md, 4.1.
class PassengerHomeView extends StatelessWidget {
  final Widget? bell;
  final String whenLabel;

  /// Sin él no se ve el botón de cuándo (sin cobertura no se programa).
  final VoidCallback? onWhen;
  final VoidCallback onSearch;

  /// «Pedir sin destino»; null lo oculta.
  final VoidCallback? onNoDestination;
  final List<PassengerHomePlace> places;

  /// Servicios activos de la zona, en el orden del panel.
  final List<String> services;

  /// En «Muy pronto» en el panel: se ven después de los activos y no se abren.
  final List<String> soonServices;
  final ValueChanged<String> onService;
  final Widget Function(String key) artBuilder;
  final NearbyCard? nearby;

  /// En el sitio de «Cerca de ti» cuando no hay servicio donde está.
  final Widget? coverage;

  /// «En curso»: viajes, envíos y pedidos activos. Va sobre el buscador.
  final Widget? inProgress;

  /// Avisos que ya tenía el inicio (calificación pendiente, lluvia,
  /// anuncios del panel). Cada uno se oculta solo si no aplica.
  final List<Widget> notices;
  final List<Widget> footer;

  /// Portada general bajo el pie, con Restaurante o Súper activo.
  /// [sectionsShown] dice si trae algo: entonces el buscador queda fijo arriba.
  final Widget? sections;
  final ValueListenable<bool>? sectionsShown;

  const PassengerHomeView({
    super.key,
    this.bell,
    this.whenLabel = 'Ahora',
    this.onWhen,
    required this.onSearch,
    this.onNoDestination,
    required this.places,
    required this.services,
    this.soonServices = const [],
    required this.onService,
    required this.artBuilder,
    this.nearby,
    this.coverage,
    this.inProgress,
    this.notices = const [],
    this.footer = const [],
    this.sections,
    this.sectionsShown,
  });

  /// Sin Viajes, el buscador abre un envío y lo dice.
  bool get _onlyParcels =>
      services.contains('delivery') && !services.contains('ride');

  bool get _hasPortada =>
      services.contains('restaurants') || services.contains('markets');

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

  Widget _noDestination(BuildContext context) {
    final text = PassengerPalette.text(context);
    final muted = PassengerPalette.muted(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
      child: Material(
        color: PassengerPalette.surface(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: PassengerPalette.border(context)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('passenger-home-no-destination'),
          onTap: onNoDestination,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: PassengerPalette.accentSoft(context),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.two_wheeler_rounded,
                        size: 20, color: PassengerPalette.accent(context)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pedir sin destino',
                          style: TextStyle(
                            color: text,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Un conductor cercano te recoge y acuerdan el viaje',
                          style: TextStyle(
                            color: muted,
                            fontSize: 12.5,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.chevron_right_rounded, size: 20, color: muted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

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
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _onlyParcels ? parcelWhereTo() : '¿A dónde vas?',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: text,
                        ),
                      ),
                    ),
                  ),
                  if (onWhen != null) ...[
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

  int get _tileCount =>
      services.length + soonServices.where((k) => !services.contains(k)).length;

  /// Con tres en la fila, el dibujo entero se achica en proporción.
  Widget _art(String key) => _tileCount == 3
      ? FittedBox(
          fit: BoxFit.fitWidth,
          child: SizedBox(width: 172, child: artBuilder(key)),
        )
      : artBuilder(key);

  Widget _tileName(String name, Color color) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          name,
          maxLines: 1,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      );

  Widget _tile(BuildContext context, String key) {
    final name = passengerServiceBarLabel(key) ?? key;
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
            // El dibujo trae su propia base gris.
            _art(key),
            const SizedBox(height: 6),
            _tileName(name, PassengerPalette.text(context)),
          ],
        ),
      ),
    );
  }

  Widget _soonTile(BuildContext context, String key) {
    final name = passengerServiceBarLabel(key) ?? key;
    return Semantics(
      key: ValueKey('passenger-soon-$key'),
      enabled: false,
      label: '$name, muy pronto',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            alignment: Alignment.topRight,
            children: [
              Opacity(opacity: .45, child: _art(key)),
              Container(
                margin: const EdgeInsets.all(4),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: PassengerPalette.accent(context),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Muy pronto',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: PassengerPalette.surface(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _tileName(name, PassengerPalette.muted(context)),
        ],
      ),
    );
  }

  List<Widget> _tiles(BuildContext context) => [
        for (final key in services) _tile(context, key),
        for (final key in soonServices)
          if (!services.contains(key)) _soonTile(context, key),
      ];

  Widget _services(BuildContext context, List<Widget> tiles) {
    // Tres caben en una fila, sin dejar un hueco.
    final columns = tiles.length == 3 ? 3 : 2;
    return Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
        child: Column(
          key: const ValueKey('passenger-home-services'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _title(context, 'Servicios'),
            for (var i = 0; i < tiles.length; i += columns) ...[
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var c = 0; c < columns; c++) ...[
                    if (c > 0) const SizedBox(width: 10),
                    Expanded(
                      child: i + c < tiles.length
                          ? tiles[i + c]
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final shown = sectionsShown;
    if (!_hasPortada || sections == null || shown == null) {
      return _page(context, pinned: false);
    }
    return ValueListenableBuilder<bool>(
      valueListenable: shown,
      builder: (context, pinned, _) => _page(context, pinned: pinned),
    );
  }

  Widget _page(BuildContext context, {required bool pinned}) {
    final tiles = _tiles(context);
    return Material(
      key: const ValueKey('passenger-home-view'),
      color: PassengerPalette.surface(context),
      child: SafeArea(
        bottom: false,
        child: CustomScrollView(
          // El título y el buscador se pintan antes que el mapa nativo de
          // «Cerca de ti»: en el simulador de un Mac con AMD, lo que se pinta
          // después y queda fuera del mapa no sale. Fijo arriba, el buscador
          // tiene que ir encima del contenido.
          paintOrder: pinned
              ? SliverPaintOrder.firstIsTop
              : SliverPaintOrder.lastIsTop,
          slivers: [
            SliverToBoxAdapter(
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
                  if (inProgress != null) inProgress!,
                ],
              ),
            ),
            if (pinned)
              PinnedHeaderSliver(
                child: ColoredBox(
                  color: PassengerPalette.surface(context),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _search(context),
                  ),
                ),
              )
            else
              SliverToBoxAdapter(child: _search(context)),
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (onNoDestination != null) _noDestination(context),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
                    child: Column(
                      children: [
                        for (final place in places) _place(context, place),
                      ],
                    ),
                  ),
                  for (final notice in notices)
                    Padding(padding: _side, child: notice),
                  // Con un solo servicio activo no hay nada que elegir.
                  if (tiles.length > 1) _services(context, tiles),
                  if (nearby != null) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                      child: _title(context, 'Cerca de ti'),
                    ),
                    Padding(padding: _side, child: nearby!),
                  ],
                  if (coverage != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                      child: coverage!,
                    ),
                  for (final item in footer)
                    Padding(padding: _side, child: item),
                  if (_hasPortada && sections != null) sections!,
                  SizedBox(height: passengerBarInset(context)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
