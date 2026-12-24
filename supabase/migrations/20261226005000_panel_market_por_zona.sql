-- Market por zona: además del canal (marketplace_settings), marketplace_store_open_v1
-- exige marketplace_zone_settings.preview_enabled / production_enabled de la zona.
-- El panel necesita leer si está abierta y abrirla para el entorno elegido.

create or replace function public.admin_zone_market_open_v1(p_zone_id uuid, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_channel text; v_zone_enabled boolean; v_has_rates boolean;
begin
  v_channel := public.admin_assert_environment(p_channel);
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  p_zone_id := public.admin_scope_zone(p_zone_id);
  select case when v_channel = 'preview' then mz.preview_enabled else mz.production_enabled end
    into v_zone_enabled
  from public.marketplace_zone_settings mz where mz.zone_id = p_zone_id;
  v_has_rates := found;
  return jsonb_build_object(
    'channel_enabled', coalesce((
      select case when v_channel = 'preview' then s.preview_enabled else s.production_enabled end
      from public.marketplace_settings s where s.id = true), false),
    'zone_enabled', coalesce(v_zone_enabled, false),
    'has_rates', v_has_rates,
    'visible_merchants', (
      select count(*) from public.marketplace_merchants m
      where m.zone_id = p_zone_id and m.active
        and case when v_channel = 'preview' then m.preview_visible else m.production_visible end));
end; $$;
revoke all on function public.admin_zone_market_open_v1(uuid, text) from public, anon;
grant execute on function public.admin_zone_market_open_v1(uuid, text) to authenticated, service_role;

create or replace function public.admin_open_zone_market_v1(p_zone_id uuid, p_channel text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_channel text; v_channel_changed boolean;
begin
  v_channel := public.admin_assert_environment(p_channel);
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  p_zone_id := public.admin_scope_zone(p_zone_id);

  -- Solo la columna del entorno indicado. Sin fila no se crea: quedaría con tarifa 0.
  update public.marketplace_zone_settings
  set preview_enabled = case when v_channel = 'preview' then true else preview_enabled end,
      production_enabled = case when v_channel = 'production' then true else production_enabled end,
      updated_at = now()
  where zone_id = p_zone_id;
  if not found then
    raise exception 'Configura primero las tarifas de entrega de esta ciudad.';
  end if;

  update public.marketplace_settings
  set preview_enabled = case when v_channel = 'preview' then true else preview_enabled end,
      production_enabled = case when v_channel = 'production' then true else production_enabled end,
      updated_at = now()
  where id = true
    and not coalesce(case when v_channel = 'preview' then preview_enabled else production_enabled end, false);
  v_channel_changed := found;

  perform public.admin_log_action('zone_market_open', 'service_zone', p_zone_id::text,
    jsonb_build_object('channel', v_channel, 'global_channel_enabled_now', v_channel_changed));
  return jsonb_build_object('ok', true, 'channel', v_channel);
end; $$;
revoke all on function public.admin_open_zone_market_v1(uuid, text) from public, anon;
grant execute on function public.admin_open_zone_market_v1(uuid, text) to authenticated, service_role;
