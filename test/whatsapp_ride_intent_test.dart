import 'package:flutter_test/flutter_test.dart';

import '../lib/whatsapp_ride_intent.dart';

void main() {
  const id = 'de83d8a8-c52c-4066-8f41-e21e7693023a';
  test('a link carries only a single request ID on the official web route', () {
    expect(whatsAppRideRequestId(whatsAppRideEntryUri(id)), id);
    expect(whatsAppRideEntryUri(id).host, 'expressviajes.online');
    expect(
      whatsAppRideRequestId(Uri.parse('/?mototaxi_prueba=production')),
      isNull,
    );
    expect(
      whatsAppRideRequestId(Uri.parse('/other?mototaxi_prueba=$id')),
      isNull,
    );
    expect(
      whatsAppRideRequestId(
        Uri.parse('/?mototaxi_prueba=$id&mototaxi_prueba=$id'),
      ),
      isNull,
    );
  });

  test('the pilot accepts only canonical Iquique Chile zones', () {
    expect(
      whatsAppPilotZone({
        'zone_key': 'iquique',
        'country_code': 'CL',
        'currency_code': 'CLP',
      }),
      isTrue,
    );
    expect(
      whatsAppPilotZone({
        'zone_key': 'trinidad',
        'country_code': 'BO',
        'currency_code': 'BOB',
      }),
      isFalse,
    );
    expect(whatsAppPilotZone(null), isFalse);
  });

  test('WhatsApp return cannot point to a supplied URL or foreign number', () {
    expect(whatsAppPilotReturnUri(''), isNull);
    expect(whatsAppPilotReturnUri('https://example.com/6085'), isNull);
    expect(whatsAppPilotReturnUri('56900006085'), isNull);
    expect(whatsAppPilotReturnUri('59100006085')?.host, 'wa.me');
  });
}
