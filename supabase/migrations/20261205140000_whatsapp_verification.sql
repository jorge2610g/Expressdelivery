-- Verificación del número por WhatsApp (pasajeros y conductores).
-- Dos interruptores del panel, ambos apagados por defecto:
--  * whatsapp_verification_enabled: se pide a las cuentas NUEVAS (creadas desde
--    que se enciende por primera vez).
--  * whatsapp_verification_critical_enabled: «WhatsApp crítico»; se exige a TODAS
--    las cuentas, también a las que ya existen.
-- No toca las columnas del SMS retirado (sms_verification_*).
alter table public.app_settings
  add column if not exists whatsapp_verification_enabled boolean not null default false,
  add column if not exists whatsapp_verification_critical_enabled boolean not null default false,
  add column if not exists whatsapp_verification_started_at timestamptz;

alter table public.users
  add column if not exists whatsapp_verified_at timestamptz,
  add column if not exists whatsapp_verified_phone text;

-- Al encender «cuentas nuevas» por primera vez se guarda desde cuándo cuentan como nuevas.
create or replace function public.whatsapp_verification_stamp_start()
returns trigger language plpgsql as $$
begin
  if (new.whatsapp_verification_enabled is true or new.whatsapp_verification_critical_enabled is true)
     and new.whatsapp_verification_started_at is null then
    new.whatsapp_verification_started_at := now();
  end if;
  return new;
end $$;
drop trigger if exists app_settings_whatsapp_verification_start on public.app_settings;
create trigger app_settings_whatsapp_verification_start
  before insert or update on public.app_settings
  for each row execute function public.whatsapp_verification_stamp_start();

-- Códigos enviados: solo los toca la función de borde (service role).
create table if not exists public.whatsapp_verification_codes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete cascade,
  phone text not null,
  code_hash text not null,
  attempts int not null default 0,
  expires_at timestamptz not null,
  consumed_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists whatsapp_verification_codes_user_idx
  on public.whatsapp_verification_codes(user_id, created_at desc);
alter table public.whatsapp_verification_codes enable row level security;
revoke all on public.whatsapp_verification_codes from public, anon, authenticated;

-- ¿Debe esta cuenta verificar su WhatsApp ahora?
create or replace function public.whatsapp_verification_status_v1()
returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare
  s record; u record; v_required boolean; v_verified boolean;
begin
  if auth.uid() is null then raise exception 'No autorizado'; end if;
  select * into s from public.app_settings where id = true;
  select id, phone, created_at, whatsapp_verified_at, whatsapp_verified_phone
    into u from public.users where id = auth.uid();
  if u.id is null or coalesce(trim(u.phone), '') = '' then
    return jsonb_build_object('required', false, 'verified', false, 'phone', null);
  end if;
  v_verified := u.whatsapp_verified_at is not null
                and u.whatsapp_verified_phone is not distinct from u.phone;
  v_required := not v_verified and (
    coalesce(s.whatsapp_verification_critical_enabled, false)
    or (coalesce(s.whatsapp_verification_enabled, false)
        and s.whatsapp_verification_started_at is not null
        and u.created_at >= s.whatsapp_verification_started_at)
  );
  return jsonb_build_object('required', v_required, 'verified', v_verified, 'phone', u.phone);
end $$;
revoke all on function public.whatsapp_verification_status_v1() from public, anon;
grant execute on function public.whatsapp_verification_status_v1() to authenticated;

-- Panel: lista de interruptores (se conserva la lista vigente y se agregan 2).
create or replace function public.app_feature_switch_keys_v1()
returns text[]
language sql
immutable
as $$
  select array[
    'coupon_in_offer_mode_enabled','coupon_sequential_dispatch_enabled','coupons_window_enforced',
    'driver_floating_offer_enabled','driver_zone_policy_enabled','map_follow_cards_enabled',
    'moto_offer_unified_enabled','passenger_available_coupons_enabled','passenger_demand_meter_enabled',
    'passenger_home_loyalty_bar_enabled','passenger_home_sheet_collapsible_enabled',
    'passenger_home_top_banner_enabled','passenger_offer_card_v2_enabled',
    'passenger_service_carousel_enabled','passenger_sliding_card_enabled',
    'simulated_drivers_move_enabled','auto_trip_messages_enabled',
    'motocar_coming_soon_enabled','auto_coming_soon_enabled',
    'driver_in_app_navigation_enabled',
    'whatsapp_verification_enabled','whatsapp_verification_critical_enabled'
  ]
$$;
