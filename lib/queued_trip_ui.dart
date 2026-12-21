import 'dart:async';

import 'package:flutter/material.dart';

import 'services/express_service.dart';

import 'design/express_tokens.dart';
const _qInk = ExpressColors.text;
const _qMuted = ExpressColors.textSoft;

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
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ]),
    );

/// Aviso del siguiente viaje ya reservado, sobre la tarjeta del viaje en curso.
/// La oferta en sí se muestra en la ventana completa de solicitudes. Si no hay
/// reserva, no ocupa lugar.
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
  Map<String, dynamic>? _queued;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(widget.pollInterval, (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await widget.service.driverQueuedOffer();
      if (!mounted) return;
      setState(() {
        _queued = data['queued'] is Map
            ? Map<String, dynamic>.from(data['queued'] as Map)
            : null;
      });
    } catch (_) {
      // Sin red: se conserva lo último visto y se reintenta.
    }
  }

  @override
  Widget build(BuildContext context) {
    final queued = _queued;
    if (queued == null) return const SizedBox.shrink();
    final name = (queued['passenger_first_name']?.toString() ?? '').trim();
    final fare = _qMoney(queued['proposed_fare'], queued['currency']);
    return Container(
      key: const ValueKey('queued-next'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ExpressColors.tile,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ExpressColors.blue),
      ),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: ExpressColors.tile,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.hourglass_top_rounded,
              color: ExpressColors.text, size: 22),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name.isEmpty ? 'Siguiente viaje' : 'Siguiente viaje · $name',
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w700, color: _qInk),
              ),
              Text('$fare · empieza al terminar este viaje',
                  style: const TextStyle(
                      fontSize: 11.5,
                      color: _qMuted,
                      fontWeight: FontWeight.w500)),
            ],
          ),
        ),
      ]),
    );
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
            ExpressColors.text),
        const SizedBox(height: 12),
        Text(
          eta == null ? 'Llega pronto' : 'Llega en ~$eta min',
          key: const ValueKey('queued-passenger-eta'),
          style: const TextStyle(
              fontSize: 18, fontWeight: FontWeight.w700, color: _qInk),
        ),
        const SizedBox(height: 2),
        Text(
          [if (name.isNotEmpty) name, if (sub.isNotEmpty) sub].join(' · '),
          style: const TextStyle(
              fontSize: 12.5, color: _qMuted, fontWeight: FontWeight.w500),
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
