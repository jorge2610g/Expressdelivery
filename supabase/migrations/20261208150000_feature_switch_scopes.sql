-- Interruptores por alcance: entorno (prueba/produccion) + pais + zona.
-- Regla del propietario (2026-12-08): ningun interruptor es global. Cada uno se
-- enciende para 'preview' o 'production', y dentro de produccion puede limitarse a un
-- pais o a una zona. Sin regla = apagado. La regla mas especifica gana (zona > pais > entorno).
-- Esta migracion es solo aditiva: no cambia ninguna funcion existente ni apaga nada.

create table if not exists public.feature_switch_scopes (
  id uuid primary key default gen_random_uuid(),
  switch_key text not null,
  environment text not null check (environment in ('preview','production')),
  country_code text,
  zone_id uuid references public.service_zones(id) on delete cascade,
  enabled boolean not null default false,
  updated_by uuid,
  updated_at timestamptz not null default now()
);
create unique index if not exists feature_switch_scopes_uq
  on public.feature_switch_scopes (switch_key, environment,
    coalesce(country_code, ''), coalesce(zone_id, '00000000-0000-0000-0000-000000000000'::uuid));
alter table public.feature_switch_scopes enable row level security;
revoke all on public.feature_switch_scopes from public, anon, authenticated;

alter table public.app_feature_switch_log
  add column if not exists scope_environment text,
  add column if not exists scope_country_code text,
  add column if not exists scope_zone_id uuid;

-- Lista cerrada de interruptores de funcion (los ajustes de operacion como tarifas,
-- radios o topes NO son interruptores y siguen en app_settings).
create or replace function public.feature_switch_scoped_keys_v1()
returns text[] language sql immutable as $$
  select array[
    'coupon_in_offer_mode_enabled','coupon_sequential_dispatch_enabled','coupons_window_enforced',
    'driver_floating_offer_enabled','driver_zone_policy_enabled','map_follow_cards_enabled',
    'moto_offer_unified_enabled','passenger_available_coupons_enabled','passenger_demand_meter_enabled',
    'passenger_home_loyalty_bar_enabled','passenger_home_sheet_collapsible_enabled',
    'passenger_home_top_banner_enabled','passenger_offer_card_v2_enabled',
    'passenger_service_carousel_enabled','passenger_sliding_card_enabled',
    'simulated_drivers_move_enabled','auto_trip_messages_enabled',
    'driver_phone_test_enabled','extra_moto_trips_enabled','compact_map_markers_enabled',
    'motocar_coming_soon_enabled','auto_coming_soon_enabled','driver_in_app_navigation_enabled',
    'whatsapp_verification_enabled','whatsapp_verification_critical_enabled',
    'driver_vector_map_test_enabled','luxand_face_pilot_enabled',
    'doc_review_shadow_enabled','doc_review_enforce_enabled',
    'auto_approval_shadow_enabled','auto_approval_real_enabled',
    'passenger_identity_verification_enabled','rain_surcharge_enabled','rain_simulation_iquique_enabled'
  ]
$$;

create or replace function public.feature_switch_env_v1(p_user uuid default auth.uid())
returns text language sql stable security definer set search_path to 'public' as $$
  select coalesce((select b.environment from public.account_runtime_bindings b where b.user_id = p_user),
                  'production')
$$;

-- Zona del usuario: la del conductor si la tiene; si no, la ultima zona del pasajero.
create or replace function public.feature_switch_zone_v1(p_user uuid default auth.uid())
returns uuid language sql stable security definer set search_path to 'public' as $$
  select coalesce(
    (select d.zone_id from public.driver_profiles d where d.id = p_user and d.zone_id is not null limit 1),
    (select u.last_zone_id from public.users u where u.id = p_user))
$$;

-- Resolucion central. p_zone/p_country opcionales: si se omiten se toman del usuario.
create or replace function public.feature_switch_enabled_v1(
  p_key text, p_user uuid default auth.uid(), p_zone uuid default null, p_env text default null)
returns boolean language plpgsql stable security definer set search_path to 'public' as $$
declare v_env text; v_zone uuid; v_country text; v_val boolean;
begin
  if p_key is null or not (p_key = any(public.feature_switch_scoped_keys_v1())) then return false; end if;
  v_env := coalesce(p_env, public.feature_switch_env_v1(p_user));
  v_zone := coalesce(p_zone, public.feature_switch_zone_v1(p_user));
  select z.country_code into v_country from public.service_zones z where z.id = v_zone;
  -- zona
  if v_zone is not null then
    select s.enabled into v_val from public.feature_switch_scopes s
      where s.switch_key = p_key and s.environment = v_env and s.zone_id = v_zone limit 1;
    if found then return v_val; end if;
  end if;
  -- pais
  if v_country is not null then
    select s.enabled into v_val from public.feature_switch_scopes s
      where s.switch_key = p_key and s.environment = v_env and s.zone_id is null
        and s.country_code = v_country limit 1;
    if found then return v_val; end if;
  end if;
  -- todo el entorno
  select s.enabled into v_val from public.feature_switch_scopes s
    where s.switch_key = p_key and s.environment = v_env and s.zone_id is null
      and s.country_code is null limit 1;
  return coalesce(v_val, false);
end $$;
revoke all on function public.feature_switch_enabled_v1(text, uuid, uuid, text) from public, anon;
grant execute on function public.feature_switch_enabled_v1(text, uuid, uuid, text) to authenticated, service_role;

-- Para la app: todos los interruptores ya resueltos para quien llama.
create or replace function public.feature_switches_for_me_v1(p_zone uuid default null)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_uid uuid := auth.uid();
begin
  return coalesce((select jsonb_object_agg(k, public.feature_switch_enabled_v1(k, v_uid, p_zone))
                   from unnest(public.feature_switch_scoped_keys_v1()) k), '{}'::jsonb);
end $$;
revoke all on function public.feature_switches_for_me_v1(uuid) from public, anon;
grant execute on function public.feature_switches_for_me_v1(uuid) to authenticated;

-- Panel: leer y cambiar reglas.
create or replace function public.admin_feature_switch_scopes_v1()
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  if auth.uid() is null or not public.is_admin() then raise exception 'No autorizado'; end if;
  if coalesce(public.admin_access_context()->>'role','') not in ('super_admin','zone_monitor') then
    raise exception 'Requiere rol administrativo central';
  end if;
  return jsonb_build_object(
    'keys', to_jsonb(public.feature_switch_scoped_keys_v1()),
    'rules', coalesce((select jsonb_agg(jsonb_build_object(
        'switch_key', s.switch_key, 'environment', s.environment, 'country_code', s.country_code,
        'zone_id', s.zone_id, 'zone_name', z.name, 'enabled', s.enabled, 'updated_at', s.updated_at)
        order by s.switch_key, s.environment, s.country_code nulls first, z.name nulls first)
      from public.feature_switch_scopes s left join public.service_zones z on z.id = s.zone_id), '[]'::jsonb));
end $$;
revoke all on function public.admin_feature_switch_scopes_v1() from public, anon;
grant execute on function public.admin_feature_switch_scopes_v1() to authenticated;

-- p_enabled null = quitar la regla (vuelve a heredar de la mas general, o apagado).
create or replace function public.admin_feature_switch_scope_set_v1(
  p_key text, p_environment text, p_country_code text default null,
  p_zone_id uuid default null, p_enabled boolean default null)
returns boolean language plpgsql security definer set search_path to 'public' as $$
declare v_prev boolean; v_country text := nullif(upper(trim(coalesce(p_country_code,''))), '');
begin
  if auth.uid() is null or not public.is_admin()
     or coalesce(public.admin_access_context()->>'role','') <> 'super_admin' then
    raise exception 'Solo el administrador central puede cambiar este interruptor';
  end if;
  if p_key is null or not (p_key = any(public.feature_switch_scoped_keys_v1())) then
    raise exception 'Interruptor desconocido';
  end if;
  if p_environment not in ('preview','production') then raise exception 'Entorno invalido'; end if;
  if p_zone_id is not null then v_country := null; end if;
  select s.enabled into v_prev from public.feature_switch_scopes s
    where s.switch_key = p_key and s.environment = p_environment
      and coalesce(s.country_code,'') = coalesce(v_country,'')
      and coalesce(s.zone_id,'00000000-0000-0000-0000-000000000000'::uuid)
          = coalesce(p_zone_id,'00000000-0000-0000-0000-000000000000'::uuid);
  if p_enabled is null then
    delete from public.feature_switch_scopes s
      where s.switch_key = p_key and s.environment = p_environment
        and coalesce(s.country_code,'') = coalesce(v_country,'')
        and coalesce(s.zone_id,'00000000-0000-0000-0000-000000000000'::uuid)
            = coalesce(p_zone_id,'00000000-0000-0000-0000-000000000000'::uuid);
  else
    insert into public.feature_switch_scopes(switch_key, environment, country_code, zone_id, enabled, updated_by)
    values (p_key, p_environment, v_country, p_zone_id, p_enabled, auth.uid())
    on conflict (switch_key, environment, coalesce(country_code,''),
                 coalesce(zone_id,'00000000-0000-0000-0000-000000000000'::uuid))
    do update set enabled = excluded.enabled, updated_by = excluded.updated_by, updated_at = now();
  end if;
  insert into public.app_feature_switch_log(switch_key, enabled, previous, changed_by, origin,
                                            scope_environment, scope_country_code, scope_zone_id)
  values (p_key, coalesce(p_enabled, false), v_prev, auth.uid(), 'panel (alcance)',
          p_environment, v_country, p_zone_id);
  return p_enabled;
end $$;
revoke all on function public.admin_feature_switch_scope_set_v1(text, text, text, uuid, boolean) from public, anon;
grant execute on function public.admin_feature_switch_scope_set_v1(text, text, text, uuid, boolean) to authenticated;

-- Reglas iniciales. Prueba: todo encendido (salvo avisos/modos que hoy estan apagados a proposito).
-- Produccion: solo se mantiene encendido lo que hoy ya funciona para usuarios de produccion
-- (decision del propietario 2026-12-08); lo demas queda apagado hasta que se encienda por zona.
insert into public.feature_switch_scopes(switch_key, environment, enabled)
select k, 'preview',
  not (k = any(array['motocar_coming_soon_enabled','auto_coming_soon_enabled',
        'whatsapp_verification_critical_enabled','doc_review_enforce_enabled',
        'rain_simulation_iquique_enabled']))
from unnest(public.feature_switch_scoped_keys_v1()) k
on conflict do nothing;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
select k, 'production',
  k = any(array['coupon_in_offer_mode_enabled','coupon_sequential_dispatch_enabled','coupons_window_enforced',
    'driver_floating_offer_enabled','driver_zone_policy_enabled','map_follow_cards_enabled',
    'moto_offer_unified_enabled','passenger_available_coupons_enabled','passenger_demand_meter_enabled',
    'passenger_home_loyalty_bar_enabled','passenger_home_sheet_collapsible_enabled',
    'passenger_home_top_banner_enabled','passenger_offer_card_v2_enabled',
    'passenger_service_carousel_enabled','passenger_sliding_card_enabled','auto_trip_messages_enabled',
    'driver_in_app_navigation_enabled','driver_vector_map_test_enabled',
    'whatsapp_verification_enabled','rain_surcharge_enabled','simulated_drivers_move_enabled'])
from unnest(public.feature_switch_scoped_keys_v1()) k
on conflict do nothing;
