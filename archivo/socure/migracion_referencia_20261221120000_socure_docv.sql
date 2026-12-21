-- Verificación de identidad (documento + selfie) con Socure RiskOS DocV (2026-12-21).
-- Solo servidor: tabla de resultados e interruptor por alcance `socure_docv_enabled`.
-- Producción: sin regla = apagado. Prueba: encendido.
-- No se guarda ninguna foto ni dato del documento: solo ids y la decisión.
-- Definición vigente de feature_switch_scoped_keys_v1 copiada de
-- 20261220210000_market_qr_veripagos_prueba_real.sql (+1 clave). La app recibe el valor
-- resuelto en app_runtime_config() vía feature_switches_for_me_v1.

begin;

create table if not exists public.socure_docv_checks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('driver','passenger')),
  eval_id text not null unique,
  status text not null default 'pending'
    check (status in ('pending','accepted','rejected','review','error')),
  decision text,
  capture_url text,
  raw_tags jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  completed_at timestamptz
);

create index if not exists socure_docv_checks_user_idx
  on public.socure_docv_checks (user_id, created_at desc);

alter table public.socure_docv_checks enable row level security;

revoke all on public.socure_docv_checks from public, anon, authenticated;
grant select on public.socure_docv_checks to authenticated;
grant all on public.socure_docv_checks to service_role;

drop policy if exists socure_docv_checks_select_own on public.socure_docv_checks;
create policy socure_docv_checks_select_own on public.socure_docv_checks
  for select to authenticated
  using (user_id = auth.uid());

create or replace function public.feature_switch_scoped_keys_v1()
returns text[]
language sql
immutable
as $function$
  select array[
    'coupon_sequential_dispatch_enabled','coupons_window_enforced',
    'driver_floating_offer_enabled','driver_zone_policy_enabled',
    'passenger_available_coupons_enabled',
    'simulated_drivers_move_enabled','auto_trip_messages_enabled',
    'driver_phone_test_enabled','extra_moto_trips_enabled',
    'motocar_coming_soon_enabled','auto_coming_soon_enabled','driver_in_app_navigation_enabled',
    'whatsapp_verification_enabled','whatsapp_verification_critical_enabled',
    'driver_vector_map_test_enabled','luxand_face_pilot_enabled',
    'doc_review_shadow_enabled','doc_review_enforce_enabled',
    'auto_approval_shadow_enabled','auto_approval_real_enabled',
    'passenger_identity_verification_enabled','rain_surcharge_enabled',
    'rain_simulation_iquique_enabled','didit_id_reader_enabled','zego_calls_enabled',
    'call_normal_enabled','call_whatsapp_enabled','mixed_wallet_payment_enabled',
    'gift_coupons_bulk_enabled','wallet_balance_check_enabled','wallet_fixed_price_enabled',
    'scheduled_fixed_price_enabled','driver_withdrawals_enabled',
    'driver_tutorials_required_enabled',
    'marketplace_merchant_payments_enabled',
    'marketplace_courier_live_map_enabled',
    'marketplace_fixed_dispatch_enabled',
    'marketplace_pickup_release_enabled',
    'passenger_service_bar_enabled',
    'marketplace_veripagos_real_test_enabled',
    'socure_docv_enabled'
  ]::text[];
$function$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('socure_docv_enabled','preview',true)
on conflict do nothing;

commit;
