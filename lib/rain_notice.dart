import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Aviso de lluvia en Trinidad, Beni. Solo informa: no cambia tarifas ni viajes.
const LatLng kTrinidadBeni = LatLng(-14.8333, -64.9);
const double kRainNoticeRadiusMeters = 40000;

class RainStatus {
  const RainStatus({required this.rainingNow, required this.rainSoon});
  final bool rainingNow;
  final bool rainSoon;

  static RainStatus? fromJson(Object? raw) {
    if (raw is! Map || raw['ok'] != true) return null;
    return RainStatus(rainingNow: raw['raining_now'] == true, rainSoon: raw['rain_soon'] == true);
  }
}

/// ¿Se muestra el aviso? Solo cerca de Trinidad y si llueve o va a llover.
bool shouldShowRainNotice(RainStatus? status, LatLng? position) {
  if (status == null || position == null) return false;
  if (!status.rainingNow && !status.rainSoon) return false;
  return const Distance().as(LengthUnit.Meter, position, kTrinidadBeni) <= kRainNoticeRadiusMeters;
}

String rainNoticeText(RainStatus status, {required bool driver}) {
  if (status.rainingNow) {
    return driver
        ? 'Está lloviendo en Trinidad. Maneja con precaución.'
        : 'Está lloviendo en Trinidad. Tu viaje puede demorar un poco.';
  }
  return 'Se espera lluvia pronto en Trinidad.';
}

class RainNoticeService {
  RainNoticeService._();
  static final RainNoticeService instance = RainNoticeService._();

  final ValueNotifier<RainStatus?> status = ValueNotifier<RainStatus?>(null);
  DateTime? _lastFetch;
  bool _loading = false;

  /// Consulta como máximo cada 10 minutos. Un fallo no muestra nada.
  Future<void> refresh() async {
    final last = _lastFetch;
    if (_loading || (last != null && DateTime.now().difference(last) < const Duration(minutes: 10))) return;
    _loading = true;
    try {
      final res = await Supabase.instance.client.functions.invoke('weather-rain');
      status.value = RainStatus.fromJson(res.data);
      _lastFetch = DateTime.now();
    } catch (_) {
      // Sin aviso si no se pudo consultar.
    } finally {
      _loading = false;
    }
  }
}

class RainNoticeBanner extends StatefulWidget {
  const RainNoticeBanner({super.key, required this.position, this.driver = false, this.margin = EdgeInsets.zero});
  final LatLng? position;
  final bool driver;
  final EdgeInsets margin;

  @override
  State<RainNoticeBanner> createState() => _RainNoticeBannerState();
}

class _RainNoticeBannerState extends State<RainNoticeBanner> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(RainNoticeService.instance.refresh());
    _timer = Timer.periodic(const Duration(minutes: 10), (_) => unawaited(RainNoticeService.instance.refresh()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<RainStatus?>(
      valueListenable: RainNoticeService.instance.status,
      builder: (context, status, _) {
        if (!shouldShowRainNotice(status, widget.position)) return const SizedBox.shrink();
        return Container(
          key: const Key('rain-notice'),
          margin: widget.margin,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: const Color(0xFFE8F1FF),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFB9D3FF)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.water_drop_rounded, size: 18, color: Color(0xFF1769E0)),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  rainNoticeText(status!, driver: widget.driver),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF12315F)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
