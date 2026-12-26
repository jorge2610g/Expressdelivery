import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'design/passenger_palette.dart';
import 'express_delivery_v2_page.dart' show marketOrderTrackingPage;
import 'map_vehicle_marker.dart';
import 'passenger_home_view.dart';
import 'passenger_in_progress.dart';
import 'passenger_nearby.dart' show PassengerCardMap;
import 'services/express_service.dart';

const String _body = 'Express todavía no tiene servicio donde estás.';

String _titleFor(bool noServices) =>
    noServices ? 'Aún no hay servicios aquí' : 'Aún no llegamos a esta zona';

ButtonStyle _primaryStyle() => FilledButton.styleFrom(
      backgroundColor: PassengerPalette.blue,
      foregroundColor: Colors.white,
      minimumSize: const Size.fromHeight(50),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      shape: const StadiumBorder(),
    );

/// El tamaño va en el texto para no perder la letra del tema.
Widget _label(String text, [FontWeight weight = FontWeight.w800]) => Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 15, fontWeight: weight),
    );

/// Aviso al querer pedir donde no hay servicio.
Future<void> showPassengerCoverageNotice(
  BuildContext context, {
  required bool noServices,
  required VoidCallback onChooseLocation,
}) async {
  final choose = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    barrierColor: const Color(0x59111827),
    backgroundColor: PassengerPalette.surface(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheet) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        key: const ValueKey('passenger-coverage-notice'),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: PassengerPalette.isDark(sheet)
                      ? PassengerPalette.border(sheet)
                      : PassengerPalette.fieldLine,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              _titleFor(noServices),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: PassengerPalette.text(sheet),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _body,
              style: TextStyle(
                fontSize: 14,
                color: PassengerPalette.muted(sheet),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              style: _primaryStyle(),
              onPressed: () => Navigator.pop(sheet, true),
              child: _label('Elegir otra ubicación'),
            ),
            const SizedBox(height: 4),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: PassengerPalette.accent(sheet),
                minimumSize: const Size.fromHeight(46),
              ),
              onPressed: () => Navigator.pop(sheet),
              child: _label('Entendido', FontWeight.w700),
            ),
          ],
        ),
      ),
    ),
  );
  if (choose == true) onChooseLocation();
}

/// El inicio de siempre cuando donde está no hay servicio: buscador, lugares y
/// el mapa con su punto. Sin servicios, cupones, publicidad, tarifas ni
/// conductores. Especificación: docs/maquetas/flujo-pasajero, 4.1.0b.
class PassengerOutsideCoverageHome extends StatefulWidget {
  final ExpressService service;
  final Widget? bell;
  final LatLng? position;
  final LatLng fallbackCenter;

  /// La zona tiene cobertura pero ningún servicio activo.
  final bool noServices;

  /// Se está volviendo a buscar la ubicación.
  final bool busy;

  /// Al cambiar se vuelven a leer los lugares guardados.
  final int revision;

  /// «En curso» del mapa, si ya está montado; si no, se consulta aquí.
  final Widget? inProgress;

  final VoidCallback onBlocked;
  final VoidCallback onChooseLocation;
  final VoidCallback onRefresh;

  /// Se llama solo cada tanto para pasar al inicio normal al llegar.
  final VoidCallback onRecheck;
  final VoidCallback onSavedPlaces;
  final ValueChanged<InProgressItem> onOpenTrip;

  const PassengerOutsideCoverageHome({
    super.key,
    required this.service,
    this.bell,
    required this.position,
    required this.fallbackCenter,
    this.noServices = false,
    this.busy = false,
    this.revision = 0,
    this.inProgress,
    required this.onBlocked,
    required this.onChooseLocation,
    required this.onRefresh,
    required this.onRecheck,
    required this.onSavedPlaces,
    required this.onOpenTrip,
  });

  @override
  State<PassengerOutsideCoverageHome> createState() =>
      _PassengerOutsideCoverageHomeState();
}

class _PassengerOutsideCoverageHomeState
    extends State<PassengerOutsideCoverageHome> {
  List<Map<String, dynamic>> _saved = const [];
  Map<String, dynamic>? _recent;
  PassengerInProgressController? _ownInProgress;
  late final Timer _recheck;

  @override
  void initState() {
    super.initState();
    if (widget.inProgress == null) {
      _ownInProgress =
          PassengerInProgressController(load: widget.service.activeServices);
    }
    _recheck = Timer.periodic(const Duration(seconds: 30), (_) {
      // Con la app en segundo plano no se consulta.
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) {
        widget.onRecheck();
      }
    });
    unawaited(_loadPlaces());
  }

  @override
  void didUpdateWidget(covariant PassengerOutsideCoverageHome old) {
    super.didUpdateWidget(old);
    if (old.revision != widget.revision) unawaited(_loadPlaces());
  }

  @override
  void dispose() {
    _recheck.cancel();
    _ownInProgress?.dispose();
    super.dispose();
  }

  Future<void> _loadPlaces() async {
    try {
      final saved = await widget.service.savedAddresses();
      if (!mounted) return;
      setState(() => _saved = saved);
    } catch (_) {
      // Sin señal quedan las filas «Agregar».
    }
    try {
      final rides = await widget.service.myRideRequests(limit: 10);
      if (!mounted) return;
      setState(() => _recent = passengerRecentRide(rides, _saved));
    } catch (_) {
      // Sin historial no hay fila de reciente.
    }
  }

  void _openItem(InProgressItem item) {
    if (item.kind != 'order') {
      widget.onOpenTrip(item);
      return;
    }
    unawaited(Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => marketOrderTrackingPage(
          service: widget.service,
          orderId: item.id,
          categoryKey: item.service,
        ),
      ),
    ));
  }

  Widget _card(BuildContext context) {
    final at = widget.position;
    return Column(
      key: const ValueKey('passenger-outside-coverage'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 178,
            child: PassengerCardMap(
              // Otra ubicación: el mapa vuelve a empezar centrado en ella.
              key: ValueKey(at),
              center: at ?? widget.fallbackCenter,
              markers: MarkerLayer(
                markers: [if (at != null) mapMeDotMarker(point: at)],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: PassengerPalette.surface(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: PassengerPalette.border(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  _titleFor(widget.noServices),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: PassengerPalette.text(context),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _body,
                style: TextStyle(
                  fontSize: 14,
                  color: PassengerPalette.muted(context),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                style: _primaryStyle(),
                onPressed: widget.onChooseLocation,
                child: _label('Elegir otra ubicación'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: PassengerPalette.text(context),
                  disabledForegroundColor: PassengerPalette.muted(context),
                  minimumSize: const Size.fromHeight(48),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  shape: const StadiumBorder(),
                  side: BorderSide(
                    color: PassengerPalette.isDark(context)
                        ? PassengerPalette.border(context)
                        : PassengerPalette.fieldLine,
                  ),
                ),
                onPressed: widget.busy ? null : widget.onRefresh,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.busy) ...[
                      SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: PassengerPalette.accent(context),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Flexible(child: _label('Actualizar', FontWeight.w700)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final own = _ownInProgress;
    return PassengerHomeView(
      bell: widget.bell,
      inProgress: widget.inProgress ??
          PassengerInProgressSection(controller: own!, onOpen: _openItem),
      onSearch: widget.onBlocked,
      places: passengerHomePlaces(
        saved: _saved,
        recent: _recent,
        onAdd: widget.onSavedPlaces,
        onPick: (_) => widget.onBlocked(),
      ),
      services: const [],
      onService: (_) {},
      artBuilder: (_) => const SizedBox.shrink(),
      coverage: _card(context),
    );
  }
}
