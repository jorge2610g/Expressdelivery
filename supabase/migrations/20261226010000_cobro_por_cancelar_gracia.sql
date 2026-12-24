-- Regla del propietario (26-12-2026): el pasajero cancela gratis durante los primeros
-- 5 minutos desde que se le asignó conductor; pasados 5 minutos se cobra passenger_fee,
-- igual en driver_assigned, driver_arriving y driver_waiting. El conductor no cambia.
-- La cotización y el disparador usan esta misma función para no contradecirse.
create or replace function public.passenger_cancellation_fee_due_v1(p_trip_id uuid)
returns boolean language sql stable security definer set search_path=public as $$
  select coalesce((
    select now() >= coalesce((
        select min(h.created_at) from public.trip_status_history h
        where h.trip_id=t.id and h.status='driver_assigned'), t.created_at)
      + interval '5 minutes'
    from public.trips t where t.id=p_trip_id), false);
$$;
revoke all on function public.passenger_cancellation_fee_due_v1(uuid) from public, anon, authenticated;

create or replace function public.cancellation_fee_quote_v1(
  p_trip_id uuid, p_channel text default 'production'
) returns jsonb language plpgsql stable security definer
set search_path=public as $$
declare
  v_uid uuid:=auth.uid();
  v_channel text:=public.normalize_runtime_channel(p_channel);
  v_trip public.trips%rowtype;
  v_zone uuid;
  v_country text;
  v_currency text;
  v_role text;
  v_mode text;
  v_amount numeric:=0;
  v_waiting_at timestamptz;
  v_assigned_at timestamptz;
  v_grace integer:=0;
  v_after numeric:=0;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;
  if (v_channel='preview' and not public.is_active_audit_user(v_uid)) or
     (v_channel='production' and public.is_active_audit_user(v_uid)) then
    raise exception 'El viaje pertenece a otro entorno';
  end if;
  select t.* into v_trip from public.trips t
    where t.id=p_trip_id and t.channel=v_channel;
  if not found or v_uid not in (v_trip.passenger_id,v_trip.driver_id) then
    raise exception 'Viaje no disponible';
  end if;
  select r.zone_id,z.country_code,z.currency_code,r.service_mode
    into v_zone,v_country,v_currency,v_mode
    from public.ride_requests r
    join public.service_zones z on z.id=r.zone_id
    where r.id=v_trip.ride_request_id and r.channel=v_channel;
  if coalesce(v_mode,'taxi')<>'taxi' then
    return jsonb_build_object('trip_id',p_trip_id,'role',
      case when v_uid=v_trip.passenger_id then 'passenger' else 'driver' end,
      'fee',0,'currency',v_currency,'channel',v_channel,
      'grace_seconds',0,'fee_enabled',false);
  end if;
  if v_uid=v_trip.passenger_id then v_role:='passenger';
  else v_role:='driver'; end if;
  select h.created_at into v_waiting_at from public.trip_status_history h
    where h.trip_id=p_trip_id and h.status='driver_waiting'
    order by h.created_at desc limit 1;
  if v_role='passenger' then
    if v_trip.status in ('driver_assigned','driver_arriving','driver_waiting') then
      select case when enabled then passenger_fee else 0 end into v_amount
        from public.zone_cancellation_fee_rules
        where zone_id=v_zone and channel=v_channel;
      if not public.passenger_cancellation_fee_due_v1(p_trip_id) then
        v_after:=coalesce(v_amount,0);
        v_amount:=0;
        select h.created_at into v_assigned_at from public.trip_status_history h
          where h.trip_id=p_trip_id and h.status='driver_assigned'
          order by h.created_at asc limit 1;
        v_grace:=greatest(1,ceil(extract(epoch from(
          coalesce(v_assigned_at,v_trip.created_at)+interval '5 minutes'-now())))::integer);
      end if;
    end if;
    v_amount:=coalesce(v_amount,0);
  elsif v_trip.status in ('driver_assigned','driver_arriving') then
    select case when enabled then driver_fee else 0 end into v_amount
      from public.zone_cancellation_fee_rules
      where zone_id=v_zone and channel=v_channel;
    v_amount:=coalesce(v_amount,0);
  elsif v_trip.status='driver_waiting' and v_waiting_at is not null
        and now()<v_waiting_at+interval '5 minutes' then
    select case when enabled then driver_fee else 0 end into v_amount
      from public.zone_cancellation_fee_rules
      where zone_id=v_zone and channel=v_channel;
    v_amount:=coalesce(v_amount,0);
  end if;
  return jsonb_build_object(
    'trip_id',p_trip_id,'role',v_role,'fee',coalesce(v_amount,0),
    'currency',v_currency,'channel',v_channel,
    'grace_seconds',case
      when v_role='driver' and v_trip.status='driver_waiting'
           and v_waiting_at is not null
        then greatest(0,300-floor(extract(epoch from(now()-v_waiting_at)))::integer)
      when v_role='passenger' then v_grace
      else 0 end,
    'fee_enabled',coalesce(v_amount,0)>0
  ) || case when v_role='passenger' and v_grace>0
         then jsonb_build_object('fee_after_grace',v_after)
         else '{}'::jsonb end;
end $$;

create or replace function public.capture_trip_cancellation_fee_debt()
returns trigger language plpgsql security definer
set search_path=public as $$
declare
  v_uid uuid:=auth.uid();
  v_role text;
  v_zone uuid;
  v_country text;
  v_currency text;
  v_fee numeric:=0;
  v_waiting_at timestamptz;
  v_mode text;
begin
  if old.status in ('completed','cancelled') or new.status<>'cancelled'
     or v_uid is null or v_uid not in (new.passenger_id,new.driver_id) then
    return new;
  end if;
  if (new.channel='preview' and not public.is_active_audit_user(v_uid)) or
     (new.channel='production' and public.is_active_audit_user(v_uid)) then
    raise exception 'El viaje pertenece a otro entorno';
  end if;
  if v_uid=new.passenger_id then v_role:='passenger';
  else v_role:='driver'; end if;
  select r.zone_id,z.country_code,z.currency_code,r.service_mode
    into v_zone,v_country,v_currency,v_mode
    from public.ride_requests r
    join public.service_zones z on z.id=r.zone_id
    where r.id=new.ride_request_id;
  if v_zone is null then return new; end if;
  if coalesce(v_mode,'taxi')<>'taxi' then return new; end if;
  perform pg_advisory_xact_lock(hashtextextended(
    'zone-cancellation-fee:'||new.channel||':'||v_zone::text,0));
  if v_role='passenger' then
    if old.status in ('driver_assigned','driver_arriving','driver_waiting')
       and public.passenger_cancellation_fee_due_v1(new.id) then
      select case when enabled then passenger_fee else 0 end into v_fee
        from public.zone_cancellation_fee_rules
        where zone_id=v_zone and channel=new.channel;
    end if;
  elsif old.status in ('driver_assigned','driver_arriving') then
    select case when enabled then driver_fee else 0 end into v_fee
      from public.zone_cancellation_fee_rules
      where zone_id=v_zone and channel=new.channel;
  elsif old.status='driver_waiting' then
    select h.created_at into v_waiting_at from public.trip_status_history h
      where h.trip_id=new.id and h.status='driver_waiting'
      order by h.created_at desc limit 1;
    if v_waiting_at is not null and v_waiting_at>now()-interval '5 minutes' then
      select case when enabled then driver_fee else 0 end into v_fee
        from public.zone_cancellation_fee_rules
        where zone_id=v_zone and channel=new.channel;
    end if;
  end if;
  if coalesce(v_fee,0)>0 then
    insert into public.cancellation_fee_debts(
      user_id,trip_id,zone_id,channel,country_code,currency_code,role,
      amount,reason
    ) values(
      v_uid,new.id,v_zone,new.channel,v_country,upper(v_currency),v_role,
      v_fee,'Cancelación de viaje'
    ) on conflict(trip_id,user_id) do nothing;
  end if;
  return new;
end $$;
revoke all on function public.cancellation_fee_quote_v1(uuid,text) from public,anon;
grant execute on function public.cancellation_fee_quote_v1(uuid,text) to authenticated;
revoke all on function public.capture_trip_cancellation_fee_debt() from public,anon,authenticated;
