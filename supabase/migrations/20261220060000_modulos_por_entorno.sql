-- Módulos del pasajero por entorno (Prueba / Producción): Restaurante y Supermercado.
-- Viajes y Envíos ya se separan por entorno (zone_service_catalog_base y
-- passenger_landing_order_preview). Aquí se separa Market.
-- No cambia datos de Producción: las columnas preview_* de hoy ya son iguales a
-- production_*, así que Prueba arranca idéntica a Producción.

-- 1) Fuera los disparadores que obligaban preview = producción (ANTES de insertar el demo).
do $mig$
declare
  v_table text;
begin
  foreach v_table in array array[
    'marketplace_banners',
    'marketplace_categories',
    'marketplace_coupons',
    'marketplace_home_sections',
    'marketplace_menu_sections',
    'marketplace_merchants',
    'marketplace_plus_plans'
  ] loop
    execute format('drop trigger if exists sync_shared_environment_visibility on public.%I', v_table);
  end loop;
end
$mig$;

drop trigger if exists sync_shared_environment_availability on public.marketplace_settings;
drop trigger if exists sync_shared_environment_availability on public.marketplace_zone_settings;
drop function if exists public.sync_shared_marketplace_visibility();
drop function if exists public.sync_shared_marketplace_availability();

-- 2) Estado de Restaurante / Supermercado por zona y entorno.
create table if not exists public.zone_market_module_env (
  zone_id uuid not null references public.service_zones(id) on delete cascade,
  channel text not null check (channel in ('preview', 'production')),
  module_key text not null check (module_key in ('restaurants', 'markets')),
  state text not null check (state in ('active', 'coming_soon', 'hidden')),
  updated_at timestamptz not null default now(),
  updated_by uuid,
  primary key (zone_id, channel, module_key)
);
alter table public.zone_market_module_env enable row level security;
revoke all on public.zone_market_module_env from public, anon, authenticated;

insert into public.zone_market_module_env (zone_id, channel, module_key, state)
select z.id, c.channel, m.module_key,
       case m.module_key when 'restaurants' then 'active' else 'coming_soon' end
from public.service_zones z
cross join (values ('preview'), ('production')) as c(channel)
cross join (values ('restaurants'), ('markets')) as m(module_key)
on conflict (zone_id, channel, module_key) do nothing;

-- Zonas nuevas: se siembran en ambos entornos (y si falta una fila, se lee el valor por defecto).
create or replace function public.seed_zone_market_module_rows()
returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  insert into public.zone_market_module_env (zone_id, channel, module_key, state)
  select new.id, c.channel, m.module_key,
         case m.module_key when 'restaurants' then 'active' else 'coming_soon' end
  from (values ('preview'), ('production')) as c(channel)
  cross join (values ('restaurants'), ('markets')) as m(module_key)
  on conflict (zone_id, channel, module_key) do nothing;
  return new;
end; $$;

drop trigger if exists seed_zone_market_module_rows on public.service_zones;
create trigger seed_zone_market_module_rows
after insert on public.service_zones
for each row execute function public.seed_zone_market_module_rows();

-- Estado resuelto de una zona y entorno (con valores por defecto si falta la fila).
create or replace function public.zone_market_modules_state_v1(p_zone_id uuid, p_channel text)
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $$
  select jsonb_build_object(
    'restaurants', coalesce((select e.state from public.zone_market_module_env e
        where e.zone_id = p_zone_id and e.channel = p_channel and e.module_key = 'restaurants'), 'active'),
    'markets', coalesce((select e.state from public.zone_market_module_env e
        where e.zone_id = p_zone_id and e.channel = p_channel and e.module_key = 'markets'), 'coming_soon')
  );
$$;
revoke all on function public.zone_market_modules_state_v1(uuid, text) from public, anon;
grant execute on function public.zone_market_modules_state_v1(uuid, text) to authenticated, service_role;

-- 3) RPC del panel.
create or replace function public.admin_zone_market_modules_v1(p_zone_id uuid, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_channel text; v_state jsonb;
begin
  v_channel := public.admin_assert_environment(p_channel);
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  p_zone_id := public.admin_scope_zone(p_zone_id);
  v_state := public.zone_market_modules_state_v1(p_zone_id, v_channel);
  return jsonb_build_array(
    jsonb_build_object('module_key', 'restaurants', 'state', v_state->>'restaurants'),
    jsonb_build_object('module_key', 'markets', 'state', v_state->>'markets'));
end; $$;
revoke all on function public.admin_zone_market_modules_v1(uuid, text) from public, anon;
grant execute on function public.admin_zone_market_modules_v1(uuid, text) to authenticated;

create or replace function public.admin_set_zone_market_module_v1(
  p_zone_id uuid, p_channel text, p_module_key text, p_state text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_channel text; v_old text;
begin
  v_channel := public.admin_assert_environment(p_channel);
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  p_zone_id := public.admin_scope_zone(p_zone_id);
  if p_module_key not in ('restaurants', 'markets') then raise exception 'Módulo inválido'; end if;
  if p_state not in ('active', 'coming_soon', 'hidden') then raise exception 'Estado inválido'; end if;
  if not exists (select 1 from public.service_zones where id = p_zone_id) then
    raise exception 'Zona no encontrada';
  end if;
  v_old := public.zone_market_modules_state_v1(p_zone_id, v_channel)->>p_module_key;
  insert into public.zone_market_module_env (zone_id, channel, module_key, state, updated_at, updated_by)
  values (p_zone_id, v_channel, p_module_key, p_state, now(), auth.uid())
  on conflict (zone_id, channel, module_key) do update
    set state = excluded.state, updated_at = now(), updated_by = auth.uid();
  perform public.admin_log_action('zone_market_module', 'zone_market_module',
    p_zone_id::text || ':' || p_module_key,
    jsonb_build_object('channel', v_channel, 'from', v_old, 'to', p_state));
  return jsonb_build_object('ok', true, 'module_key', p_module_key, 'state', p_state, 'channel', v_channel);
end; $$;
revoke all on function public.admin_set_zone_market_module_v1(uuid, text, text, text) from public, anon;
grant execute on function public.admin_set_zone_market_module_v1(uuid, text, text, text) to authenticated;

-- 4) Contexto de zona del pasajero (v3 envuelve a v2): parche vivo e idempotente.
-- Cada edición debe coincidir exactamente 1 vez; si ya se aplicó (0 coincidencias) la
-- migración falla en vez de duplicar el cambio.
do $mig$
declare
  v_def text;
  v_edit record;
  v_count int;
begin
  for v_edit in
    select * from (values
      (1, 'public.app_zone_context_v2(numeric,numeric,text,text)'::regprocedure,
          'and (v_preview or m.production_visible)',
          'and case when v_preview then m.preview_visible else m.production_visible end'),
      (2, 'public.app_zone_context_v2(numeric,numeric,text,text)'::regprocedure,
          '''modules'',coalesce(v_modules,''[]''::jsonb)',
          '''modules'',coalesce(v_modules,''[]''::jsonb),
      ''market_modules'',public.zone_market_modules_state_v1(
        v_zone_id,case when v_preview then ''preview'' else ''production'' end)')
    ) e(n, fn, old_text, new_text)
    order by n
  loop
    v_def := pg_get_functiondef(v_edit.fn);
    v_count := (length(v_def) - length(replace(v_def, v_edit.old_text, ''))) / length(v_edit.old_text);
    if v_count <> 1 then
      raise exception 'Edición %: se esperaba 1 coincidencia y hay %', v_edit.n, v_count;
    end if;
    execute replace(v_def, v_edit.old_text, v_edit.new_text);
  end loop;
end
$mig$;

-- 5) Supermercado demo SOLO en Prueba (Iquique). Idempotente.
do $mig$
declare
  v_zone constant uuid := 'c3fb9bfd-22b9-49e3-94fc-3b9f98fe5e89';
  v_merchant uuid;
  v_section uuid;
  v_sort int := 0;
  v_entry jsonb;
  v_sec jsonb;
begin
  if not exists (select 1 from public.service_zones where id = v_zone) then
    return;
  end if;

  select id into v_merchant from public.marketplace_merchants
  where zone_id = v_zone and category_key = 'markets' and name = 'Supermercado Express DEMO'
  limit 1;

  if v_merchant is null then
    insert into public.marketplace_merchants(
      zone_id, category_key, name, description, active, preview_visible,
      production_visible, rating, eta_min_minutes, eta_max_minutes,
      delivery_fee, sort_order, address, business_hours, open_override, tags
    ) values (
      v_zone, 'markets', 'Supermercado Express DEMO',
      'Abarrotes, lácteos, bebidas y limpieza · SUPERMERCADO DE PRUEBA',
      true, true, false, 4.8, 25, 45, 0, 900,
      'Dirección simulada · Iquique · NO ES UN COMERCIO REAL',
      '{"mon":{"open":"07:00","close":"23:00"},"tue":{"open":"07:00","close":"23:00"},"wed":{"open":"07:00","close":"23:00"},"thu":{"open":"07:00","close":"23:00"},"fri":{"open":"07:00","close":"23:00"},"sat":{"open":"07:00","close":"23:00"},"sun":{"open":"07:00","close":"23:00"}}'::jsonb,
      true,
      array['DEMO','PRUEBA','SIN DINERO REAL']::text[]
    ) returning id into v_merchant;

    for v_sec in select value from jsonb_array_elements(
      '[{"key":"abarrotes","label":"Abarrotes"},
        {"key":"lacteos","label":"Lácteos y huevos"},
        {"key":"bebidas","label":"Bebidas"},
        {"key":"limpieza","label":"Limpieza"}]'::jsonb) loop
      v_sort := v_sort + 1;
      insert into public.marketplace_menu_sections(
        merchant_id, section_key, name, sort_order, active, preview_visible, production_visible
      ) values (v_merchant, v_sec->>'key', v_sec->>'label', v_sort * 10, true, true, false);
    end loop;

    v_sort := 0;
    for v_entry in select value from jsonb_array_elements(
      '[{"n":"Arroz 1 kg","d":"Arroz grano largo","s":"abarrotes","p":1590},
        {"n":"Fideos 400 g","d":"Fideos espagueti","s":"abarrotes","p":990},
        {"n":"Aceite 1 L","d":"Aceite vegetal","s":"abarrotes","p":2990},
        {"n":"Leche 1 L","d":"Leche entera","s":"lacteos","p":1190},
        {"n":"Huevos x12","d":"Docena de huevos","s":"lacteos","p":3490},
        {"n":"Yogur","d":"Yogur individual","s":"lacteos","p":1890},
        {"n":"Agua mineral","d":"Agua sin gas","s":"bebidas","p":890},
        {"n":"Bebida 1,5 L","d":"Bebida gaseosa","s":"bebidas","p":1790},
        {"n":"Detergente","d":"Detergente líquido","s":"limpieza","p":3990},
        {"n":"Papel higiénico x4","d":"Pack de 4 rollos","s":"limpieza","p":2490}]'::jsonb) loop
      v_sort := v_sort + 1;
      select id into v_section from public.marketplace_menu_sections
      where merchant_id = v_merchant and section_key = v_entry->>'s';
      insert into public.marketplace_products(
        merchant_id, menu_section_id, name, description, price, currency_code,
        active, sort_order, is_featured, tags
      ) values (
        v_merchant, v_section, v_entry->>'n', v_entry->>'d', (v_entry->>'p')::numeric, 'CLP',
        true, v_sort * 10, v_sort <= 2, array['DEMO','PRUEBA']::text[]);
    end loop;

    insert into public.marketplace_plus_merchant_benefits(
      merchant_id, enabled, discount_percent, free_delivery, exclusive_promo, funded_by
    ) values (v_merchant, false, 0, false, false, 'express')
    on conflict (merchant_id) do nothing;
  end if;

  -- Supermercado activo en Iquique solo para Prueba.
  insert into public.zone_market_module_env (zone_id, channel, module_key, state)
  values (v_zone, 'preview', 'markets', 'active')
  on conflict (zone_id, channel, module_key) do update set state = 'active', updated_at = now();
end
$mig$;
