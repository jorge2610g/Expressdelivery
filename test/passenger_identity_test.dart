import 'dart:io';

import 'package:expressdelivery/driver_request_passenger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/migrations/20261207140000_passenger_identity_verification.sql')
      .readAsStringSync();
  final edge = File('supabase/functions/passenger-identity-run/index.ts').readAsStringSync();

  test('el interruptor nace apagado y no se crea ningún otro', () {
    expect(sql, contains('passenger_identity_verification_enabled boolean not null default false'));
    expect(sql, contains('create or replace function public.passenger_identity_enabled_v1()'));
    expect(
      RegExp(r'add column if not exists passenger_identity_\w+').allMatches(sql).length,
      2,
    );
  });

  test('las tablas son privadas y las funciones de servidor solo para service_role', () {
    expect(sql, contains('alter table public.passenger_identity enable row level security;'));
    expect(sql, contains('revoke all on public.passenger_identity from anon, authenticated;'));
    expect(sql, contains('grant execute on function public.passenger_identity_job_v1(uuid, text) to service_role;'));
    expect(sql, contains('grant execute on function public.passenger_identity_apply_v1(uuid, uuid, text, jsonb) to service_role;'));
    expect(sql, contains('revoke all on function public.passenger_identity_apply_v1(uuid, uuid, text, jsonb) from public, anon, authenticated;'));
    expect(sql, contains('if not public.is_admin() then'));
  });

  test('nunca rechaza: solo aprueba, deja en revisión o vuelve a pedir', () {
    expect(sql, contains("v_status := 'approved'"));
    expect(sql, contains("v_status := 'manual_review'"));
    expect(sql, contains("v_status := 'retry'"));
    expect(sql, isNot(contains("'rejected'")));
    // Una selfie diaria que no se puede comparar no quita la verificación.
    expect(sql, contains("'unchanged'"));
  });

  test('la oferta del conductor lleva solo la marca y la foto verificada', () {
    expect(sql, contains("'passenger_verified', coalesce(pv.verified, false)"));
    expect(sql, contains("case when coalesce(pv.verified, false) then pu.profile_photo_path else null end"));
    expect(sql, isNot(contains("'passenger_phone'")));
  });

  test('la función Edge reutiliza lector y comparación sin esperar ni bloquear', () {
    expect(edge, contains("from './document_logic.mjs'"));
    expect(edge, contains('/photo/liveness/v2'));
    expect(edge, contains('/photo/similarity'));
    expect(edge, contains('EdgeRuntime?.waitUntil'));
  });

  test('la oferta marca al pasajero verificado y oculta la foto si no lo está', () {
    final verified = DriverRequestPassenger.fromRide({
      'passenger_first_name': 'Ana',
      'passenger_verified': true,
      'passenger_profile_photo_path': 'u1/profile.jpg',
    })!;
    expect(verified.verified, isTrue);
    expect(verified.profilePhotoPath, 'u1/profile.jpg');
    final plain = DriverRequestPassenger.fromRide({
      'passenger_first_name': 'Ana',
      'passenger_verified': false,
      'passenger_profile_photo_path': 'u1/profile.jpg',
    })!;
    expect(plain.verified, isFalse);
    expect(plain.profilePhotoPath, isNull);
  });

  // Recorrido con carnet de las versiones instaladas: sigue en el servidor.
  test(
    'el candado del servidor y los 3 intentos están en la migración nueva',
    () {
      final sql = File(
        'supabase/migrations/20261207230000_passenger_identity_blocking.sql',
      ).readAsStringSync();
      expect(sql, contains("v_max constant integer := 3"));
      expect(sql, contains("interval '24 hours'"));
      expect(sql, contains("hint = 'passenger_identity_required'"));
      expect(sql, contains('create trigger a2_passenger_identity_guard'));
      expect(sql, contains('coalesce(new.merchant_courier, false)'));
      final noReview = File(
        'supabase/migrations/20261207240000_passenger_identity_no_manual_review.sql',
      ).readAsStringSync();
      expect(noReview, contains("new.status := 'retry'"));
      expect(
        noReview,
        contains('create trigger a0_passenger_identity_no_manual_review'),
      );
      expect(
        sql,
        contains('passenger_identity_enabled_for_v1(new.passenger_id)'),
      );
      expect(
        RegExp(r'add column.*enabled', caseSensitive: false).hasMatch(sql),
        isFalse,
      );
    },
  );
}
