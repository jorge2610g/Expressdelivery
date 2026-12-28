import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Con el registro de una ciudad apagado, conducir solo aparece para quien ya es conductor o a
/// quien registró el administrador.
void main() {
  String read(String path) => File(path).readAsStringSync();

  test('la app pregunta al servidor antes de ofrecer conducir', () {
    expect(read('lib/services/express_service.dart'), contains("'my_driver_signup_state_v1'"));
    expect(read('lib/connected_shell.dart'), contains('modeChoiceRequired = await service.canBecomeDriver()'));
    expect(read('lib/express_account_pages.dart'), contains('modeTitle: data.canDrive &&'));
    expect(read('lib/driver_registration_web_portal.dart'), contains('El registro está cerrado en tu ciudad'));
    expect(read('lib/auth_entry.dart'), isNot(contains('activar el modo Conductor')));
  });

  final sql = read('supabase/migrations/20270205000000_conductores_los_registra_el_administrador.sql');

  test('el permiso del administrador no lo puede escribir el usuario', () {
    expect(sql, contains('revoke all on table public.driver_admin_invites from public, anon, authenticated;'));
    expect(sql, contains("if not public.is_admin() then raise exception 'No autorizado'"));
    // Un perfil «pendiente» creado por la propia persona no abre el registro.
    expect(sql, contains("d.approval_status <> 'pending'"));
  });

  test('los cuatro pasos del registro usan la misma regla', () {
    for (final name in [
      'driver_onboarding_catalog', 'submit_driver_onboarding_v2',
      'submit_driver_web_onboarding', "p.proname = 'submit_driver_onboarding'",
    ]) {
      expect(sql, contains(name));
    }
  });
}
