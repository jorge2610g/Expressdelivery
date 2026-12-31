import 'parcel_wording.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import 'driver_portrait.dart';
import 'queued_trip_ui.dart';
import 'vehicle_color_badge.dart';
import 'services/express_service.dart';

/// Texto de la cuenta regresiva `00:15`.
String fixedDispatchClock(int seconds) {
  final s = seconds < 0 ? 0 : seconds;
  final mm = (s ~/ 60).toString().padLeft(2, '0');
  final ss = (s % 60).toString().padLeft(2, '0');
  return '$mm:$ss';
}

/// Búsqueda de conductor en un servicio de precio fijo: se ofrece el viaje al
/// conductor más cercano, uno por vez. Muestra quién está respondiendo, el
/// tiempo que le queda y, si nadie acepta, permite volver a buscar.
class FixedDispatchSearchCard extends StatefulWidget {
  const FixedDispatchSearchCard({
    super.key,
    required this.service,
    required this.ride,
    required this.onCancel,
    this.onExpired,
    this.onAdvanced,
    this.onQueuedChanged,
    this.queuedBuilder,
    this.onCurrentChanged,
    this.priceText,
  });

  /// Monto del precio fijo ya escrito con su moneda; null si no tiene.
  final String? priceText;

  final ExpressService service;
  final Map<String, dynamic> ride;
  final VoidCallback onCancel;

  /// Se llama cuando el pasajero no decidió a tiempo y el viaje se canceló solo:
  /// la pantalla vuelve al inicio.
  final VoidCallback? onExpired;

  /// Se llama en cuanto un conductor tomó el viaje: la pantalla del pasajero
  /// se actualiza al instante, sin esperar al sondeo general.
  final VoidCallback? onAdvanced;

  /// Avisa al mapa de la pantalla cuando el conductor reservado cambia de lugar
  /// (viaje en espera). Llega null cuando ya no hay reserva.
  final ValueChanged<Map<String, dynamic>?>? onQueuedChanged;

  /// Conductor al que se le ofrece el viaje ahora (con su posición), o null.
  /// Sirve para dibujarlo en el mapa mientras «piensa».
  final void Function(String rideId, Map<String, dynamic>? current)?
      onCurrentChanged;

  /// Si se da, el viaje en espera se muestra con esta vista (la misma tarjeta de
  /// un viaje normal) en lugar de la tarjeta sencilla.
  final Widget Function(Map<String, dynamic> queued)? queuedBuilder;

  @override
  State<FixedDispatchSearchCard> createState() =>
      _FixedDispatchSearchCardState();
}

class _FixedDispatchSearchCardState extends State<FixedDispatchSearchCard> {
  Timer? _poll;
  bool _advancedNotified = false;
  Timer? _clock;
  Map<String, dynamic> _state = const {};
  DateTime _deadline = DateTime.now().toUtc();
  int _secondsLeft = 0;
  // Segundos que tiene cada conductor (los fija el servidor; se toma el mayor visto).
  int _perDriverTotal = 30;
  // Minuto total de búsqueda (el servidor manda cuánto queda).
  DateTime? _windowEnd;
  int _windowLeft = 0;
  // Tiempo para decidir (seguir o cancelar) cuando terminaron los 3 minutos.
  static const int _decisionTotal = 30;
  DateTime? _decisionEnd;
  int _decisionLeft = _decisionTotal;
  bool _expiredNotified = false;
  bool _restarting = false;
  bool _failed = false;
  // Último conductor al que se le ofreció el viaje y, si dejó de estar
  // disponible, se muestra unos segundos como «no está disponible».
  Map<String, dynamic>? _lastCurrent;
  Map<String, dynamic>? _lost;
  DateTime? _lostUntil;
  static const Set<String> _searchingStatuses = {'pending', 'searching', 'offers_received'};

  String get _rideId => widget.ride['id']?.toString() ?? '';

  @override
  void initState() {
    super.initState();
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 1), (_) => _refresh());
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final left = _deadline.difference(DateTime.now().toUtc()).inSeconds;
      if (_decisionEnd != null) {
        final dl = _decisionEnd!.difference(DateTime.now().toUtc()).inSeconds;
        final d = dl < 0 ? 0 : dl;
        if (d != _decisionLeft) setState(() => _decisionLeft = d);
        if (d <= 0) _notifyExpired();
      }
      final windowLeft = _windowEnd == null
          ? 0
          : _windowEnd!.difference(DateTime.now().toUtc()).inSeconds;
      final w = windowLeft < 0 ? 0 : windowLeft;
      if (left != _secondsLeft || w != _windowLeft) {
        setState(() {
          _secondsLeft = left < 0 ? 0 : left;
          _windowLeft = w;
        });
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _clock?.cancel();
    super.dispose();
  }

  void _notifyExpired() {
    if (_expiredNotified) return;
    _expiredNotified = true;
    widget.onExpired?.call();
  }

  Future<void> _refresh() async {
    if (_rideId.isEmpty) return;
    try {
      final state = await widget.service.fixedDispatchState(_rideId);
      if (!mounted) return;
      final current = state['current'];
      final expiresAt = current is Map
          ? DateTime.tryParse(current['expires_at']?.toString() ?? '')?.toUtc()
          : null;
      final windowSeconds = (state['window_seconds_left'] as num?)?.toInt();
      final decisionSeconds = (state['decision_seconds_left'] as num?)?.toInt();
      final rideStatus = state['ride_status']?.toString();
      if (rideStatus == 'cancelled' || rideStatus == 'expired') {
        _notifyExpired();
      } else if (rideStatus != null &&
          rideStatus != 'pending' &&
          !_advancedNotified) {
        // 'driver_selected' u otro estado posterior: un conductor aceptó.
        _advancedNotified = true;
        widget.onAdvanced?.call();
      }
      final newCurrent = current is Map ? Map<String, dynamic>.from(current) : null;
      if (_lastCurrent != null &&
          _lastCurrent!['driver_id']?.toString() != newCurrent?['driver_id']?.toString() &&
          (rideStatus == null || _searchingStatuses.contains(rideStatus))) {
        _lost = _lastCurrent;
        _lostUntil = DateTime.now().add(const Duration(seconds: 4));
      }
      _lastCurrent = newCurrent;
      widget.onCurrentChanged?.call(
        _rideId,
        current is Map ? Map<String, dynamic>.from(current) : null,
      );
      widget.onQueuedChanged?.call(state['queued'] is Map
          ? Map<String, dynamic>.from(state['queued'] as Map)
          : null);
      setState(() {
        _state = state;
        _failed = false;
        _windowEnd = windowSeconds == null
            ? null
            : DateTime.now().toUtc().add(Duration(seconds: windowSeconds));
        _windowLeft = windowSeconds ?? 0;
        _decisionEnd = decisionSeconds == null
            ? null
            : DateTime.now().toUtc().add(Duration(seconds: decisionSeconds));
        _decisionLeft = decisionSeconds ?? _decisionTotal;
        if (expiresAt != null) {
          _deadline = expiresAt;
          final left = expiresAt.difference(DateTime.now().toUtc()).inSeconds;
          _secondsLeft = left < 0 ? 0 : left;
          if (_secondsLeft > _perDriverTotal) _perDriverTotal = _secondsLeft;
        } else {
          _secondsLeft = 0;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _restart() async {
    if (_restarting) return;
    setState(() => _restarting = true);
    try {
      await widget.service.restartFixedDispatch(_rideId);
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo volver a buscar. Inténtalo de nuevo.')),
      );
    } finally {
      if (mounted) setState(() => _restarting = false);
    }
  }

  /// Barra compacta: título, conductor con foto, vehículo y reloj grande a la
  /// derecha, la barra del turno del conductor y «Cancelar viaje» abajo.
  Widget _buildCompact({
    required Map<String, dynamic> shown,
    required String title,
    required String subtitle,
    required bool showLost,
    required bool showClock,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurface.withValues(alpha: .62);
    final amber = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFF79009)
        : const Color(0xFFB54708);
    final colorText = (shown['vehicle_color'] ?? '').toString().trim();
    final plate = (shown['vehicle_plate'] ?? '').toString().trim();
    final kind = shown['vehicle_type']?.toString() == 'car' ||
            shown['vehicle_type']?.toString() == 'xl'
        ? 'Auto'
        : 'Moto';
    final vehicleLabel = [
      colorText.isEmpty ? kind : '$kind ${colorText.toLowerCase()}',
      if (plate.isNotEmpty) plate.toUpperCase(),
    ].join(' · ');
    final dotColor =
        expressVehicleColorFromText(colorText) ?? const Color(0xFF98A2B3);
    final clockSeconds = _windowEnd != null ? _windowLeft : _secondsLeft;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title,
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: showLost ? amber : muted)),
        const SizedBox(height: 12),
        Opacity(
          opacity: showLost ? .55 : 1,
          child: Row(
            children: [
              ExpressDriverPortrait(
                key: ValueKey('fixed-${shown['driver_id']}'),
                driverId: shown['driver_id']?.toString(),
                approvedPath: shown['profile_photo_path']?.toString(),
                fallbackUrl: shown['avatar_url']?.toString(),
                radius: 25,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            '${shown['full_name'] ?? 'Conductor'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w800),
                          ),
                        ),
                        if (shown['rating'] != null) ...[
                          const SizedBox(width: 8),
                          const Icon(Icons.star_rounded,
                              size: 16, color: Color(0xFFFDB022)),
                          const SizedBox(width: 2),
                          Text((shown['rating'] as num).toStringAsFixed(2),
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: muted)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: dotColor,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white24),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(vehicleLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: muted)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (showClock)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(fixedDispatchClock(clockSeconds),
                      key: const ValueKey('fixed-window-clock'),
                      style: const TextStyle(
                          fontSize: 26, fontWeight: FontWeight.w800)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: showLost
              ? LinearProgressIndicator(
                  minHeight: 4,
                  color: amber,
                  backgroundColor: scheme.onSurface.withValues(alpha: .12))
              : LinearProgressIndicator(
                  value: _secondsLeft <= 0
                      ? 0
                      : (_secondsLeft / _perDriverTotal).clamp(0.0, 1.0),
                  minHeight: 4,
                ),
        ),
        const SizedBox(height: 10),
        Text(subtitle, style: TextStyle(fontSize: 13, color: muted)),
        Align(
          alignment: Alignment.centerRight,
          child: InkWell(
            onTap: widget.onCancel,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 2, 4),
              child: Text('Cancelar $_what',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            ),
          ),
        ),
        if (_failed)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text('Reconectando…', style: TextStyle(fontSize: 12)),
          ),
      ],
    );
  }

  bool get _parcel => widget.ride['service_mode'] == 'parcel';
  String get _who => _parcel ? 'repartidor' : 'conductor';
  String get _what => _parcel
      ? parcelNoun(currency: widget.ride['currency'])
      : 'viaje';

  @override
  Widget build(BuildContext context) {
    // Viaje en espera: un conductor aceptó mientras termina otro viaje.
    if (_state['queued'] is Map) {
      final builder = widget.queuedBuilder;
      if (builder != null) {
        return builder(Map<String, dynamic>.from(_state['queued'] as Map));
      }
      return PassengerQueuedTripCard(
        queued: Map<String, dynamic>.from(_state['queued'] as Map),
        onCancel: widget.onCancel,
      );
    }
    final current = _state['current'] is Map
        ? Map<String, dynamic>.from(_state['current'] as Map)
        : null;
    final exhausted = _state['exhausted'] == true && current == null;
    final showLost = !exhausted &&
        _lost != null &&
        _lostUntil != null &&
        DateTime.now().isBefore(_lostUntil!);
    final shown = showLost ? _lost : current;

    late final String title;
    late final String subtitle;
    if (exhausted) {
      // Terminaron los 3 minutos: el pasajero decide si sigue o cancela.
      title = '¿Seguimos buscando $_who?';
      subtitle = 'Pasaron 3 minutos y ningún $_who tomó tu $_what. '
          'Puedes buscar otros 3 minutos o cancelar el $_what.';
    } else if (showLost) {
      title = 'Este $_who no está disponible';
      subtitle = 'Ya estamos buscando otro $_who';
    } else if (current != null) {
      title = 'El $_who está respondiendo';
      subtitle = 'Tiene unos segundos para aceptar tu $_what';
    } else {
      // Nadie disponible por ahora: seguimos esperando a que se conecte alguien.
      title = 'Buscando $_who cerca de ti';
      subtitle = 'Te avisamos en cuanto un $_who tome tu $_what';
    }

    if (shown != null && !exhausted) {
      return _buildCompact(
        shown: shown,
        title: title,
        subtitle: subtitle,
        showLost: showLost,
        showClock: _windowEnd != null || current != null,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w900)),
            ),
            // El reloj de arriba es siempre el de los 3 minutos de búsqueda,
            // aunque cada conductor solo tenga unos segundos para responder.
            if (!exhausted && _windowEnd != null)
              Text(fixedDispatchClock(_windowLeft),
                  key: const ValueKey('fixed-window-clock'),
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800))
            else if (current != null)
              Text(fixedDispatchClock(_secondsLeft),
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800)),
          ],
        ),
        const SizedBox(height: 2),
        Text(subtitle, style: const TextStyle(fontSize: 12.5)),
        if (widget.priceText != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Precio fijo · ${widget.priceText}',
              key: const ValueKey('fixed-price'),
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ),
        if (shown != null && !exhausted) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              ExpressDriverPortrait(
                key: ValueKey('fixed-${shown['driver_id']}'),
                driverId: shown['driver_id']?.toString(),
                approvedPath: shown['profile_photo_path']?.toString(),
                fallbackUrl: shown['avatar_url']?.toString(),
                radius: 26,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${shown['full_name'] ?? 'Conductor'}'
                      '${shown['rating'] != null ? '  ★ ${(shown['rating'] as num).toStringAsFixed(2)}' : ''}',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    if ((shown['vehicle_summary'] ?? '').toString().isNotEmpty)
                      Text(shown['vehicle_summary'].toString(),
                          style: const TextStyle(fontSize: 12.5)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // La moto (o el auto) lleva el color que el conductor indicó.
              ExpressVehicleColorBadge(
                vehicleType: shown['vehicle_type']?.toString(),
                colorText: shown['vehicle_color']?.toString(),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: showLost
                ? const LinearProgressIndicator(minHeight: 5)
                : LinearProgressIndicator(
                    value: _secondsLeft <= 0
                        ? 0
                        : (_secondsLeft / _perDriverTotal).clamp(0.0, 1.0),
                    minHeight: 5,
                  ),
          ),
        ] else if (!exhausted) ...[
          const SizedBox(height: 12),
          const ClipRRect(child: LinearProgressIndicator(minHeight: 5)),
        ],
        if (exhausted) ...[
          Row(
            children: [
              const Icon(Icons.timer_outlined, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Se cancelará automáticamente en $_decisionLeft s',
                  key: const ValueKey('fixed-decision-countdown'),
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: (_decisionLeft / _decisionTotal).clamp(0.0, 1.0),
              minHeight: 5,
            ),
          ),
        ],
        if (_failed)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Reconectando…', style: TextStyle(fontSize: 12)),
          ),
        const SizedBox(height: 12),
        if (exhausted)
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _restarting ? null : _restart,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(_restarting ? 'Buscando…' : 'Seguir buscando'),
            ),
          ),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: widget.onCancel,
            icon: const Icon(Icons.close_rounded, size: 18),
            label: Text('Cancelar $_what'),
          ),
        ),
      ],
    );
  }
}
