import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Plan sin comisión, o precio fijo con comisión y límite de deuda
/// (propietario, 2026-12-26).
void main() {
  final sql = File(
    'supabase/migrations/20261231235000_plan_sin_comision_o_deuda.sql',
  ).readAsStringSync();

  String body(String name) {
    final start = sql.indexOf('function public.$name(');
    expect(start, greaterThanOrEqualTo(0), reason: name);
    return sql.substring(start, sql.indexOf(r'$function$;', start));
  }

  test('límite de fábrica y comisión mínima de la ciudad', () {
    expect(
      sql,
      contains('add column if not exists debt_limit numeric(12,2) check'),
    );
    final settings = body('driver_work_settings_v1');
    expect(settings, contains('then 1400 else 10 end'));
    expect(settings, contains("f.scope_type = 'zone_service'"));
    expect(settings, contains("f.price_mode = 'fixed'"));
    expect(settings, contains("f.service_key not like 'parcel%'"));
    expect(settings, isNot(contains('min_balance')));
  });

  test('lo recreado sigue cerrado a la app', () {
    for (final fn in [
      'driver_work_settings_v1(uuid, text)',
      'driver_work_choice_v1(uuid)',
      'driver_ride_money_v1(public.ride_requests, numeric)',
      'driver_work_people_v1(uuid, text)',
    ]) {
      expect(
        sql,
        contains(
          'revoke all on function public.$fn from public, anon, authenticated;',
        ),
        reason: fn,
      );
    }
  });

  test('con plan manda la elección; sin plan, solo precio fijo', () {
    final choice = body('driver_work_choice_v1');
    expect(choice, contains('p.has_plan and coalesce(m.offered, true)'));
    expect(choice, contains('not p.has_plan or coalesce(m.fixed, true)'));
    expect(body('driver_fixed_on_v1'), contains('driver_work_choice_v1'));
    final block = body('driver_ride_block_v1');
    expect(
      block.indexOf('driver_work_modes_on_v1'),
      lessThan(block.indexOf('driver_work_choice_v1')),
      reason: 'apagado se decide antes de mirar la elección',
    );
    expect(block, contains('- q.commission < -s.debt_limit'));
    expect(
      body('set_my_driver_work_modes_v1'),
      contains('Compra un plan para elegir qué viajes recibes'),
    );
  });

  test('con plan no se reserva comisión y nunca se pasa del límite', () {
    final reserve = body('driver_commission_reserve_v1');
    expect(reserve, contains('w.has_plan from public.driver_work_choice_v1'));
    expect(reserve, contains('pg_advisory_xact_lock'));
    expect(reserve, contains('for update'));
    expect(reserve, contains('- q.commission < -s.debt_limit'));
    // Lo aceptado con plan no cobra aunque el plan venza antes del viaje.
    expect(reserve, contains('r.queued_driver_id = p_driver'));
  });

  test('avisos de pausa y de plan vencido, sin repetir', () {
    final expire = body('expire_driver_subscriptions_offline_v1');
    expect(expire, contains('Precio fijo en pausa'));
    expect(expire, contains("interval '10 minutes'"));
    expect(expire, contains("n.type = 'driver_plan_ended_fixed'"));
    expect(expire, contains('n.created_at >= x.expires_at'));
    expect(expire, isNot(contains("'ambos'")));
  });

  test('el panel cuenta sin plan y deuda, y guarda el límite', () {
    final card = body('admin_driver_work_card_v1');
    expect(card, contains("'percent', s.percent"));
    expect(card, contains("'paused', not c.has_plan and"));
    final get = body('admin_driver_work_get_v1');
    expect(get, contains("'no_plan'"));
    expect(get, contains("'debt_total'"));
    final save = body('admin_driver_work_save_v1');
    expect(save, contains('admin_driver_work_guard_v1'));
    expect(save, contains('v_percent > 30'));
    expect(save, contains("array['percent','debt_limit']"));
    expect(save, contains('admin_log_action'));
  });

  test('comprar un plan enciende Ofertado; renovar respeta la elección', () {
    final on = File(
      'supabase/migrations/20261231235500_plan_enciende_ofertado.sql',
    ).readAsStringSync();
    expect(on, contains('on public.driver_zone_subscriptions'));
    expect(on, contains("old.status is distinct from 'active'"));
    expect(on, contains('old.expires_at <= now()'));
    expect(on, contains('set offered = true'));
    expect(on, isNot(contains('fixed = ')));
  });

  test('en Bolivia el límite de fábrica es Bs 5; en Chile, CLP 1400', () {
    expect(
      File(
        'supabase/migrations/20261231235800_limite_de_deuda_bs_5.sql',
      ).readAsStringSync(),
      contains("= 'CLP' then 1400 else 5 end"),
    );
  });
}
