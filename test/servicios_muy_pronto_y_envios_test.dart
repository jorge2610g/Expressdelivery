import 'dart:io';

import 'package:expressdelivery/passenger_home_view.dart';
import 'package:expressdelivery/passenger_service_bar.dart';
import 'package:expressdelivery/passenger_service_presentation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

List<Object?> _keys(Object? raw) =>
    expressParcelCardsFor(raw).map((c) => c['service_key']).toList();

void main() {
  test('Envíos muestra solo los vehículos activos de la ciudad', () {
    expect(_keys(['moto']), ['moto']);
    expect(_keys(['carga', 'moto']), ['moto', 'carga']);
    expect(_keys(const []), ['moto']);
    // Servidor anterior: no manda el dato.
    expect(_keys(null), ['moto', 'auto', 'carga']);
  });

  test('«Muy pronto» sale solo con ese estado en el panel', () {
    Map<String, dynamic> data(String restaurants, String markets) => {
          'landing': {
            'market_modules': {'restaurants': restaurants, 'markets': markets},
          },
        };
    expect(passengerSoonServicesOf(data('coming_soon', 'coming_soon')),
        ['restaurants', 'markets']);
    expect(passengerSoonServicesOf(data('active', 'hidden')), isEmpty);
    expect(passengerSoonServicesOf(const {}), isEmpty);
  });

  testWidgets('el recuadro «Muy pronto» se ve y no se puede abrir', (t) async {
    final opened = <String>[];
    await t.pumpWidget(MaterialApp(
      home: PassengerHomeView(
        whenLabel: 'Ahora',
        onWhen: () {},
        onSearch: () {},
        places: const [],
        services: const ['ride', 'delivery'],
        soonServices: const ['restaurants', 'markets'],
        onService: opened.add,
        artBuilder: (_) => const SizedBox(height: 40, width: 80),
      ),
    ));
    expect(find.text('Muy pronto'), findsNWidgets(2));
    await t.tap(find.text('Restaurante'));
    await t.tap(find.text('Súper'));
    expect(opened, isEmpty);
    await t.tap(find.text('Envíos'));
    expect(opened, ['delivery']);
  });

  test('el permiso de pedidos depende de Restaurante o Súper, no de Envíos',
      () {
    final sql = File('supabase/migrations/'
            '20261224010000_vehiculos_envio_y_permiso_pedidos.sql')
        .readAsStringSync();
    expect(sql, contains("when p_service_key='market' then"));
    expect(sql, contains("'parcel_vehicles', v_parcel"));
  });
}
