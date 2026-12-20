import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _migrationPath =
    'supabase/migrations/20261220210000_market_qr_veripagos_prueba_real.sql';
const _iquique = 'c3fb9bfd-22b9-49e3-94fc-3b9f98fe5e89';

void main() {
  late String migration;
  late String function;

  setUpAll(() {
    migration = File(_migrationPath).readAsStringSync();
    function = File(
      'supabase/functions/marketplace-payments/index.ts',
    ).readAsStringSync();
  });

  test('el interruptor nuevo esta en la lista y conserva los anteriores', () {
    final list = migration.substring(
      migration.indexOf('feature_switch_scoped_keys_v1'),
      migration.indexOf(']::text[]'),
    );
    expect(list, contains("'marketplace_veripagos_real_test_enabled'"));
    final previous = File(
      'supabase/migrations/20261220040000_inicio_barra_servicios.sql',
    ).readAsStringSync();
    final prevList = previous.substring(
      previous.indexOf('select array['),
      previous.indexOf(']::text[]'),
    );
    for (final m in RegExp(r"'([a-z_]+)'").allMatches(prevList)) {
      expect(list, contains("'${m.group(1)}'"));
    }
  });

  test('la regla solo enciende Prueba, CL e Iquique; Produccion sin regla', () {
    final insert = migration.substring(
      migration.indexOf('insert into public.feature_switch_scopes'),
      migration.indexOf('on conflict do nothing'),
    );
    expect(insert, contains("'preview','CL',z.id,true"));
    expect(insert, contains(_iquique));
    expect(insert, isNot(contains("'production'")));
  });

  test('el trigger convierte transfer a QR real de 1 Bs solo en preview', () {
    expect(migration, contains("new.channel='preview'"));
    expect(migration, contains("upper(coalesce(v_country,''))<>'BO'"));
    expect(migration, contains("'marketplace_veripagos_real_test_enabled'"));
    expect(migration, contains("'preview_real_qr',true,'real_test_amount_bob',1"));
    expect(migration, contains("new.payment_status:='qr_pending'"));
    expect(migration, isNot(contains('new.currency_code')));
    expect(migration, isNot(contains('new.total_amount')));
    // La rama de Bolivia sigue igual.
    expect(migration, contains("upper(coalesce(v_country,''))='BO'"));
    expect(migration, contains("'preview_test_qr',true"));
  });

  test('claim acepta moneda no BOB solo para preview_real_qr', () {
    expect(migration, contains("v_order.currency_code<>'BOB'"));
    expect(migration, contains("v_order.channel='preview'"));
    expect(migration, contains("v_order.provider_data->>'preview_real_qr'='true'"));
    expect(
      migration,
      contains('grant execute on function public.service_marketplace_global_qr_claim'),
    );
  });

  test('la funcion no simula preview_real_qr y cobra 1 Bs con Veripagos', () {
    expect(function, contains('function isRealPreviewQr('));
    expect(
      function,
      contains("if (order.channel === 'preview' && !isRealPreviewQr(order)) {"),
    );
    final simulate = function.indexOf("if (action === 'global_qr_simulate') {\n          return json({ok:false,\n            error:'Este pedido se paga");
    expect(simulate, greaterThan(0));
    expect(function, contains('monto:veripagosAmount(order)'));
    expect(function, contains('- veripagosAmount(order)'));
    expect(function, contains('real_test_amount_bob'));
    expect(function, contains("'Express PRUEBA · Pedido '"));
    expect(function, contains("isRealPreviewQr(order) ? 'preview' : 'production'"));
    expect(function, contains("(order.currency_code !== 'BOB' && !isRealPreviewQr(order))"));
  });

  test('antes de cobrar se vuelve a comprobar el interruptor en el servidor', () {
    final check = function.indexOf("'feature_switch_enabled_v1'");
    final create = function.indexOf('const created = await createVeripagosQr');
    expect(check, greaterThan(0));
    expect(create, greaterThan(check));
    expect(function, contains("p_key:'marketplace_veripagos_real_test_enabled'"));
    expect(function, contains('p_zone:order.zone_id'));
    expect(function, contains("p_env:'preview'"));
  });

  test('la app muestra el aviso y la opcion solo con el interruptor', () {
    final checkout = File('lib/marketplace_checkout_page.dart').readAsStringSync();
    expect(checkout, contains('marketplaceVeripagosRealTestEnabled'));
    expect(checkout, contains('QR Veripagos (prueba real 1 Bs)'));
    expect(checkout, contains('Prueba real: este QR cobra 1 Bs con Veripagos.'));
    final screen = File('lib/express_delivery_v2_page.dart').readAsStringSync();
    expect(screen, contains("['preview_real_qr'] == true"));
    expect(screen, contains('Prueba real: este QR cobra 1 Bs con Veripagos.'));
    final service = File('lib/services/express_service.dart').readAsStringSync();
    expect(service, contains("'p_key': 'marketplace_veripagos_real_test_enabled'"));
  });
}
