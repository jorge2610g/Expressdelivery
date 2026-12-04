import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:expressdelivery/map_vehicle_marker.dart';

void main() {
  test('el servicio decide la silueta del vehículo', () {
    expect(mapVehicleKind(vehicleType: 'car', category: 'comfort'),
        MapVehicleKind.comfort);
    expect(mapVehicleKind(vehicleType: 'motorcycle'), MapVehicleKind.moto);
    expect(mapVehicleKind(vehicleType: 'motocar'), MapVehicleKind.motocar);
    expect(mapVehicleKind(vehicleType: 'car'), MapVehicleKind.car);
    expect(mapVehicleKind(category: 'motorcycle'), MapVehicleKind.moto);
    expect(mapVehicleKind(vehicleType: 'motorcycle', category: 'motorcycle_comfort'),
        MapVehicleKind.motoPlus);
  });

  test('los puntos de referencia llevan palito por defecto', () {
    const point = LatLng(-17.78, -63.18);
    final plain = mapPointMarker(
      point: point,
      width: 50,
      height: 50,
      classic: const SizedBox(),
      color: Colors.blue,
      label: 'A',
      stick: false,
    );
    final pin = mapPointMarker(
      point: point,
      width: 50,
      height: 50,
      classic: const SizedBox(),
      color: Colors.blue,
      label: 'A',
    );
    expect(plain.child, isA<SizedBox>());
    expect(pin.child, isA<CompactMapPin>());
  });

  testWidgets('vehículos y punto azul se dibujan sin palito', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            TopDownVehicle(kind: MapVehicleKind.car),
            TopDownVehicle(kind: MapVehicleKind.comfort),
            TopDownVehicle(kind: MapVehicleKind.moto),
          ],
        ),
      ),
    );
    expect(find.byType(CompactMapPin), findsNothing);
    final dot = mapMeDotMarker(
      point: const LatLng(-17.78, -63.18),
      headingDegrees: 90,
    );
    await tester.pumpWidget(MaterialApp(home: Center(child: dot.child)));
    await tester.pumpAndSettle();
    expect(find.byType(CompactMapPin), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
