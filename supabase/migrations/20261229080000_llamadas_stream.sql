-- Llamadas con Stream (getstream.io Video) en lugar de ZEGO, solo en la web (propietario, 2026-12-25).
-- Interruptor por alcance stream_calls_enabled: Prueba encendido, Producción apagado.
-- Apagado, sin claves en el servidor o en Android todo sigue igual con ZEGO.
-- voice_call_sessions anota con qué proveedor está conectada cada persona, para no timbrar por Stream
-- a quien solo puede recibir por ZEGO. Solo la lee y escribe la Edge zego-call (service_role).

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
    'socure_docv_enabled',
    'service_arrival_radius_enabled',
    'driver_zone_extras_enabled',
    'stream_calls_enabled'
  ]::text[];
$function$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('stream_calls_enabled','preview',true),
       ('stream_calls_enabled','production',false)
on conflict do nothing;

create table if not exists public.voice_call_sessions (
  user_id uuid primary key references public.users(id) on delete cascade,
  provider text not null check (provider in ('zegocloud','stream')),
  platform text,
  last_seen_at timestamptz not null default now()
);

alter table public.voice_call_sessions enable row level security;
revoke all on public.voice_call_sessions from public, anon, authenticated;
grant select, insert, update, delete on public.voice_call_sessions to service_role;

comment on table public.voice_call_sessions is
  'Con qué proveedor de llamadas se conectó cada cuenta por última vez. Solo service_role.';
