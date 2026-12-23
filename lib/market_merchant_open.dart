import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show
        PostgresChangeEvent,
        RealtimeChannel,
        RealtimeSubscribeStatus,
        SupabaseClient;

/// Textos del local cerrado (los usan listas, menú, carrito y checkout).
const String kMarketClosedBadge = 'Cerrado por el momento';
const String kMarketClosedNotice =
    'Este local está cerrado por el momento. Puedes ver el menú, pero no recibe pedidos ahora.';
const String kMarketClosedButton = 'Local cerrado';

/// Cerrado si el estado en vivo dice `false`; si el local no está en el estado
/// en vivo, se usa el `open_override` que llegó con la lista (`false` = cerrado,
/// nulo o `true` = abierto).
bool marketMerchantClosed(Map merchant, Map<String, bool> live) {
  final id = merchant['id']?.toString();
  if (id != null && live.containsKey(id)) return live[id] == false;
  return merchant['open_override'] == false;
}

/// Igual que [marketMerchantClosed] pero solo con el id (carrito, producto).
/// Si el estado en vivo no tiene el id, usa [openOverride] del detalle del
/// local cuando se tiene (`false` = cerrado).
bool marketMerchantIdClosed(
  String? id,
  Map<String, bool> live, {
  Object? openOverride,
}) {
  if (id == null) return false;
  if (live.containsKey(id)) return live[id] == false;
  return openOverride == false;
}

/// Mueve los locales cerrados al final conservando el orden entre iguales.
List<Map<String, dynamic>> marketClosedLast(
  List<Map<String, dynamic>> merchants,
  Map<String, bool> live,
) {
  final open = <Map<String, dynamic>>[];
  final closed = <Map<String, dynamic>>[];
  for (final m in merchants) {
    (marketMerchantClosed(m, live) ? closed : open).add(m);
  }
  return [...open, ...closed];
}

/// Estado en vivo de «abierto/cerrado» de los locales (tabla espejo
/// `marketplace_merchant_live`, la única legible por el cliente). Un solo canal
/// compartido; el inicio de Market lo enciende y lo apaga al salir.
class MarketMerchantLive {
  MarketMerchantLive._();

  static final ValueNotifier<Map<String, bool>> notifier =
      ValueNotifier<Map<String, bool>>(const <String, bool>{});

  static final StreamController<String> _changes =
      StreamController<String>.broadcast();

  /// Id del local que cambió (abierto/cerrado o métodos de pago). Llega vacío al
  /// conectar o reconectar: pudo haber cambios mientras no había señal.
  static Stream<String> get changes => _changes.stream;

  static RealtimeChannel? _channel;
  static SupabaseClient? _client;
  static int _users = 0;
  static int _generation = 0;
  // Ids con evento en vivo recibido durante una carga: ganan sobre la respuesta.
  static final Set<String> _eventIds = <String>{};

  static void _set(String id, bool open) {
    _eventIds.add(id);
    final next = Map<String, bool>.from(notifier.value);
    next[id] = open;
    notifier.value = next;
  }

  static DateTime? _lastErrorLoad;

  static Future<void> _load(SupabaseClient client) async {
    // Cada carga invalida a la anterior; los eventos en vivo llegados después
    // del inicio de ESTA carga (más nuevos que su respuesta) son los que ganan.
    final generation = ++_generation;
    _eventIds.clear();
    try {
      final rows = await client
          .from('marketplace_merchant_live')
          .select('merchant_id,is_open');
      // Se detuvo o hubo otra carga mientras esperaba: se ignora.
      if (generation != _generation || _channel == null) return;
      final next = <String, bool>{};
      for (final row in rows) {
        final id = row['merchant_id']?.toString();
        if (id != null) next[id] = row['is_open'] != false;
      }
      // Los eventos en vivo llegados durante la carga son más nuevos.
      for (final id in _eventIds) {
        final live = notifier.value[id];
        if (live != null) next[id] = live;
      }
      notifier.value = next;
    } catch (_) {
      // Sin la tabla o sin señal: se usa open_override de las listas.
    }
  }

  static void start(SupabaseClient client) {
    _users++;
    if (_channel != null) return;
    _client = client;
    _channel = client
        .channel('market-merchant-live')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'marketplace_merchant_live',
          callback: (payload) {
            final row = payload.newRecord;
            final id = row['merchant_id']?.toString();
            if (id != null) {
              _set(id, row['is_open'] != false);
              _changes.add(id);
            }
          },
        )
        .subscribe((status, _) {
          // Al conectar y al reconectar se vuelve a leer el estado completo.
          if (status == RealtimeSubscribeStatus.subscribed) {
            unawaited(_load(client));
            _changes.add('');
          } else if (status == RealtimeSubscribeStatus.channelError ||
              status == RealtimeSubscribeStatus.timedOut) {
            // Sin bucle: como máximo una carga cada ~10 s por estos estados.
            final now = DateTime.now();
            final last = _lastErrorLoad;
            if (last == null ||
                now.difference(last) >= const Duration(seconds: 10)) {
              _lastErrorLoad = now;
              unawaited(_load(client));
            }
          }
        });
    // Aunque Realtime nunca conecte, el estado se carga una vez al empezar.
    unawaited(_load(client));
  }

  static void stop() {
    if (_users > 0) _users--;
    if (_users > 0) return;
    final channel = _channel;
    final client = _client;
    _generation++;
    _eventIds.clear();
    _channel = null;
    _client = null;
    if (channel != null && client != null) {
      unawaited(client.removeChannel(channel));
    }
    notifier.value = const <String, bool>{};
  }
}

/// Atenúa la tarjeta del local cerrado y le pone la etiqueta; se puede tocar.
class MarketClosedDim extends StatelessWidget {
  final Map<String, dynamic> merchant;
  final Widget child;

  const MarketClosedDim({
    super.key,
    required this.merchant,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, bool>>(
      valueListenable: MarketMerchantLive.notifier,
      builder: (context, live, _) {
        if (!marketMerchantClosed(merchant, live)) return child;
        return Stack(
          children: [
            Opacity(opacity: 0.6, child: child),
            Positioned(
              left: 8,
              top: 8,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF111827),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    kMarketClosedBadge,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Aviso fijo de local cerrado (menú, carrito, checkout).
class MarketClosedNotice extends StatelessWidget {
  const MarketClosedNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Row(
        children: [
          Icon(Icons.storefront_rounded, color: Color(0xFF92400E)),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              kMarketClosedNotice,
              style: TextStyle(
                color: Color(0xFF92400E),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
