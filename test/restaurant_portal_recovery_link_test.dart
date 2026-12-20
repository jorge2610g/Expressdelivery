import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/restaurant_url_error.dart';

void main() {
  test('el portal usa flujo implícito y la web principal no', () {
    final portal = File('lib/restaurant_portal_web.dart').readAsStringSync();
    final web = File('lib/web_main.dart').readAsStringSync();
    expect(portal, contains('authFlowType: AuthFlowType.implicit'));
    expect(web, isNot(contains('AuthFlowType')));
  });

  test('error en el fragmento o la consulta muestra el aviso', () {
    expect(
      restaurantLinkErrorNotice(
        Uri.parse(
          'https://x.online/restaurantes/#error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid',
        ),
      ),
      restaurantExpiredLinkMessage,
    );
    expect(
      restaurantLinkErrorNotice(
        Uri.parse('https://x.online/restaurantes/?error_description=vencido'),
      ),
      restaurantExpiredLinkMessage,
    );
    expect(
      restaurantLinkErrorNotice(
        Uri.parse('https://x.online/restaurantes/#/?error=a'),
      ),
      restaurantExpiredLinkMessage,
    );
  });

  test('sin error o con tokens válidos no hay aviso', () {
    expect(
      restaurantLinkErrorNotice(Uri.parse('https://x.online/restaurantes/')),
      isNull,
    );
    expect(
      restaurantLinkErrorNotice(
        Uri.parse(
          'https://x.online/restaurantes/#access_token=a&type=recovery',
        ),
      ),
      isNull,
    );
  });
}
