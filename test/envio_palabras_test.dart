import 'dart:io';

import 'package:expressdelivery/video_style_home.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('en un envío quien lo lleva es el repartidor', () {
    expect(rideWorkerLabel({'service_mode': 'parcel'}), 'repartidor');
    expect(rideWorkerLabel({'service_mode': 'taxi'}), 'conductor');
    expect(rideWorkerLabel(const {}), 'conductor');
  });

  test('la búsqueda y las ofertas no fijan «conductor»', () {
    final source = File('lib/video_style_home.dart').readAsStringSync();
    for (final text in [
      "'Buscando conductor'",
      'conductores están cerca',
      'Elige a tu conductor',
      'Elige a un conductor',
      'Entrega el paquete al conductor',
    ]) {
      expect(source, isNot(contains(text)));
    }
  });

  test('el mapa del origen de un envío habla del punto de recogida', () {
    final source = File('lib/location_picker.dart').readAsStringSync();
    expect(source, contains("'Fija el punto de recogida'"));
    expect(source, contains("'Confirmar punto de recogida'"));
    // Los dos caminos que abren el mapa para el origen lo avisan.
    expect('parcelPickup: widget.parcel'.allMatches(source).length, 2);
  });
}
