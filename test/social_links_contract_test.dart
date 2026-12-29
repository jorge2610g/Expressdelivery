import 'dart:io';

import 'package:expressdelivery/social_links.dart';
import 'package:flutter_test/flutter_test.dart';

String _methodBody(String source, String signature) {
  final start = source.indexOf(signature);
  expect(start, isNot(-1), reason: 'No se encontró $signature');
  final next = source.indexOf('\n  void _', start + signature.length);
  return next == -1 ? source.substring(start) : source.substring(start, next);
}

void main() {
  final home = File('lib/video_style_home.dart').readAsStringSync();
  final widget = File('lib/social_links.dart').readAsStringSync();
  final migration = File(
    'supabase/migrations/20261107120000_app_social_links.sql',
  ).readAsStringSync();

  test('el perfil del pasajero muestra las redes', () {
    final profile =
        File('lib/passenger_profile_part.dart').readAsStringSync();
    expect(profile, contains("ExpressSocialLinksRow(audience: 'passenger')"));
  });

  test('el menú del conductor muestra las redes', () {
    expect(_methodBody(home, 'void _showDriverMenu()'), contains('DriverMenu('));
    final body = File('lib/driver_home_pieces.dart').readAsStringSync();
    expect(body, contains("ExpressSocialLinksRow(audience: 'driver'"));
    expect(body, contains("'Modo Conductor'"));
  });

  test('el widget carga la RPC pública y no rompe el menú si falla', () {
    expect(widget, contains(".rpc('app_social_links_public_v1')"));
    expect(widget, contains('launchUrl('));
    expect(widget, contains('LaunchMode.externalApplication'));
    expect(widget, contains('No se pudo abrir el enlace'));
    expect(widget, contains("label: network.label"));
    expect(widget, contains('SizedBox.shrink()'));
  });

  test('la migración define tabla, RPC públicas y de super admin', () {
    expect(migration, contains('create table if not exists public.app_social_links'));
    expect(migration, contains('enable row level security'));
    expect(migration, contains('function public.app_social_links_public_v1()'));
    expect(migration, contains('function public.admin_app_social_links_list_v1()'));
    expect(
      migration,
      contains('function public.admin_app_social_links_save_v1('),
    );
    expect(migration, contains("public.admin_operator_assert_module('dashboard')"));
    expect(migration, contains("'save_social_link'"));
    expect(migration, contains("grant execute on function public.app_social_links_public_v1() to anon, authenticated"));
  });

  group('enlaces por cuenta', () {
    Map<String, dynamic> respuesta(String url) => {
          'passenger': {'tiktok': url, 'facebook': ''},
        };

    test('un enlace vacío o sin https no deja botón', () {
      final links = parseSocialLinks({
        'passenger': {'tiktok': 'https://iquique/tt', 'facebook': '', 'instagram': 'http://x'},
      });
      expect(links['passenger'], {'tiktok': 'https://iquique/tt'});
      expect(parseSocialLinks(null), isEmpty);
    });

    test('al cambiar de ciudad se ven los nuevos sin reiniciar la app', () async {
      var url = 'https://trinidad/tt';
      final cache = SocialLinksCache(
        account: () => 'a',
        fetch: () async => respuesta(url),
      );
      expect((await cache.refresh())['passenger'], {'tiktok': url});
      url = 'https://iquique/tt';
      expect((await cache.refresh())['passenger'], {'tiktok': url});
    });

    test('sin conexión quedan los últimos, pero nunca los de otra cuenta', () async {
      var cuenta = 'a';
      var falla = false;
      final cache = SocialLinksCache(
        account: () => cuenta,
        fetch: () async => falla ? throw Exception('sin red') : respuesta('https://trinidad/tt'),
      );
      await cache.refresh();
      falla = true;
      expect((await cache.refresh())['passenger'], {'tiktok': 'https://trinidad/tt'});
      cuenta = 'b';
      expect(cache.last, isNull);
      expect(await cache.refresh(), isEmpty);
    });
  });

  test('por país y ciudad: la app instalada sirve sin cambios', () {
    final scoped = File(
      'supabase/migrations/20270211000000_redes_sociales_por_pais_y_zona.sql',
    ).readAsStringSync();
    expect(scoped, contains('create or replace function public.app_social_links_public_v1()'));
    expect(scoped, contains('where l.country_code is null and l.zone_id is null'));
    expect(scoped, contains('p_country_code text default null, p_zone_id uuid default null'));
  });
}
