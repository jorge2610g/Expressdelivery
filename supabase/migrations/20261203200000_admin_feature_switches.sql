-- Panel: interruptores de las funciones recientes de la app (antes solo se podian
-- cambiar en la base de datos). Lista cerrada de claves, solo super_admin escribe,
-- y cada cambio queda registrado con quien lo hizo.
create table if not exists public.app_feature_switch_log (
  id uuid primary key default gen_random_uuid(),
  switch_key text not null,
  enabled boolean not null,
  previous boolean,
  changed_by uuid,
  origin text not null default 'panel',
  created_at timestamptz not null default now()
);
create index if not exists app_feature_switch_log_idx on public.app_feature_switch_log(created_at desc);
alter table public.app_feature_switch_log enable row level security;
revoke all on public.app_feature_switch_log from public, anon, authenticated;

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
    'simulated_drivers_move_enabled','auto_trip_messages_enabled'
  ]
$$;

create or replace function public.admin_feature_switches_v1()
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_context jsonb; v_row jsonb;
begin
  if auth.uid() is null or not public.is_admin() then raise exception 'No autorizado'; end if;
  v_context := public.admin_access_context();
  if coalesce(v_context->>'role','') not in ('super_admin','zone_monitor') then
    raise exception 'Requiere rol administrativo central';
  end if;
  select to_jsonb(s) into v_row from public.app_settings s where s.id = true;
  return jsonb_build_object(
    'switches', coalesce((
      select jsonb_object_agg(k, coalesce((v_row->>k)::boolean, false))
      from unnest(public.app_feature_switch_keys_v1()) k), '{}'::jsonb),
    'log', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
        select l.switch_key, l.enabled, l.previous, l.created_at,
               coalesce(nullif(trim(u.full_name),''), 'Administrador') as who
        from public.app_feature_switch_log l left join public.users u on u.id = l.changed_by
        order by l.created_at desc limit 30) x), '[]'::jsonb));
end;
$$;
revoke all on function public.admin_feature_switches_v1() from public, anon;
grant execute on function public.admin_feature_switches_v1() to authenticated;

create or replace function public.admin_feature_switch_set_v1(p_key text, p_enabled boolean)
returns boolean
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_prev boolean;
begin
  if auth.uid() is null or not public.is_admin()
     or coalesce(public.admin_access_context()->>'role','') <> 'super_admin' then
    raise exception 'Solo el administrador central puede cambiar este interruptor';
  end if;
  if p_key is null or not (p_key = any(public.app_feature_switch_keys_v1())) then
    raise exception 'Interruptor desconocido';
  end if;
  execute format('select %I from public.app_settings where id = true', p_key) into v_prev;
  execute format('update public.app_settings set %I = $1 where id = true', p_key)
    using coalesce(p_enabled, false);
  insert into public.app_feature_switch_log(switch_key, enabled, previous, changed_by)
  values (p_key, coalesce(p_enabled, false), v_prev, auth.uid());
  return coalesce(p_enabled, false);
end;
$$;
revoke all on function public.admin_feature_switch_set_v1(text, boolean) from public, anon;
grant execute on function public.admin_feature_switch_set_v1(text, boolean) to authenticated;
