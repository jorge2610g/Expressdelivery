import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/migrations/20261214090000_driver_referral_settlement_trigger.sql').readAsStringSync();

  test('conecta la liquidación de referidos a los pagos de viaje', () {
    expect(sql, contains('create trigger zz_settle_driver_benefit_referrals'));
    expect(sql, contains('after insert or update of status on public.payment_transactions'));
    expect(sql, contains('execute function public.settle_driver_benefit_referrals()'));
  });

  test('un error en referidos no bloquea el pago del viaje', () {
    expect(sql, contains('exception when others then'));
    expect(sql, contains('raise warning'));
    final handler = sql.indexOf('exception when others then');
    final finalReturn = sql.lastIndexOf('return new;');
    expect(handler, lessThan(finalReturn));
  });

  test('premio único por referido y sin acceso desde el cliente', () {
    expect(sql, contains('on conflict(referral_id,beneficiary_role) do nothing'));
    expect(sql, contains('revoke all on function public.settle_driver_benefit_referrals() from public,anon,authenticated;'));
  });
}
