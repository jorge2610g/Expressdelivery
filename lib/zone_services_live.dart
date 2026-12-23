import 'dart:async';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart'
    show
        PostgresChangeEvent,
        PostgresChangeFilter,
        PostgresChangeFilterType,
        RealtimeChannel,
        RealtimeSubscribeStatus,
        SupabaseClient;

/// Aviso en vivo de que se encendió o apagó un servicio en una ciudad (tabla
/// `zone_services_live`). Un solo canal compartido por las pantallas abiertas.
class ZoneServicesLive {
  ZoneServicesLive._();

  static final StreamController<String> _changes =
      StreamController<String>.broadcast();

  /// Id de la ciudad que cambió. Llega vacío al conectar o reconectar: pudo
  /// haber cambios mientras no había señal.
  static Stream<String> get changes => _changes.stream;

  static RealtimeChannel? _channel;
  static SupabaseClient? _client;
  static int _users = 0;
  static final Map<String, Timer> _pending = {};
  static final Random _random = Random();

  /// Junta los cambios seguidos del panel y reparte las consultas de los
  /// teléfonos en menos de un segundo.
  static void _notify(String zoneId) {
    _pending[zoneId]?.cancel();
    _pending[zoneId] = Timer(
      Duration(milliseconds: 200 + _random.nextInt(500)),
      () {
        _pending.remove(zoneId);
        _changes.add(zoneId);
      },
    );
  }

  static void start(SupabaseClient client, String channelName) {
    _users++;
    if (_channel != null) return;
    _client = client;
    _channel = client
        .channel('zone-services-live')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'zone_services_live',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'channel',
            value: channelName,
          ),
          callback: (payload) =>
              _notify(payload.newRecord['zone_id']?.toString() ?? ''),
        )
        .subscribe((status, _) {
          if (status == RealtimeSubscribeStatus.subscribed) _notify('');
        });
  }

  static void stop() {
    if (_users > 0) _users--;
    if (_users > 0) return;
    for (final timer in _pending.values) {
      timer.cancel();
    }
    _pending.clear();
    final channel = _channel;
    final client = _client;
    _channel = null;
    _client = null;
    if (channel != null && client != null) {
      unawaited(client.removeChannel(channel));
    }
  }
}

/// Qué hacer con la pantalla abierta cuando cambian los servicios de la ciudad.
enum ZoneServicesMove {
  /// Se queda donde está; solo se actualiza lo que se ve.
  stay,

  /// Vuelve al inicio: lo que miraba se apagó.
  leave,

  /// Hay un viaje, envío o búsqueda en curso: no se toca.
  keepService,
}

/// [viewing] es el servicio que se está viendo (`ride`, `delivery`,
/// `restaurants`, `markets`) o null en el inicio.
ZoneServicesMove zoneServicesMove({
  required String? viewing,
  required List<String> after,
  required bool serviceInProgress,
}) {
  final map = viewing != 'restaurants' && viewing != 'markets';
  if (map && serviceInProgress) return ZoneServicesMove.keepService;
  if (viewing != null && !after.contains(viewing)) {
    return ZoneServicesMove.leave;
  }
  return ZoneServicesMove.stay;
}
