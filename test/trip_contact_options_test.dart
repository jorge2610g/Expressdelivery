import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/trip_contact_options.dart';
import 'package:expressdelivery/trip_whatsapp.dart';

void main() {
  const allOn = TripContactSwitches(internet: true, phone: true, whatsapp: true);

  test('con todo encendido taxi muestra las tres opciones al llegar', () {
    expect(
      tripContactOptions(
          switches: allOn, status: 'driver_arriving', isParcel: false),
      TripContactOption.values,
    );
  });

  test('taxi en viaje: sin WhatsApp, quedan internet y normal', () {
    expect(
      tripContactOptions(
          switches: allOn, status: 'in_progress', isParcel: false),
      [TripContactOption.internet, TripContactOption.phone],
    );
  });

  test('envío en ruta de entrega sí ofrece WhatsApp', () {
    expect(
      tripContactOptions(
          switches: allOn, status: 'in_progress', isParcel: true),
      TripContactOption.values,
    );
  });

  test('cada interruptor apaga solo su opción', () {
    const noNet = TripContactSwitches(internet: false, phone: true, whatsapp: true);
    expect(
      tripContactOptions(
          switches: noNet, status: 'driver_waiting', isParcel: false),
      [TripContactOption.phone, TripContactOption.whatsapp],
    );
    const onlyWa = TripContactSwitches(internet: false, phone: false, whatsapp: true);
    expect(
      tripContactOptions(
          switches: onlyWa, status: 'driver_waiting', isParcel: false),
      [TripContactOption.whatsapp],
    );
  });

  test('destinatario de envío no recibe llamada por internet', () {
    expect(
      tripContactOptions(
          switches: allOn,
          status: 'in_progress',
          isParcel: true,
          toRecipient: true),
      [TripContactOption.phone, TripContactOption.whatsapp],
    );
  });

  test('sin opciones el botón desaparece', () {
    const off = TripContactSwitches(internet: false, phone: false, whatsapp: false);
    expect(
        tripContactButtonVisible(
            switches: off, status: 'driver_arriving', isParcel: false),
        isFalse);
    expect(
        tripContactButtonVisible(
            switches: allOn, status: 'completed', isParcel: false),
        isFalse);
  });

  test('fromSettings: claves reales; vacío = comportamiento previo', () {
    final s = TripContactSwitches.fromSettings({
      'zego_calls_enabled': true,
      'call_normal_enabled': false,
      'call_whatsapp_enabled': true,
    });
    expect([s.internet, s.phone, s.whatsapp], [true, false, true]);
    final empty = TripContactSwitches.fromSettings(const {});
    expect([empty.internet, empty.phone, empty.whatsapp], [false, true, true]);
    final missing = TripContactSwitches.fromSettings({'x': 1});
    expect([missing.internet, missing.phone, missing.whatsapp],
        [false, false, false]);
  });

  test('mensajes de envío', () {
    expect(
        parcelWhatsAppMessage(
            asDriver: true,
            toRecipient: true,
            status: 'in_progress',
            name: 'Ana'),
        contains('Voy en camino con tu envío'));
    expect(
        parcelWhatsAppMessage(
            asDriver: false, toRecipient: false, status: 'completed', name: ''),
        isNull);
  });
}
