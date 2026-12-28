-- Servicios del conductor: solo los activos en su zona y con un interruptor por
-- servicio. «Taxi y pasajeros» deja de darse por activo en todas las ciudades.
-- El interruptor filtra qué solicitudes nuevas se le ofrecen; no toca permisos
-- ni servicios en curso. Todos empiezan encendidos.

alter table public.driver_profiles
  add column if not exists work_off text[] not null default '{}'::text[];
comment on column public.driver_profiles.work_off is
  'Servicios aprobados que el conductor apagó (ride, parcel, market).';

create or replace function public.driver_work_service_on(p_driver_id uuid, p_service_key text)
returns boolean language sql stable security definer set search_path to 'public'
as $$
  select not coalesce((select p_service_key = any(dp.work_off)
                       from public.driver_profiles dp where dp.id = p_driver_id), false);
$$;
revoke all on function public.driver_work_service_on(uuid, text) from public, anon, authenticated;
grant execute on function public.driver_work_service_on(uuid, text) to service_role;

-- Cambia un fragmento de una función vigente; falla si no es el esperado.
create or replace function pg_temp.patch(p_fn regprocedure, p_old text, p_new text)
returns void language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_new in v_def) > 0 then return; end if;
  if (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old) <> 1 then
    raise exception 'Fragmento inesperado en %', p_fn;
  end if;
  execute replace(v_def, p_old, p_new);
end $$;

select pg_temp.patch('public.work_permission_service_enabled(uuid,text,text)',
$o$    when p_service_key='ride' then true
$o$,
$n$    when p_service_key='ride' then exists (
      select 1 from public.zone_service_catalog zc
      join public.service_catalog cat on cat.service_key=zc.service_key
      where zc.zone_id=p_zone_id
        and zc.service_key in ('motorcycle','motorcycle_comfort','economy','comfort','xl')
        and zc.enabled and zc.driver_visible and cat.enabled and cat.driver_visible
        and (p_channel='preview' or not zc.preview_only))
$n$);

select pg_temp.patch('public.driver_onboarding_catalog(text,uuid,numeric,numeric)',
$o$    'services',
      ($o$,
$n$    'work_services',
      (
        select coalesce(jsonb_agg(k.key order by k.n), '[]'::jsonb)
        from (values ('ride',1),('parcel',2),('market',3)) k(key,n)
        where v_zone is not null
          and public.work_permission_service_enabled(
            v_zone, k.key, public.admin_user_runtime_environment(auth.uid()))
      ),
    'services',
      ($n$);

select pg_temp.patch('public.my_driver_work_permissions(text)',
$o$      'city',v_city,
$o$,
$n$      'city',v_city,
      'on',public.driver_work_service_on(v_uid,k.service_key),
$n$);

select pg_temp.patch('public.ride_dispatch_candidates(public.ride_requests,numeric,numeric)',
$o$    and dp.id <> p_request.passenger_id
$o$,
$n$    and dp.id <> p_request.passenger_id
    and public.driver_work_service_on(dp.id, case when p_request.service_mode = 'parcel' then 'parcel' else 'ride' end)
$n$);

select pg_temp.patch('public.queued_dispatch_candidates_v1(public.ride_requests)',
$o$    and dp.id <> p_ride.passenger_id
$o$,
$n$    and dp.id <> p_ride.passenger_id
    and public.driver_work_service_on(dp.id, 'ride')
$n$);

select pg_temp.patch('public.delivery_fixed_dispatch_candidates_v1(public.delivery_requests,numeric)',
$o$    and dp.id <> p_delivery.customer_id
$o$,
$n$    and dp.id <> p_delivery.customer_id
    and public.driver_work_service_on(dp.id, 'market')
$n$);

select pg_temp.patch('public.available_ride_requests_for_driver()',
$o$      and r.passenger_id <> v_uid
$o$,
$n$      and r.passenger_id <> v_uid
      and public.driver_work_service_on(v_uid, case when r.service_mode = 'parcel' then 'parcel' else 'ride' end)
$n$);

select pg_temp.patch('public.available_deliveries_for_driver()',
$o$    and d.courier_id is null
$o$,
$n$    and d.courier_id is null
    and public.driver_work_service_on(v_uid, case when d.marketplace_order_id is null then 'parcel' else 'market' end)
$n$);

select pg_temp.patch('public.available_deliveries_for_driver_v2(text)',
$o$    and d.courier_id is null
$o$,
$n$    and d.courier_id is null
    and public.driver_work_service_on(v_uid, case when d.marketplace_order_id is null then 'parcel' else 'market' end)
$n$);

create or replace function public.driver_set_work_service_v1(
  p_service_key text, p_on boolean, p_channel text default 'production')
returns jsonb language plpgsql security definer set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_channel text := lower(trim(coalesce(p_channel, '')));
  v_zone uuid;
  v_off text[];
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'Cuenta no autorizada';
  end if;
  if p_on is null
     or not public.driver_work_permission_allowed(v_uid, p_service_key, v_channel) then
    raise exception 'Este servicio todavía no está aprobado';
  end if;
  select zone_id, work_off into v_zone, v_off
  from public.driver_profiles where id = v_uid for update;
  if v_zone is null then raise exception 'Completa el registro de conductor y su zona'; end if;
  v_off := array_remove(v_off, p_service_key);
  if not p_on then
    v_off := v_off || p_service_key;
    if not exists (
      select 1 from unnest(array['ride','parcel','market']) k(key)
      where not k.key = any(v_off)
        and public.driver_work_permission_allowed(v_uid, k.key, v_channel)
        and public.work_permission_service_enabled(v_zone, k.key, v_channel)) then
      raise exception 'Deja al menos un servicio encendido. Para no recibir solicitudes, desconéctate.';
    end if;
  end if;
  update public.driver_profiles set work_off = v_off where id = v_uid;
  return jsonb_build_object('service_key', p_service_key, 'on', p_on);
end $$;
revoke all on function public.driver_set_work_service_v1(text, boolean, text) from public, anon;
grant execute on function public.driver_set_work_service_v1(text, boolean, text) to authenticated, service_role;
