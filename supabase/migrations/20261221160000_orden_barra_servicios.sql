-- Orden de la barra de servicios del pasajero, por zona y entorno (Prueba / Producción).
-- El panel lo edita; la app lo recibe en landing.service_bar_order. Sin fila = orden normal.

create table if not exists public.zone_service_bar_order (
  zone_id uuid not null references public.service_zones(id) on delete cascade,
  channel text not null check (channel in ('preview', 'production')),
  service_order text[] not null check (
    cardinality(service_order) = 4
    and service_order @> array['ride', 'restaurants', 'delivery', 'markets']::text[]
  ),
  updated_at timestamptz not null default now(),
  updated_by uuid,
  primary key (zone_id, channel)
);
alter table public.zone_service_bar_order enable row level security;
revoke all on public.zone_service_bar_order from public, anon, authenticated;

create or replace function public.zone_service_bar_order_v1(p_zone_id uuid, p_channel text)
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $$
  select to_jsonb(coalesce(
    (select o.service_order from public.zone_service_bar_order o
      where o.zone_id = p_zone_id and o.channel = p_channel),
    array['ride', 'restaurants', 'delivery', 'markets']::text[]));
$$;
revoke all on function public.zone_service_bar_order_v1(uuid, text) from public, anon;
grant execute on function public.zone_service_bar_order_v1(uuid, text) to authenticated, service_role;

-- RPC del panel: leer.
create or replace function public.admin_zone_service_bar_order_v1(p_zone_id uuid, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_channel text;
begin
  v_channel := public.admin_assert_environment(p_channel);
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  p_zone_id := public.admin_scope_zone(p_zone_id);
  return public.zone_service_bar_order_v1(p_zone_id, v_channel);
end; $$;
revoke all on function public.admin_zone_service_bar_order_v1(uuid, text) from public, anon;
grant execute on function public.admin_zone_service_bar_order_v1(uuid, text) to authenticated;

-- RPC del panel: guardar.
create or replace function public.admin_set_zone_service_bar_order_v1(
  p_zone_id uuid, p_channel text, p_order text[])
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_channel text; v_old jsonb;
begin
  v_channel := public.admin_assert_environment(p_channel);
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  p_zone_id := public.admin_scope_zone(p_zone_id);
  if p_order is null or cardinality(p_order) <> 4
     or not (p_order @> array['ride', 'restaurants', 'delivery', 'markets']::text[]) then
    raise exception 'Orden inválido';
  end if;
  if not exists (select 1 from public.service_zones where id = p_zone_id) then
    raise exception 'Zona no encontrada';
  end if;
  v_old := public.zone_service_bar_order_v1(p_zone_id, v_channel);
  insert into public.zone_service_bar_order (zone_id, channel, service_order, updated_at, updated_by)
  values (p_zone_id, v_channel, p_order, now(), auth.uid())
  on conflict (zone_id, channel) do update
    set service_order = excluded.service_order, updated_at = now(), updated_by = auth.uid();
  perform public.admin_log_action('zone_service_bar_order', 'zone_service_bar_order',
    p_zone_id::text, jsonb_build_object('channel', v_channel, 'from', v_old, 'to', to_jsonb(p_order)));
  return jsonb_build_object('ok', true, 'channel', v_channel, 'order', to_jsonb(p_order));
end; $$;
revoke all on function public.admin_set_zone_service_bar_order_v1(uuid, text, text[]) from public, anon;
grant execute on function public.admin_set_zone_service_bar_order_v1(uuid, text, text[]) to authenticated;

-- Contexto de zona del pasajero: suma service_bar_order junto a market_modules.
-- Parche vivo: la edición debe coincidir exactamente 1 vez; si no, falla.
do $mig$
declare
  v_def text;
  v_old constant text := '''market_modules'',public.zone_market_modules_state_v1(';
  v_new constant text := '''service_bar_order'',public.zone_service_bar_order_v1(
        v_zone_id,case when v_preview then ''preview'' else ''production'' end),
      ''market_modules'',public.zone_market_modules_state_v1(';
  v_count int;
begin
  v_def := pg_get_functiondef('public.app_zone_context_v2(numeric,numeric,text,text)'::regprocedure);
  v_count := (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old);
  if v_count <> 1 then
    raise exception 'Se esperaba 1 coincidencia y hay %', v_count;
  end if;
  execute replace(v_def, v_old, v_new);
end
$mig$;
