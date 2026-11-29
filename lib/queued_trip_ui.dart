import 'dart:async';

import 'package:flutter/material.dart';

import 'services/express_service.dart';

const _qBlue = Color(0xFF2E6BFF);
const _qInk = Color(0xFF101828);
const _qMuted = Color(0xFF667085);

String _qMoney(Object? amount, Object? currency) {
  final code = (currency?.toString() ?? 'BOB').toUpperCase();
  final value = amount is num ? amount.toDouble() : double.tryParse('$amount');
  final prefix = code == 'BOB' ? 'Bs' : (code == 'CLP' ? r'$' : code);
  if (value == null) return '$prefix -';
  final decimals = value == value.roundToDouble() ? 0 : 2;
  return '$prefix ${value.toStringAsFixed(decimals)}';
}

Widget _qChip(IconData icon, String text, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ),
      ]),
    );

Widget _qRow(IconData icon, String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Icon(icon, size: 18, color: _qMuted),
        const SizedBox(width: 10),
        Expanded(
          child: Text(label,
              style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF475467),
                  fontWeight: FontWeight.w600)),
        ),
        Text(value,
            style: const TextStyle(
                fontSize: 13.5, fontWeight: FontWeight.w900, color: _qInk)),
      ]),
    );

/// Oferta de «viaje en espera» para el conductor que está por dejar a su
/// pasajero, y aviso del siguiente viaje ya reservado. Se muestra sobre la
/// tarjeta del viaje en curso. Si no hay nada, no ocupa lugar.
class DriverQueuedTripPanel extends StatefulWidget {
  const DriverQueuedTripPanel({
    super.key,
    required this.service,
    this.pollInterval = const Duration(seconds: 4),
  });

  final ExpressService service;
  final Duration pollInterval;

  @override
  State<DriverQueuedTripPanel> createState() => _DriverQueuedTripPanelState();
}

class _DriverQueuedTripPanelState extends State<DriverQueuedTripPanel> {
  Timer? _poll;
  Timer? _clock;
  Map<String, dynamic>? _offer;
  Map<String, dynamic>? _queued;
  DateTime _deadline = DateTime.now().toUtc();
  int _left = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(widget.pollInterval, (_) => _load());
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _offer == null) return;
      final left = _deadline.difference(DateTime.now().toUtc()).inSeconds;
      setState(() => _left = left < 0 ? 0 : left);
      if (left <= 0) _load();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await widget.service.driverQueuedOffer();
      if (!mounted) return;
      final offer = data['offer'] is Map
          ? Map<String, dynamic>.from(data['offer'] as Map)
          : null;
      final queued = data['queued'] is Map
          ? Map<String, dynamic>.from(data['queued'] as Map)
          : null;
      setState(() {
        _offer = offer;
        _queued = queued;
        if (offer != null) {
          final secs = (offer['seconds_left'] as num?)?.toInt() ?? 0;
          _deadline = DateTime.now().toUtc().add(Duration(seconds: secs));
          _left = secs;
        }
      });
    } catch (_) {
      // Sin red: se conserva lo último visto y se reintenta.
    }
  }

  Future<void> _accept() async {
    final offer = _offer;
    if (offer == null || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.service
          .acceptQueuedDispatch(offer['ride_request_id'].toString());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Viaje en espera confirmado. Empieza al terminar el actual.'),
      ));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              e.toString().replaceAll('PostgrestException', '').contains('cerca')
                  ? 'Ya no estás cerca de tu destino para tomar este viaje.'
                  : 'No se pudo aceptar el viaje en espera.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
      await _load();
    }
  }

  Future<void> _decline() async {
    final offer = _offer;
    if (offer == null || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.service
          .declineFixedDispatch(offer['ride_request_id'].toString());
    } catch (_) {}
    if (mounted) setState(() => _busy = false);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final offer = _offer;
    final queued = _queued;
    if (offer == null && queued == null) return const SizedBox.shrink();
    if (offer != null && _left > 0) {
      final fare = _qMoney(offer['proposed_fare'], offer['currency']);
      final km = (offer['pickup_km_from_destination'] as num?)?.toDouble();
      final route = (offer['route_distance_km'] as num?)?.toDouble();
      return Container(
        key: const ValueKey('queued-offer'),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF7F9FC),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFD0D5DD)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _qChip(Icons.flag_rounded,
                'Estás por dejar a tu pasajero: puedes tomar un viaje en espera',
                const Color(0xFF0B7FA8)),
            const SizedBox(height: 10),
            Row(children: [
              const Expanded(
                child: Text('Viaje en espera',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: _qInk)),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3F2),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text('$_left s',
                    key: const ValueKey('queued-offer-seconds'),
                    style: const TextStyle(
                        color: Color(0xFFD92D20),
                        fontWeight: FontWeight.w900)),
              ),
            ]),
            const SizedBox(height: 2),
            const Text('Empieza cuando dejes a tu pasajero actual.',
                style: TextStyle(
                    fontSize: 12.5,
                    color: _qMuted,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            _qRow(Icons.payments_rounded, 'Precio fijo', fare),
            if (km != null)
              _qRow(Icons.my_location_rounded, 'Recogida desde tu destino',
                  '${km.toStringAsFixed(1)} km'),
            if (route != null)
              _qRow(Icons.route_rounded, 'Recorrido del viaje',
                  '${route.toStringAsFixed(1)} km'),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : _decline,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Text('Rechazar'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: _busy ? null : _accept,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    backgroundColor: _qBlue,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Text('Aceptar en espera'),
                ),
              ),
            ]),
          ],
        ),
      );
    }
    if (queued != null) {
      final name = (queued['passenger_first_name']?.toString() ?? '').trim();
      final fare = _qMoney(queued['proposed_fare'], queued['currency']);
      return Container(
        key: const ValueKey('queued-next'),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFAEB),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFFEDF89)),
        ),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFFFEF0C7),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.hourglass_top_rounded,
                color: Color(0xFFB54708), size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? 'Siguiente viaje' : 'Siguiente viaje · $name',
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w900, color: _qInk),
                ),
                Text('$fare · empieza al terminar este viaje',
                    style: const TextStyle(
                        fontSize: 11.5,
                        color: _qMuted,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ]),
      );
    }
    return const SizedBox.shrink();
  }
}

/// Tarjeta del pasajero cuyo conductor aceptó el viaje mientras termina otro.
class PassengerQueuedTripCard extends StatelessWidget {
  const PassengerQueuedTripCard({
    super.key,
    required this.queued,
    required this.onCancel,
  });

  final Map<String, dynamic> queued;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final name = (queued['full_name']?.toString() ?? '').trim();
    final vehicle = [
      queued['vehicle_color']?.toString(),
      queued['vehicle_summary']?.toString(),
    ].where((e) => e != null && e.trim().isNotEmpty).map((e) => e!.trim());
    final plate = queued['vehicle_plate']?.toString().trim() ?? '';
    final sub = [
      if (vehicle.isNotEmpty) vehicle.first,
      if (plate.isNotEmpty) plate,
    ].join(' · ');
    final eta = (queued['eta_minutes'] as num?)?.toInt();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _qChip(Icons.hourglass_top_rounded,
            'Tu conductor está dejando a otro pasajero',
            const Color(0xFFB54708)),
        const SizedBox(height: 12),
        Text(
          eta == null ? 'Llega pronto' : 'Llega en ~$eta min',
          key: const ValueKey('queued-passenger-eta'),
          style: const TextStyle(
              fontSize: 18, fontWeight: FontWeight.w900, color: _qInk),
        ),
        const SizedBox(height: 2),
        Text(
          [if (name.isNotEmpty) name, if (sub.isNotEmpty) sub].join(' · '),
          style: const TextStyle(
              fontSize: 12.5, color: _qMuted, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        const Text(
          'Ya va en camino hacia tu ubicación apenas termine. '
          'Puedes cancelar sin costo mientras espera.',
          style: TextStyle(
              fontSize: 12,
              color: _qMuted,
              height: 1.35,
              fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: onCancel,
            icon: const Icon(Icons.close_rounded, size: 18),
            label: const Text('Cancelar viaje'),
          ),
        ),
      ],
    );
  }
}
