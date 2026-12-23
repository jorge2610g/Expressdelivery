-- 1. La app recibe qué vehículos de Envíos están activos en la ciudad
--    (`parcel_vehicles`: moto, auto, carga) para no mostrar los apagados.
-- 2. «Pedidos de restaurantes» del conductor dependía de Envíos. Ahora depende
--    de que Restaurante o Súper estén activos en la ciudad y el entorno.
create or replace function public.app_zone_context_v3(
  p_lat numeric, p_lng numeric, p_for text default 'passenger'::text,
  p_channel text default 'production'::text)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare
  v_base jsonb;
  v_zone_id uuid;
  v_methods jsonb := '[]'::jsonb;
  v_first jsonb;
  v_parcel jsonb := '[]'::jsonb;
begin
  -- Zone, coverage and service visibility are shared. Payment methods retain
  -- channel-specific provider configuration for safe Preview payment testing.
  v_base := public.app_zone_context_v2(p_lat, p_lng, p_for, p_channel);
  if coalesce((v_base->>'inside_coverage')::boolean, false) = false then
    return v_base || jsonb_build_object('payment_methods', '[]'::jsonb);
  end if;

  v_zone_id := nullif(v_base->'zone'->>'id', '')::uuid;
  v_methods := public.zone_ride_payment_methods(v_zone_id, p_channel);
  v_first := case
    when jsonb_array_length(v_methods) > 0 then v_methods->0
    else null
  end;

  -- La vista ya filtra por el entorno de la cuenta.
  select coalesce(jsonb_agg(replace(c.service_key,'parcel_','')
           order by array_position(array['parcel_moto','parcel_auto','parcel_carga'],c.service_key)),
         '[]'::jsonb)
  into v_parcel
  from public.zone_service_catalog c
  where c.zone_id=v_zone_id
    and c.service_key in ('parcel_moto','parcel_auto','parcel_carga')
    and c.enabled and not coalesce(c.coming_soon,false)
    and (not coalesce(c.preview_only,false)
         or exists(select 1 from public.account_runtime_bindings rb
                   where rb.user_id=auth.uid() and rb.environment='preview'));

  return v_base || jsonb_build_object(
    'payment_methods', v_methods,
    'payment', case when v_first is null then null else jsonb_build_object(
      'provider', v_first->>'provider_key',
      'method', v_first->>'provider_key',
      'label', v_first->>'display_name',
      'enabled', true
    ) end,
    'parcel_vehicles', v_parcel
  );
end;
$function$;

create or replace function public.work_permission_service_enabled(
  p_zone_id uuid, p_service_key text, p_channel text)
returns boolean
language sql
stable security definer
set search_path to 'public'
as $function$
  select case
    when p_service_key='ride' then true
    when p_service_key not in ('parcel','market') or p_zone_id is null
         or p_channel not in ('preview','production') then false
    when p_service_key='market' then
      coalesce((select case when p_channel='preview' then s.preview_enabled
                            else s.production_enabled end
                from public.marketplace_settings s where s.id=true),false)
      and exists(
        select 1 from public.service_zones z
        where z.id=p_zone_id
          and coalesce(
            case when p_channel='preview'
              then coalesce(z.passenger_landing_order_preview,z.passenger_landing_order)
              else z.passenger_landing_order end,
            '["ride","delivery","market"]'::jsonb) ? 'market')
      and exists(
        select 1
        from jsonb_each_text(public.zone_market_modules_state_v1(p_zone_id,p_channel)) m
        join public.marketplace_merchants x
          on x.category_key=m.key and x.zone_id=p_zone_id and x.active
         and case when p_channel='preview' then x.preview_visible else x.production_visible end
        where m.value='active')
    else exists (
      select 1
      from public.zone_service_catalog zc
      join public.service_catalog cat on cat.service_key='delivery'
      left join public.admin_environment_config a
        on p_channel='preview' and a.environment='preview'
       and a.module='zone_services'
       and a.record_key=zc.zone_id::text || ':delivery'
      where zc.zone_id=p_zone_id and zc.service_key='delivery'
        and cat.enabled and cat.driver_visible
        and case when p_channel='preview'
              then coalesce((a.payload->>'enabled')::boolean,false)
              else zc.enabled end
        and case when p_channel='preview'
              then coalesce((a.payload->>'driver_visible')::boolean,false)
              else zc.driver_visible end
    ) end;
$function$;
