import 'package:expressdelivery/passenger_category_art.dart';
import 'package:expressdelivery/passenger_home_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> home(
    WidgetTester t,
    List<String> services, {
    List<String> soon = const [],
    double width = 390,
    double scale = 1,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 900);
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: PassengerHomeView(
        onSearch: () {},
        places: const [],
        services: services,
        soonServices: soon,
        onService: (_) {},
        artBuilder: (key) => PassengerCategoryArt(serviceKey: key),
      ),
    ));
    await t.pump();
    expect(t.takeException(), isNull);
  }

  Rect box(WidgetTester t, String key) => t.getRect(find.byKey(ValueKey(key)));
  double top(WidgetTester t, String key) =>
      box(t, 'passenger-service-$key').top;

  testWidgets('tres servicios van en una sola fila', (t) async {
    for (final (width, scale) in [(390.0, 1.0), (320.0, 1.0), (320.0, 2.0)]) {
      await home(t, ['ride', 'delivery', 'restaurants'],
          width: width, scale: scale);
      expect(top(t, 'delivery'), top(t, 'ride'));
      expect(top(t, 'restaurants'), top(t, 'ride'));
      expect(box(t, 'passenger-service-restaurants').right,
          lessThanOrEqualTo(width - 18));
    }
  });

  testWidgets('dos activos y uno «Muy pronto» también', (t) async {
    await home(t, ['ride', 'delivery'], soon: ['restaurants'], width: 320);
    expect(box(t, 'passenger-soon-restaurants').top, top(t, 'ride'));
  });

  testWidgets('con cuatro siguen de dos en dos', (t) async {
    await home(t, ['ride', 'delivery', 'restaurants', 'markets']);
    expect(top(t, 'delivery'), top(t, 'ride'));
    expect(top(t, 'restaurants'), greaterThan(top(t, 'ride')));
    expect(top(t, 'markets'), top(t, 'restaurants'));
  });

  testWidgets('sin Viajes el buscador habla de envíos', (t) async {
    await home(t, ['delivery', 'restaurants']);
    expect(find.text('¿A dónde enviamos?'), findsOneWidget);
    await home(t, ['ride', 'delivery', 'restaurants']);
    expect(find.text('¿A dónde vas?'), findsOneWidget);
    await home(t, ['restaurants', 'markets']);
    expect(find.text('¿A dónde vas?'), findsOneWidget);
  });
}
