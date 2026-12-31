import 'package:expressdelivery/phone_country_location.dart';
import 'package:expressdelivery/phone_utils.dart';
import 'package:expressdelivery/shipping_data.dart' show shipDialCode;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reconoce el país por el número', () {
    expect(expressPhoneCountryFromNumber('+507 6123-4567'), 'PA');
    expect(expressPhoneCountryFromNumber('+56912345678'), 'CL');
    expect(expressPhoneCountryFromNumber('+59171234567'), 'BO');
    expect(expressPhoneCountryFromNumber(null), 'CL');
    expect(expressPhoneDialCode('pa'), '+507');
  });

  test('Panamá: normaliza sin comerse dígitos del número local', () {
    for (final normalize in [
      (String raw) => expressNormalizePhone('PA', raw),
      (String raw) => expressNormalizeWithDial('+507', raw),
    ]) {
      expect(normalize('6123-4567'), '+50761234567');
      expect(normalize('775 1234'), '+5077751234');
      expect(normalize('50712345'), '+50750712345');
      expect(normalize('50761234567'), '+50761234567');
      expect(normalize('5077751234'), '+5077751234');
    }
    expect(expressNormalizeWithDial('+507', '+507 6123 4567'), '+50761234567');
    expect(expressLocalPhone('+50761234567'), '61234567');
  });

  test('Chile y Bolivia quedan igual', () {
    expect(expressNormalizePhone('CL', '9 1234 5678'), '+56912345678');
    expect(expressNormalizePhone('CL', '56912345678'), '+56912345678');
    expect(expressNormalizePhone('BO', '71234567'), '+59171234567');
    expect(expressNormalizePhone('BO', '59171234567'), '+59171234567');
    expect(expressNormalizeWithDial('+56', '56912345678'), '+56912345678');
    expect(expressNormalizeWithDial('+591', '071234567'), '+59171234567');
    expect(expressLocalPhone('+56912345678'), '912345678');
    expect(expressLocalPhone('+59171234567'), '71234567');
  });

  test('envíos del comercio: código del país del local', () {
    expect(shipDialCode('PA'), '+507');
    expect(shipDialCode('cl'), '+56');
    expect(shipDialCode('bo'), '+591');
  });
}
