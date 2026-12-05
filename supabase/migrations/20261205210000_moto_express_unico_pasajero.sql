-- Moto Express único para el pasajero (sin interruptor: función nativa).
-- El pasajero ya no ve ni pide «Moto Plus»: pide Moto Express. La oferta llega a
-- todos los conductores de moto (Express y Plus) y cada contraoferta lleva la
-- sombrilla según el modo con el que se conectó el conductor. El precio fijo sigue
-- siendo solo con cupón (uno por uno, al precio de Moto Express).

-- 1) Moto Plus deja de aparecer en la pantalla del pasajero (el conductor sigue igual).
update public.zone_service_catalog
   set passenger_visible = false
 where service_key = 'motorcycle_comfort';

-- 2) Una solicitud vieja o una sesión abierta que aún pida Moto Plus se convierte
--    en Moto Express antes de las demás reglas.
create or replace function public.moto_plus_request_becomes_express()
returns trigger
language plpgsql
set search_path to 'public'
as $$
begin
  if new.category = 'motorcycle_comfort' then
    new.category := 'motorcycle';
  end if;
  return new;
end $$;

drop trigger if exists a0_moto_plus_request_becomes_express on public.ride_requests;
create trigger a0_moto_plus_request_becomes_express
  before insert on public.ride_requests
  for each row execute function public.moto_plus_request_becomes_express();

-- 3) La sombrilla de la contraoferta se calcula siempre (ya no depende del interruptor
--    app_settings.moto_offer_unified_enabled).
create or replace function public.set_driver_offer_moto_umbrella()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  begin
    if exists (select 1 from public.ride_requests rr
                where rr.id = new.ride_request_id
                  and lower(coalesce(rr.category, '')) = 'motorcycle') then
      new.moto_umbrella := exists (select 1 from public.driver_profiles dp
                                    where dp.id = new.driver_id
                                      and dp.moto_service_mode = 'comfort'
                                      and dp.moto_comfort_blocked = false);
    end if;
  exception when others then
    null;
  end;
  return new;
end;
$$;

create or replace function public.refresh_pending_offers_moto_umbrella()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  begin
    if new.moto_service_mode is distinct from old.moto_service_mode
       or new.moto_comfort_blocked is distinct from old.moto_comfort_blocked then
      update public.driver_offers o
         set moto_umbrella = (new.moto_service_mode = 'comfort' and new.moto_comfort_blocked = false)
       where o.driver_id = new.id
         and o.status = 'pending'
         and o.moto_umbrella is not null;
    end if;
  exception when others then
    null;
  end;
  return new;
end;
$$;
revoke all on function public.refresh_pending_offers_moto_umbrella() from public, anon, authenticated;

-- 4) El reporte «no traía sombrilla» sigue funcionando: aplica a viajes de Moto Plus
--    antiguos y a viajes cuyo conductor ofertó «con sombrilla».
create or replace function public.moto_trip_promised_umbrella_v1(p_trip_id uuid)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select exists (
    select 1 from public.trips t
      join public.ride_requests r on r.id = t.ride_request_id
     where t.id = p_trip_id
       and (r.category = 'motorcycle_comfort'
            or exists (select 1 from public.driver_offers o
                        where o.ride_request_id = r.id
                          and o.driver_id = t.driver_id
                          and o.moto_umbrella is true))
  );
$$;
revoke all on function public.moto_trip_promised_umbrella_v1(uuid) from public, anon, authenticated;

create or replace function public.passenger_pending_umbrella_trip_v1()
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce((select jsonb_build_object('trip_id',t.id,'driver_name',coalesce(nullif(split_part(trim(u.full_name),' ',1),''),'el conductor'))
    from public.trips t join public.ride_requests r on r.id=t.ride_request_id
    left join public.users u on u.id=t.driver_id
    where t.passenger_id=auth.uid() and t.status='completed'
      and public.moto_trip_promised_umbrella_v1(t.id)
      and t.completed_at > now() - interval '2 days'
      and not exists(select 1 from public.moto_umbrella_reports m where m.trip_id=t.id)
    order by t.completed_at desc limit 1), '{}'::jsonb);
$$;

do $mig$
declare v_def text;
begin
  select pg_get_functiondef('public.passenger_report_umbrella_v1(uuid,boolean)'::regprocedure) into v_def;
  v_def := replace(v_def,
    'if v_trip.category<>''motorcycle_comfort'' then raise exception ''Este viaje no era Moto Plus''; end if;',
    'if not public.moto_trip_promised_umbrella_v1(v_trip.id) then raise exception ''Este viaje no era con sombrilla''; end if;');
  if v_def not like '%moto_trip_promised_umbrella_v1%' then raise exception 'passenger_report_umbrella_v1 no cambio'; end if;
  execute v_def;
end $mig$;
