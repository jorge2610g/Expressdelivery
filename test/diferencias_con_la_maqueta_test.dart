import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File(path).readAsStringSync();

void main() {
  test('la app dice lo mismo que la maqueta', () {
    expect(
      _read('lib/express_account_pages.dart'),
      contains('Abre Perfil → Historial o la pestaña Historial.'),
    );
    final connected = _read('lib/connected_experience.dart');
    expect(connected, contains("const Text('Lugares guardados')"));
    expect(connected, isNot(contains("Text('Mis direcciones')")));
  });

  test('envío programado: título y texto de envío, minutos del ajuste', () {
    final home = _read('lib/video_style_home.dart');
    expect(home, contains("ride['service_mode'] == 'parcel'"));
    // La palabra sale de parcel_wording («mandado» en Panamá).
    expect(
      home,
      contains(RegExp(
          r"\? '\$\{parcelNounCap\(currency: ride\['currency'\]\)\} programado'\s*: 'Viaje programado'")),
    );
    expect(
      home,
      contains(RegExp(
          r"'Los repartidores recibirán tu \$\{parcelNoun[\s\S]{0,120}expressScheduledPublishLeadMinutes")),
    );
  });

  test('la maqueta del pasajero no promete «próximamente»', () {
    expect(
      _read('docs/maquetas/flujo-pasajero/generador/proto.py').toLowerCase(),
      isNot(contains('billetera próximamente')),
    );
  });
}
