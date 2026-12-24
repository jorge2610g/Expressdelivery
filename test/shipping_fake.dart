/// Servidor de envíos de mentira, con los datos de la maqueta (J1–J20).
library;

import 'package:expressdelivery/shipping_data.dart';
import 'package:latlong2/latlong.dart';

const fakeProfile = <String, dynamic>{
  'name': 'Envíos Rápidos Trinidad',
  'role': 'owner',
  'category_key': 'companies',
  'courier_mode': 'courier',
  'courier_pricing': 'distance',
  'currency': 'BOB',
  'country_code': 'BO',
  'latitude': -14.8333,
  'longitude': -64.9,
  'address': 'Av. 6 de Agosto 245, Trinidad',
};

final fakeNow = DateTime(2026, 12, 23, 14, 5);

String _at(String hhmm, [int plus = 0, int day = 23]) {
  final p = hhmm.split(':').map(int.parse).toList();
  return DateTime(2026, 12, day, p[0], p[1] + plus).toIso8601String();
}

const _origins = [
  ('Oficina central', 'Av. 6 de Agosto 245, Trinidad', 'Carla Suárez Melgar',
      '+591 712 45890', -14.8333, -64.9000),
  ('Bodega', 'Calle Cochabamba 512, Trinidad', 'Jorge Méndez Vaca', '+591 763 11024',
      -14.8390, -64.9070),
];

const _drivers = {
  'Carlos Pinto': ('+591 700 40121', 4.9, 'Roja Honda CB125', '4821 KTR'),
  'Luis Melgar': ('+591 721 55890', 4.8, 'Negra Yamaha YBR125', '3307 LPN'),
  'Ana Justiniano': ('+591 763 90417', 5.0, 'Azul Suzuki GN125', '2954 HDE'),
};

// número, destinatario, teléfono, etapa, dirección, qué es, tamaño, quién paga, km,
// hora, repartidor, origen, valor, día.
const _list = [
  (1042, 'María Fernanda Suárez Roca', '+591 721 30455', 'searching',
      'Calle La Paz 330, Trinidad', 'Documentos del contrato', 'small', 'company', 2.1,
      '14:02', '', 0, 0, 23),
  (1041, 'Luis Alberto Vaca Díez', '+591 734 88120', 'accepted',
      'Av. Panamericana 850, Trinidad', 'Repuesto de motor', 'medium', 'recipient', 3.4,
      '13:48', 'Carlos Pinto', 1, 180, 23),
  (1040, 'Elena Pizarro Moreno', '+591 768 20931', 'in_progress',
      'Av. Cipriano Barace 74, Trinidad', 'Ropa (2 prendas)', 'medium', 'company', 2.6,
      '13:10', 'Carlos Pinto', 0, 0, 23),
  (1039, 'Pedro Rojas Arteaga', '+591 700 51288', 'driver_waiting',
      'Calle Santa Cruz 219, Trinidad', 'Caja de medicamentos', 'large', 'company', 1.8,
      '13:31', 'Luis Melgar', 1, 0, 23),
  (1038, 'Paula Núñez Ortiz', '+591 715 66043', 'completed',
      'Calle Nicolás Suárez 405, Trinidad', 'Celular reparado', 'medium', 'recipient', 2.9,
      '11:05', 'Luis Melgar', 0, 350, 23),
  (1037, 'Diego Soto Antelo', '+591 729 14877', 'completed',
      'Av. 18 de Noviembre 92, Trinidad', 'Factura firmada', 'small', 'company', 1.2,
      '10:42', 'Ana Justiniano', 0, 0, 23),
  (1036, 'Carla Roca Guardia', '+591 761 90312', 'completed',
      'Calle Manuel Limpias 150, Trinidad', 'Zapatos', 'medium', 'recipient', 3.1, '10:15',
      'Carlos Pinto', 1, 220, 23),
  (1035, 'Tomás Vera Callaú', '+591 733 47009', 'completed', 'Av. Bolívar 610, Trinidad',
      'Llaves', 'small', 'company', 2.2, '09:30', 'Ana Justiniano', 0, 0, 23),
  (1034, 'Rosa Díaz Ribera', '+591 710 28456', 'completed', 'Calle 9 de Abril 88, Trinidad',
      'Torta en caja', 'large', 'company', 4.0, '08:50', 'Luis Melgar', 1, 0, 23),
  (1033, 'Iván Lazo Parada', '+591 722 07519', 'cancelled', 'Calle Sucre 45, Trinidad',
      'Catálogos', 'large', 'company', 2.0, '17:20', '', 0, 0, 22),
];

class FakeShipping {
  FakeShipping({this.live = true});

  bool live;
  final calls = <(String, Map<String, dynamic>)>[];
  final opened = <Uri>[];
  bool empty = false;
  Object? failList;
  Future<void>? holdCreate;
  final stages = <int, String>{};

  List<Map<String, dynamic>> addresses = [
    for (final (i, o) in _origins.indexed)
      {
        'id': 'd$i', 'title': o.$1, 'address': o.$2, 'contact': o.$3, 'phone': o.$4,
        'lat': o.$5, 'lng': o.$6, 'is_default': i == 0,
      },
  ];

  Iterable<Map<String, dynamic>> calledWith(String fn) =>
      [for (final c in calls) if (c.$1 == fn) c.$2];

  ShippingDeps deps({bool tiles = false}) => ShippingDeps(
        tiles: tiles,
        rpc: rpc,
        now: () => fakeNow,
        userId: () => 'me',
        email: () => 'envios@ejemplo.bo',
        route: (a, b) async => (
          points: [a, LatLng(a.latitude, b.longitude), b],
          meters: 2100.0,
          seconds: 480.0,
        ),
        search: (q, country, near) async =>
            [
          (
            label: q == 'Panamericana' ? 'Av. Panamericana 850, Trinidad' : q,
            latitude: -14.82,
            longitude: -64.89
          )
        ],
        reverse: (p, c) async => 'Av. Panamericana 850, Trinidad',
        messages: (trip) => Stream.value([
          {'sender_id': 'x', 'body': 'Ya recogí el paquete, voy en camino.'},
          {'sender_id': 'me', 'body': 'Gracias. Toca el timbre dos veces.'},
        ]),
        sendMessage: (trip, body) async => calls.add(('send', {'body': body})),
        proofUrl: (path) async => 'https://example.invalid/foto.jpg',
        open: (uri) async {
          opened.add(uri);
          return true;
        },
      );

  Map<String, dynamic> _row(int i) {
    final r = _list[i];
    final stage = stages[r.$1] ?? r.$4;
    return {
      'id': 's${r.$1}',
      'code': 'EN-${r.$1}',
      'ride_request_id': 'r${r.$1}',
      'created_at': _at(r.$10, 0, r.$14),
      'stage': stage,
      'recipient_name': r.$2,
      'recipient_phone': r.$3,
      'dest_address': r.$5,
      'description': r.$6,
      'size': r.$7,
      'payer': r.$8,
      'package_value': r.$13 == 0 ? null : r.$13,
      'fee': (10 + r.$9).round(),
      'currency': 'BOB',
      'distance_km': r.$9,
      'origin_title': _origins[r.$12].$1,
      'driver_name': r.$11.isEmpty ? null : r.$11,
      'expires_at': fakeNow.add(const Duration(seconds: 84)).toIso8601String(),
      if (stage == 'completed') 'delivered_at': _at(r.$10, 31),
    };
  }

  Map<String, dynamic> detail(String id) {
    final i = _list.indexWhere((r) => 's${r.$1}' == id);
    final r = _list[i];
    final row = _row(i);
    final stage = row['stage'] as String;
    final o = _origins[r.$12];
    final d = _drivers[r.$11];
    final n = switch (stage) {
      'accepted' => 2,
      'driver_waiting' => 3,
      'in_progress' => 4,
      'completed' => 5,
      _ => 1,
    };
    const keys = ['requested', 'assigned', 'arrived_pickup', 'picked_up', 'delivered'];
    const plus = [0, 2, 10, 13, 31];
    final active = const ['accepted', 'driver_waiting', 'in_progress'].contains(stage);
    return {
      ...row,
      'dest_reference': r.$1 == 1041 ? 'Portón verde, frente a la cancha' : null,
      'notes': r.$1 == 1041 ? 'Tocar el timbre dos veces' : null,
      'origin': {
        'title': o.$1, 'address': o.$2, 'contact': o.$3, 'phone': o.$4, //
        'lat': o.$5, 'lng': o.$6,
      },
      'dest': {'address': r.$5, 'lat': -14.8210, 'lng': -64.8890},
      'events': [
        for (var k = 0; k < n; k++) {'key': keys[k], 'at': _at(r.$10, plus[k], r.$14)},
        if (stage == 'cancelled') {'key': 'cancelled', 'at': _at(r.$10, 2, r.$14)},
      ],
      'driver': d == null
          ? null
          : {
              'name': r.$11, 'phone': active ? d.$1 : null, 'rating': d.$2,
              'vehicle': d.$3, 'vehicle_type': 'motorcycle', 'plate': d.$4,
            },
      // 1037: no pudo tomar la de recogida. 1035: app anterior, sin fotos.
      'photos': r.$1 == 1035
          ? <String, dynamic>{}
          : {
              if (stage == 'in_progress' || stage == 'completed')
                'pickup': r.$1 == 1037
                    ? {'at': _at(r.$10, 13), 'skip_reason': 'La cámara no funciona'}
                    : {'path': 'pickup/$id.jpg', 'at': _at(r.$10, 13)},
              if (stage == 'completed')
                'delivery': {'path': 'delivery/$id.jpg', 'at': _at(r.$10, 31)},
            },
      'cancel_reason': stage == 'cancelled' ? 'El destinatario pidió otro día.' : null,
      'can_cancel': stage == 'searching',
      'can_share': active,
      'can_chat': active,
      'trip_id': d == null ? null : 't${r.$1}',
    };
  }

  Future<dynamic> rpc(String fn, Map<String, dynamic> p) async {
    calls.add((fn, p));
    switch (fn) {
      case 'merchant_shipments_v1':
        if (failList != null) throw failList!;
        return {
          'items': empty ? <dynamic>[] : [for (var i = 0; i < _list.length; i++) _row(i)],
          'has_more': false,
        };
      case 'merchant_shipment_detail_v1':
        return detail('${p['p_id']}');
      case 'merchant_shipment_addresses_v1':
        return {'items': addresses};
      case 'merchant_shipment_address_save_v1':
        final a = Map<String, dynamic>.from(p['p'] as Map);
        addresses = [
          for (final x in addresses)
            if (x['id'] != a['id']) x,
          {...a, 'id': a['id'] ?? 'nueva'},
        ];
        return {'items': addresses};
      case 'merchant_shipment_address_delete_v1':
        addresses = [for (final x in addresses) if (x['id'] != p['p_id']) x];
        return {'items': addresses};
      case 'merchant_shipment_quote_v1':
        return {'fee': (10 + (p['p_distance_km'] as num)).round(), 'currency': 'BOB'};
      case 'merchant_shipment_create_v1':
        await holdCreate;
        return {'ok': true, 'id': 's1042', 'code': 'EN-1042', 'fee': 12, 'currency': 'BOB'};
      case 'merchant_shipment_report_v1':
        return {
          'currency': 'BOB',
          'totals': {
            'shipments': 214, 'delivered': 205, 'cancelled': 9, 'no_driver': 0,
            'spend': 1684, 'avg_delivery_minutes': 32, 'completed_pct': 96,
          },
          'series': [
            for (var i = 0; i < 30; i++)
              {
                'day': DateTime(2026, 11, 24 + i).toIso8601String().substring(0, 10),
                'shipments': 2 + (i * 7) % 6 + (i == 24 ? 5 : 0),
              },
          ],
        };
      case 'marketplace_courier_live_enabled_v1':
        return live;
      case 'marketplace_courier_live_v1':
        if (!live) return {'feature_enabled': false, 'active': false};
        return {
          'feature_enabled': true, 'active': true,
          'driver_latitude': -14.8275, 'driver_longitude': -64.8950,
          'store_latitude': -14.8333, 'store_longitude': -64.9,
          'destination_latitude': -14.8210, 'destination_longitude': -64.8890,
        };
      case 'marketplace_merchant_cancel_courier':
        stages[1042] = 'cancelled';
        return {'ok': true};
      case 'marketplace_merchant_share_courier':
        return {'token': 'tok123'};
    }
    throw StateError('RPC no prevista: $fn');
  }
}
