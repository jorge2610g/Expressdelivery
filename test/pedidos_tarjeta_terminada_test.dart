import 'package:expressdelivery/widgets/express_trip_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget tarjeta({required bool fija}) => MaterialApp(
    home: Scaffold(
      body: ExpressTripCard(
        leading: const Icon(Icons.check_rounded),
        title: 'Pedido entregado',
        subtitle: 'Sabores del Puerto',
        expandable: !fija,
        details: const Text('Entrega completada'),
      ),
    ),
  );

  testWidgets('pedido terminado: sin manija y con el texto a la vista', (
    tester,
  ) async {
    await tester.pumpWidget(tarjeta(fija: true));
    expect(find.textContaining('Desliza'), findsNothing);
    expect(find.text('Entrega completada').hitTestable(), findsOneWidget);
  });

  testWidgets('por defecto la tarjeta sigue subiendo y bajando', (
    tester,
  ) async {
    await tester.pumpWidget(tarjeta(fija: false));
    expect(find.text('Desliza hacia arriba para ver más'), findsOneWidget);
    expect(find.text('Entrega completada').hitTestable(), findsNothing);
  });
}
