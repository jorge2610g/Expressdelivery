import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/trip_whatsapp.dart';

void main() {
  test('solo hay WhatsApp en camino o ya afuera, y no en envíos', () {
    expect(tripWhatsAppAvailable(status: 'driver_arriving', isParcel: false), isTrue);
    expect(tripWhatsAppAvailable(status: 'driver_waiting', isParcel: false), isTrue);
    expect(tripWhatsAppAvailable(status: 'in_progress', isParcel: false), isFalse);
    expect(tripWhatsAppAvailable(status: 'driver_arriving', isParcel: true), isFalse);
  });

  test('mensajes del conductor según la etapa', () {
    expect(
      tripWhatsAppMessage(asDriver: true, status: 'driver_arriving', name: 'Carlos'),
      'Hola, buenas, soy Carlos, tu conductor. Ya estoy en camino.',
    );
    expect(
      tripWhatsAppMessage(asDriver: true, status: 'driver_waiting', name: 'Carlos'),
      'Hola, buenas, soy Carlos, tu conductor. Estoy en tu ubicación.',
    );
    expect(tripWhatsAppMessage(asDriver: true, status: 'in_progress', name: 'Carlos'), isNull);
  });

  test('mensajes del pasajero y nombre vacío', () {
    expect(
      tripWhatsAppMessage(asDriver: false, status: 'driver_arriving', name: 'Ana'),
      'Hola, buenas, soy Ana, tu pasajero. Te espero en el punto de recogida.',
    );
    expect(
      tripWhatsAppMessage(asDriver: false, status: 'driver_waiting', name: ''),
      'Hola, buenas, soy tu pasajero. Ya voy.',
    );
  });

  test('el enlace usa solo dígitos y el mensaje codificado', () {
    final uri = tripWhatsAppUri('+591 7123-4567', 'Hola, soy Ana. Ya voy.');
    expect(uri.toString(), startsWith('https://wa.me/59171234567?text='));
    expect(Uri.decodeQueryComponent(uri!.query.substring(5)), 'Hola, soy Ana. Ya voy.');
    expect(tripWhatsAppUri('', 'x'), isNull);
    expect(tripWhatsAppUri(null, 'x'), isNull);
    expect(tripWhatsAppUri('123', 'x'), isNull);
  });
}
