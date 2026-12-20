import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final src = File('lib/express_delivery_v2_page.dart').readAsStringSync();
  final mig = File(
    'supabase/migrations/20261220165546_market_portada_local.sql',
  ).readAsStringSync();

  test('la cabecera usa la portada y el logo va en recuadro contain', () {
    expect(src, contains("merchant['cover_image_url']"));
    expect(src, contains('class _MerchantCoverHero'));
    expect(src, contains('class _MerchantLogoBox'));
    expect(src, contains('BoxFit.contain'));
    // detalle del local: sin logo estirado como cabecera
    expect(src, contains('logoFallback: false'));
    expect(src, contains('_MerchantLogoBox('));
  });

  test('las tarjetas de locales no pintan el logo recortado', () {
    final cards = RegExp(r"_NetworkHero\(\s*url: merchant\['image_url'\]");
    expect(cards.hasMatch(src), isFalse);
  });

  test('la migración envía cover_image_url', () {
    expect(mig, contains('cover_image_url'));
  });
}
