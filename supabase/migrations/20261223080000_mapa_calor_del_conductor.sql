-- Mapa de calor del conductor: colores según los viajes de la zona, sin
-- depender del recargo por demanda ni tocar precios. Función nueva: la anterior
-- (my_driver_heatmap_context) sigue igual para las versiones ya instaladas.
-- Entrega solo cuadrículas de unos 440 m con una intensidad de 0 a 1; nunca la
-- dirección, el punto de un pasajero ni una cantidad.
create or replace function public.my_driver_heat_glow_v1(
  p_channel text default 'production'
) returns jsonb
language plpgsql stable security definer set search_path=public
as $$
declare
  v_uid uuid:=auth.uid();
  v_channel text:=public.normalize_runtime_channel(p_channel);
  v_bound text;
  v_zone uuid;
  v_glow jsonb;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'Autenticación requerida';
  end if;
  select b.environment into v_bound
  from public.account_runtime_bindings b where b.user_id=v_uid;
  if v_channel<>coalesce(v_bound,'production') then
    raise exception 'Entorno no autorizado';
  end if;
  select dp.zone_id into v_zone
  from public.driver_profiles dp
  join public.service_zones z on z.id=dp.zone_id and z.active
  where dp.id=v_uid;
  if v_zone is null then
    return jsonb_build_object('glow','[]'::jsonb);
  end if;

  with base as (
    select round(rr.pickup_latitude/0.004)::integer cy,
           round(rr.pickup_longitude/0.004)::integer cx,
           rr.created_at,
           extract(epoch from now()-rr.created_at)/60 age_min
    from public.ride_requests rr
    where rr.zone_id=v_zone
      and rr.channel=v_channel
      and rr.created_at>=now()-interval '28 days'
      and rr.pickup_latitude is not null
      and rr.pickup_longitude is not null
      and coalesce(rr.pickup_address,'') not like '[LOADTEST:%'
  ), recent as (
    -- Lo de los últimos 30 minutos; se va apagando con el tiempo.
    select cy,cx,sum(1-age_min/30) w
    from base where age_min between 0 and 30 group by 1,2
  ), usual as (
    -- Lo habitual a esta hora (una hora antes y después), como brillo suave.
    select cy,cx,count(*)::numeric n
    from base
    where age_min>30
      and mod((extract(epoch from now()-created_at)/60)::numeric,1440)
          not between 60 and 1380
    group by 1,2 having count(*)>=3
  ), cells as (
    select coalesce(r.cy,u.cy) cy,coalesce(r.cx,u.cx) cx,
           least(1,greatest(
             case when r.w is null then 0 else 0.15+0.35*r.w end,
             coalesce(0.35*u.n/max(u.n) over (),0))) i
    from recent r full join usual u on u.cy=r.cy and u.cx=r.cx
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'latitude',(cy*0.004)::numeric(9,5),
    'longitude',(cx*0.004)::numeric(9,5),
    'intensity',round(i::numeric,2)) order by i desc),'[]'::jsonb)
  into v_glow
  from (select * from cells where i>=0.08 order by i desc limit 40) t;

  return jsonb_build_object('glow',v_glow);
end;
$$;
revoke all on function public.my_driver_heat_glow_v1(text) from public,anon;
grant execute on function public.my_driver_heat_glow_v1(text) to authenticated;
