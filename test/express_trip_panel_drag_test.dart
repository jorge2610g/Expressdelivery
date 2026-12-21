import 'package:expressdelivery/widgets/express_trip_card.dart';
import 'package:expressdelivery/widgets/express_trip_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Tarjeta del seguimiento del pedido sobre el mapa: se arrastra desde las
// etapas, baja entera y vuelve a subir (antes una hoja deslizable le robaba
// el gesto y, bajada del todo, ya no se podía subir).

const _stagesKey = ValueKey('etapas-del-pedido');

Widget _stages() => const Padding(
  key: _stagesKey,
  padding: EdgeInsets.only(top: 12),
  child: Row(
    children: [
      Expanded(child: Text('Pedido')),
      Expanded(child: Text('Preparando')),
      Expanded(child: Text('Repartidor')),
      Expanded(child: Text('En camino')),
      Expanded(child: Text('Entregado')),
    ],
  ),
);

Widget _page({
  required double detailsHeight,
  required double maxHeight,
  void Function(ScrollController scroll)? onScroll,
}) {
  return MaterialApp(
    home: Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(
            child: ColoredBox(key: ValueKey('mapa'), color: Colors.blueGrey),
          ),
          ExpressTripPanel(
            maxHeight: maxHeight,
            color: Colors.white,
            builder: (context, scroll) {
              onScroll?.call(scroll);
              return [
                ExpressTripCard(
                  scrollController: scroll,
                  leading: const CircleAvatar(radius: 20),
                  title: 'Repartidor camino al local',
                  subtitle: 'Moto · ABC123',
                  actions: [
                    ExpressTripQuickAction(
                      icon: Icons.chat_bubble_outline_rounded,
                      label: 'Chat',
                      onTap: () {},
                    ),
                  ],
                  belowActions: _stages(),
                  details: SizedBox(
                    height: detailsHeight,
                    child: const Text('Detalle del pedido'),
                  ),
                ),
              ];
            },
          ),
        ],
      ),
    ),
  );
}

double _cardHeight(WidgetTester tester) =>
    tester.getSize(find.byType(ExpressTripCard)).height;

void main() {
  testWidgets('la tarjeta sube y baja arrastrando desde las etapas', (
    tester,
  ) async {
    await tester.pumpWidget(_page(detailsHeight: 260, maxHeight: 560));
    await tester.pumpAndSettle();
    final closed = _cardHeight(tester);

    // Sube desde las etapas.
    await tester.drag(find.byKey(_stagesKey), const Offset(0, -320));
    await tester.pumpAndSettle();
    expect(_cardHeight(tester), closeTo(closed + 260, 1));

    // Baja entera desde las etapas.
    await tester.drag(find.byKey(_stagesKey), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(_cardHeight(tester), closeTo(closed, 1));
    // Sigue a la vista sobre el mapa, pegada abajo.
    final screen = tester.getSize(find.byKey(const ValueKey('mapa')));
    final card = tester.getRect(find.byType(ExpressTripCard));
    expect(card.top, lessThan(screen.height));
    expect(card.bottom, lessThanOrEqualTo(screen.height));
    expect(find.byKey(_stagesKey).hitTestable(), findsOneWidget);

    // Y vuelve a subir.
    await tester.drag(find.byKey(_stagesKey), const Offset(0, -320));
    await tester.pumpAndSettle();
    expect(_cardHeight(tester), closeTo(closed + 260, 1));
  });

  testWidgets('abierta y más alta que la pantalla, el arrastre llega al final', (
    tester,
  ) async {
    late ScrollController scroll;
    await tester.pumpWidget(
      _page(detailsHeight: 900, maxHeight: 500, onScroll: (s) => scroll = s),
    );
    await tester.pumpAndSettle();
    final closed = _cardHeight(tester);
    final title = find.text('Repartidor camino al local');

    await tester.drag(find.byKey(_stagesKey), const Offset(0, -950));
    await tester.pumpAndSettle();
    expect(_cardHeight(tester), closeTo(closed + 900, 1));
    expect(scroll.offset, 0);

    // Abierta del todo: arrastrar hacia arriba desplaza el panel.
    await tester.drag(title, const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(100));

    // Hacia abajo vuelve al inicio del panel sin cerrar la tarjeta...
    await tester.drag(find.text('Detalle del pedido'), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(scroll.offset, 0);
    expect(_cardHeight(tester), closeTo(closed + 900, 1));

    // ...y otro arrastre hacia abajo la cierra.
    await tester.drag(find.byKey(_stagesKey), const Offset(0, 950));
    await tester.pumpAndSettle();
    expect(_cardHeight(tester), closeTo(closed, 1));
  });
}
