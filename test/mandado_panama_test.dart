import 'package:expressdelivery/parcel_wording.dart';
import 'package:expressdelivery/passenger_in_progress.dart';
import 'package:expressdelivery/passenger_service_bar.dart';
import 'package:expressdelivery/passenger_service_presentation.dart';
import 'package:expressdelivery/trip_whatsapp.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _context(String country, {bool inside = true}) => {
      'inside_coverage': inside,
      'zone': inside ? {'country_code': country} : null,
    };

void main() {
  tearDown(ExpressParcelWording.forget);

  test('en Panamá el pasajero lee «mandado»', () {
    ExpressParcelWording.seeZone(_context('pa'));
    expect(parcelNoun(), 'mandado');
    expect(parcelNounsCap(), 'Mandados');
    expect(parcelWhereTo(), '¿A dónde lo llevamos?');
    expect(passengerServiceBarLabel('delivery'), 'Mandados');
    expect(passengerServiceBarLabel('ride'), 'Viajes');
    expect(
      expressPassengerServiceCards(const [], parcelAvailable: true)
          .single['name'],
      'Mandados',
    );
  });

  test('Chile y Bolivia siguen igual', () {
    for (final country in ['CL', 'BO']) {
      ExpressParcelWording.seeZone(_context(country));
      expect(parcelNoun(), 'envío');
      expect(parcelNounsCap(), 'Envíos');
      expect(parcelWhereTo(), '¿A dónde enviamos?');
      expect(passengerServiceBarLabel('delivery'), 'Envíos');
    }
  });

  test('la moneda del viaje manda sobre la zona', () {
    ExpressParcelWording.seeZone(_context('PA'));
    expect(parcelNoun(currency: 'CLP'), 'envío');
    expect(parcelNoun(currency: 'BOB'), 'envío');
    ExpressParcelWording.seeZone(_context('BO'));
    expect(parcelNounCap(currency: 'usd'), 'Mandado');
    expect(
      ExpressParcelWording.currencyOf({
        'ride_requests': {'currency': 'USD'},
      }),
      'USD',
    );
    expect(ExpressParcelWording.currencyOf({'id': 'x'}), isNull);
  });

  test('cambiar de ciudad, salir de cobertura y cerrar sesión', () {
    ExpressParcelWording.seeLanding(_context('PA'));
    expect(parcelNoun(), 'mandado');
    // Sin confirmar el cambio de país o sin ubicación no se cambia nada.
    ExpressParcelWording.seeLanding(
        {..._context('CL'), 'country_change_declined': true});
    ExpressParcelWording.seeLanding({'location_unavailable': true});
    ExpressParcelWording.seeLanding(null);
    expect(parcelNoun(), 'mandado');
    ExpressParcelWording.seeLanding(_context('CL'));
    expect(parcelNoun(), 'envío');
    ExpressParcelWording.seeLanding(_context('PA'));
    ExpressParcelWording.seeLanding(_context('PA', inside: false));
    expect(ExpressParcelWording.zoneCountry, isNull);
    ExpressParcelWording.seeZone(_context('PA'));
    ExpressParcelWording.forget();
    expect(parcelNoun(), 'envío');
  });

  test('WhatsApp e «en curso» usan la misma palabra', () {
    expect(
      parcelWhatsAppMessage(
        asDriver: true,
        toRecipient: true,
        status: 'in_progress',
        name: 'Ana',
        currency: 'USD',
      ),
      'Hola, buenas, soy Ana, el repartidor. Voy en camino con tu mandado.',
    );
    ExpressParcelWording.seeZone(_context('PA'));
    final item = InProgressItem.fromRow({
      'id': '1',
      'kind': 'ride',
      'service': 'delivery',
      'status': 'in_progress',
    });
    expect(inProgressTitle([item!]), '1 mandado en curso');
  });
}
