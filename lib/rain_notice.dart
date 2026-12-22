import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Aviso de lluvia en Trinidad, Beni. Solo informa: no cambia tarifas ni viajes.
const LatLng kTrinidadBeni = LatLng(-14.8333, -64.9);
const double kRainNoticeRadiusMeters = 40000;

/// Iquique (solo pruebas): lluvia simulada para cuentas de Prueba.
const LatLng kIquique = LatLng(-20.2141, -70.1524);

class RainStatus {
  const RainStatus({required this.rainingNow, required this.rainSoon});
  final bool rainingNow;
  final bool rainSoon;

  static RainStatus? fromJson(Object? raw) {
    if (raw is! Map || raw['ok'] != true) return null;
    return RainStatus(
      rainingNow: raw['raining_now'] == true,
      rainSoon: raw['rain_soon'] == true,
    );
  }
}

/// ¿Se muestra el aviso? Solo cerca de Trinidad y si llueve o va a llover.
bool shouldShowRainNotice(RainStatus? status, LatLng? position) {
  if (status == null || position == null) return false;
  if (!status.rainingNow && !status.rainSoon) return false;
  return const Distance().as(LengthUnit.Meter, position, kTrinidadBeni) <=
      kRainNoticeRadiusMeters;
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

  /// Lluvia simulada en Iquique (la base solo la confirma a cuentas de Prueba con el interruptor encendido).
  final ValueNotifier<bool> simulated = ValueNotifier<bool>(false);
  DateTime? _lastSim;

  Future<void> refreshSimulation(LatLng? position) async {
    if (position == null) return;
    if (const Distance().as(LengthUnit.Meter, position, kIquique) >
        kRainNoticeRadiusMeters) {
      if (simulated.value) simulated.value = false;
      return;
    }
    final last = _lastSim;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(minutes: 2))
      return;
    _lastSim = DateTime.now();
    try {
      final res = await Supabase.instance.client.rpc(
        'rain_simulation_iquique_v1',
        params: {'p_lat': position.latitude, 'p_lng': position.longitude},
      );
      simulated.value = res == true;
    } catch (_) {
      simulated.value = false;
    }
  }

  DateTime? _lastFetch;
  bool _loading = false;

  /// Consulta como máximo cada 10 minutos (cada minuto al volver a la app). Un fallo borra el aviso:
  /// nunca queda pegado un «está lloviendo» viejo.
  Future<void> refresh({bool force = false}) async {
    final last = _lastFetch;
    final minGap = force
        ? const Duration(minutes: 1)
        : const Duration(minutes: 10);
    if (_loading || (last != null && DateTime.now().difference(last) < minGap))
      return;
    _loading = true;
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'weather-rain',
      );
      status.value = RainStatus.fromJson(res.data);
      _lastFetch = DateTime.now();
    } catch (_) {
      // Sin aviso si no se pudo consultar.
      status.value = null;
    } finally {
      _loading = false;
    }
  }
}

class RainNoticeBanner extends StatefulWidget {
  const RainNoticeBanner({
    super.key,
    required this.position,
    this.driver = false,
    this.margin = EdgeInsets.zero,
  });
  final LatLng? position;
  final bool driver;
  final EdgeInsets margin;

  @override
  State<RainNoticeBanner> createState() => _RainNoticeBannerState();
}

class _RainNoticeBannerState extends State<RainNoticeBanner>
    with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Al volver a la app (el reloj de 10 minutos se pausa en segundo plano) se pide el estado de nuevo.
    if (state == AppLifecycleState.resumed) {
      unawaited(RainNoticeService.instance.refresh(force: true));
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(RainNoticeService.instance.refresh());
    unawaited(RainNoticeService.instance.refreshSimulation(widget.position));
    _timer = Timer.periodic(const Duration(minutes: 10), (_) {
      unawaited(RainNoticeService.instance.refresh());
      unawaited(RainNoticeService.instance.refreshSimulation(widget.position));
    });
  }

  @override
  void didUpdateWidget(covariant RainNoticeBanner old) {
    super.didUpdateWidget(old);
    if (old.position != widget.position) {
      unawaited(RainNoticeService.instance.refreshSimulation(widget.position));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: RainNoticeService.instance.simulated,
      builder: (context, simulated, _) => _build(context, simulated),
    );
  }

  Widget _build(BuildContext context, bool simulated) {
    return ValueListenableBuilder<RainStatus?>(
      valueListenable: RainNoticeService.instance.status,
      builder: (context, realStatus, _) {
        final pos = widget.position;
        final inIquique =
            simulated &&
            pos != null &&
            const Distance().as(LengthUnit.Meter, pos, kIquique) <=
                kRainNoticeRadiusMeters;
        final status = inIquique
            ? const RainStatus(rainingNow: true, rainSoon: true)
            : realStatus;
        if (!inIquique && !shouldShowRainNotice(status, widget.position))
          return const SizedBox.shrink();
        return Container(
          key: const Key('rain-notice'),
          margin: widget.margin,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: widget.driver
                ? const Color(0xFF0B3E91)
                : const Color(0xFFE8F1FF),
            borderRadius: BorderRadius.circular(widget.driver ? 20 : 14),
            border: widget.driver
                ? null
                : Border.all(color: const Color(0xFFB9D3FF)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.water_drop_rounded,
                size: 18,
                color: widget.driver ? Colors.white : const Color(0xFF1769E0),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  inIquique
                      ? 'Está lloviendo en Iquique (lluvia simulada de prueba).'
                      : rainNoticeText(status!, driver: widget.driver),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color:
                        widget.driver ? Colors.white : const Color(0xFF12315F),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Texto de la línea «Adicional por lluvia + Bs X» (sin mostrar el precio por km).
String rainSurchargeLabel(num amount) =>
    'Adicional por lluvia + Bs ${amount.toStringAsFixed(2)}';

/// Pide al servidor el adicional por lluvia de un viaje. 0 si no aplica o falla.
Future<double> fetchRainSurcharge({
  required double latitude,
  required double longitude,
  required double km,
}) async {
  try {
    final res = await Supabase.instance.client.rpc(
      'rain_surcharge_quote_v1',
      params: {'p_lat': latitude, 'p_lng': longitude, 'p_km': km},
    );
    if (res is Map) {
      final v = res['amount'];
      final n = v is num ? v.toDouble() : double.tryParse('$v');
      return n != null && n > 0 ? n : 0;
    }
  } catch (error) {
    debugPrint('Express rain surcharge quote failed: $error');
  }
  return 0;
}

/// Aviso antes de confirmar el viaje: «Adicional por lluvia + Bs X» y el total. No se ve si no aplica.
/// El servidor suma el adicional al crear el viaje; aquí solo se muestra.
class RainSurchargeNotice extends StatefulWidget {
  const RainSurchargeNotice({
    super.key,
    required this.latitude,
    required this.longitude,
    required this.km,
    required this.baseFare,
    required this.format,
  });
  final double? latitude;
  final double? longitude;
  final double? km;
  final num baseFare;
  final String Function(num) format;

  @override
  State<RainSurchargeNotice> createState() => _RainSurchargeNoticeState();
}

class _RainSurchargeNoticeState extends State<RainSurchargeNotice> {
  double _amount = 0;
  String _asked = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant RainSurchargeNotice old) {
    super.didUpdateWidget(old);
    _load();
  }

  Future<void> _load() async {
    final lat = widget.latitude, lng = widget.longitude, km = widget.km;
    if (lat == null || lng == null || km == null || km <= 0) {
      if (_amount != 0) setState(() => _amount = 0);
      return;
    }
    final key =
        '${lat.toStringAsFixed(3)}|${lng.toStringAsFixed(3)}|${km.toStringAsFixed(1)}';
    if (key == _asked) return;
    _asked = key;
    final amount = await fetchRainSurcharge(
      latitude: lat,
      longitude: lng,
      km: km,
    );
    if (!mounted || key != _asked) return;
    setState(() => _amount = amount);
  }

  @override
  Widget build(BuildContext context) {
    if (_amount <= 0) return const SizedBox.shrink();
    // Sin fondo: va sobre el mapa, junto a los km y minutos del viaje. El borde blanco suave la mantiene legible.
    const shadow = [
      Shadow(color: Colors.white, blurRadius: 4),
      Shadow(color: Colors.white, blurRadius: 4),
      Shadow(color: Colors.white, blurRadius: 8),
    ];
    return Container(
      key: const Key('rain-surcharge-notice'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '💧 Está lloviendo: se suma un adicional por lluvia para el conductor',
            style: TextStyle(
              fontSize: 12.5,
              color: Color(0xFF0B2A55),
              fontWeight: FontWeight.w800,
              shadows: shadow,
            ),
          ),
          Text(
            'Adicional por lluvia + ${widget.format(_amount)} · Total ${widget.format(widget.baseFare + _amount)}',
            style: const TextStyle(
              fontSize: 12.5,
              color: Color(0xFF0B2A55),
              fontWeight: FontWeight.w900,
              shadows: shadow,
            ),
          ),
        ],
      ),
    );
  }
}

/// Línea azul con la gota que se ve durante todo el viaje cuando hubo adicional por lluvia.
class RainSurchargeLine extends StatelessWidget {
  const RainSurchargeLine({
    super.key,
    required this.text,
    this.compact = false,
  });
  final String text;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: compact ? 6 : 8),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F1FB),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.water_drop, size: 18, color: Color(0xFF1565C0)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Color(0xFF0D3C73),
                fontWeight: FontWeight.w900,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
