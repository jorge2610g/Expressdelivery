-- Portada de pasajeros por entorno (pedido del propietario, 2026-12-19).
-- La lista de servicios visibles en la portada de la zona (passenger_landing_order)
-- era una sola para Prueba y Producción, y el panel solo la guardaba al configurar
-- Producción: al marcar Envíos o Market en Prueba, el servicio quedaba activo en el
-- catálogo pero la portada (y la casilla del panel) seguía sin mostrarlo.
-- Ahora Prueba tiene su propia lista (passenger_landing_order_preview). Producción no cambia.
-- En Prueba, Market se muestra con el interruptor preview_enabled y los comercios activos
-- (los de demostración viven solo en Prueba), igual que el editor del panel.

alter table public.service_zones
  add column if not exists passenger_landing_order_preview jsonb;

update public.service_zones
set passenger_landing_order_preview = passenger_landing_order
where passenger_landing_order_preview is null;

create or replace function public.admin_update_zone_landing_order_env_v1(
  p_zone_id uuid, p_channel text, p_order jsonb)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_channel text;
  v_order jsonb := coalesce(p_order, '["ride"]'::jsonb);
begin
  v_channel := public.admin_assert_environment(p_channel);
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  p_zone_id := public.admin_scope_zone(p_zone_id);
  if jsonb_typeof(v_order) <> 'array'
     or jsonb_array_length(v_order) not between 1 and 3 then
    raise exception 'Selecciona entre uno y tres servicios visibles';
  end if;
  if exists (
    select 1 from jsonb_array_elements(v_order) a(value)
    where jsonb_typeof(a.value) <> 'string'
      or a.value #>> '{}' not in ('ride','delivery','market')
  ) then
    raise exception 'El servicio seleccionado no es válido';
  end if;
  if (select count(distinct value) from jsonb_array_elements_text(v_order))
       <> jsonb_array_length(v_order) then
    raise exception 'No se pueden repetir servicios';
  end if;
  if not exists(select 1 from public.service_zones where id = p_zone_id) then
    raise exception 'Zona no encontrada';
  end if;

  if v_channel = 'preview' then
    update public.service_zones
    set passenger_landing_order_preview = v_order, updated_at = now()
    where id = p_zone_id;
  else
    update public.service_zones
    set passenger_landing_order = v_order, updated_at = now()
    where id = p_zone_id;
  end if;

  perform public.admin_log_action(
    'update_zone_landing_order', 'service_zone', p_zone_id::text,
    jsonb_build_object('channel', v_channel, 'order', v_order));
end;
$function$;

revoke all on function public.admin_update_zone_landing_order_env_v1(uuid, text, jsonb) from public, anon;
grant execute on function public.admin_update_zone_landing_order_env_v1(uuid, text, jsonb) to authenticated;

do $mig$
declare
  v_def text;
  v_edit record;
  v_count int;
begin
  for v_edit in
    select * from (values
      (1, 'public.app_zone_context_v2(numeric,numeric,text,text)'::regprocedure,
          'v_market_enabled boolean:=false;',
          'v_market_enabled boolean:=false;
  v_preview boolean:=exists(select 1 from public.account_runtime_bindings rb
                            where rb.user_id=auth.uid() and rb.environment=''preview'');'),
      (2, 'public.app_zone_context_v2(numeric,numeric,text,text)'::regprocedure,
          'z.passenger_landing_order',
          'case when v_preview then coalesce(z.passenger_landing_order_preview, z.passenger_landing_order) else z.passenger_landing_order end'),
      (3, 'public.app_zone_context_v2(numeric,numeric,text,text)'::regprocedure,
          'select coalesce(production_enabled, false)',
          'select case when v_preview then coalesce(preview_enabled, false) else coalesce(production_enabled, false) end'),
      (4, 'public.app_zone_context_v2(numeric,numeric,text,text)'::regprocedure,
          'and m.production_visible',
          'and (v_preview or m.production_visible)'),
      (5, 'public.admin_zone_list_v2()'::regprocedure,
          '''passenger_landing_order'',z.passenger_landing_order,',
          '''passenger_landing_order'',z.passenger_landing_order,
        ''passenger_landing_order_preview'',coalesce(z.passenger_landing_order_preview,z.passenger_landing_order),'),
      (6, 'public.admin_zone_list_for_country(text)'::regprocedure,
          '''passenger_landing_order'',z.passenger_landing_order,',
          '''passenger_landing_order'',z.passenger_landing_order,
          ''passenger_landing_order_preview'',coalesce(z.passenger_landing_order_preview,z.passenger_landing_order),')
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
