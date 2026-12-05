import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/map_vehicle_marker.dart';

void main() {
  test('cada servicio muestra su propio vehículo', () {
    expect(mapVehicleKind(vehicleType: 'car', category: 'standard'),
        MapVehicleKind.car);
    expect(mapVehicleKind(vehicleType: 'car', category: 'comfort'),
        MapVehicleKind.comfort);
    expect(mapVehicleKind(vehicleType: 'motorcycle', category: 'motorcycle'),
        MapVehicleKind.moto);
    expect(
        mapVehicleKind(
            vehicleType: 'motorcycle', category: 'motorcycle_comfort'),
        MapVehicleKind.motoPlus);
    expect(mapVehicleKind(vehicleType: 'motocar', category: 'motocar'),
        MapVehicleKind.motocar);
    final assets = {for (final k in MapVehicleKind.values) TopDownVehicle.assetFor(k)};
    expect(assets.length, 4, reason: 'auto, confort, moto y motocar tienen dibujo distinto');
  });

  testWidgets('todos los vehículos miden lo mismo de largo y son pequeños',
      (tester) async {
    for (final kind in MapVehicleKind.values) {
      await tester.pumpWidget(MaterialApp(
        home: Center(child: TopDownVehicle(kind: kind, width: 18)),
      ));
      final size = tester.getSize(find.byType(Image));
      final visible = size.height * TopDownVehicle.visibleHeightRatio(kind);
      expect(visible, closeTo(27 * 0.95, 0.6), reason: '$kind');
      expect(size.height, lessThan(32), reason: '$kind');
    }
  });

  testWidgets('el marcador genérico (radar, seguimiento) usa el mismo tamaño',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Center(child: ExpressMapVehicleMarker(vehicleType: 'car')),
    ));
    expect(find.byType(TopDownVehicle), findsOneWidget);
    expect(tester.getSize(find.byType(Image)).height, lessThan(32));
  });
}
