-- Emit one signed reassignment notice for each actual driver change in the Iquique pilot.
alter table public.whatsapp_preview_notice_queue
  add column event_seq bigint generated always as identity,
  add column assigned_driver_id uuid,
  add column assignment_generation uuid not null default '00000000-0000-0000-0000-000000000000'::uuid;
alter table public.whatsapp_preview_notice_queue
  drop constraint whatsapp_preview_notice_queue_kind_check,
  drop constraint whatsapp_preview_notice_queue_ride_id_subject_id_kind_key,
  add constraint whatsapp_preview_notice_queue_kind_check
    check (kind in ('driver_arriving','driver_reassigned','driver_waiting','in_progress','completed','expiry')),
  add constraint whatsapp_preview_notice_queue_notice_generation_key unique (ride_id,subject_id,kind,assignment_generation);
create index whatsapp_preview_notice_queue_latest_assignment
  on public.whatsapp_preview_notice_queue (ride_id,subject_id,event_seq desc)
  where kind='driver_reassigned';
create or replace function public.whatsapp_preview_notice_queue_v1()
returns trigger
language plpgsql security definer set search_path to 'pg_catalog','public'
as $function$
declare
  v_initial constant uuid := '00000000-0000-0000-0000-000000000000';
  v_generation uuid := v_initial;
  v_reassigned boolean := false;
  v_status_changed boolean := true;
begin
  if tg_op='UPDATE' then
    v_status_changed:=new.status is distinct from old.status;
    if not v_status_changed and new.driver_id is not distinct from old.driver_id then return new; end if;
  end if;
  if not exists(
    select 1 from public.whatsapp_preview_notice_rides l
    join public.ride_requests r on r.id=l.ride_id and r.passenger_id=l.passenger_id and r.channel='preview'
    join public.service_zones z on z.id=r.zone_id and z.zone_key='iquique' and z.country_code='CL'
    where l.ride_id=new.ride_request_id and l.passenger_id=new.passenger_id
  ) then return new; end if;

  if tg_op='UPDATE' and new.status in ('driver_assigned','driver_arriving','driver_waiting')
     and new.driver_id is not null and new.driver_id is distinct from old.driver_id then
    v_reassigned:=old.driver_id is not null or exists(
      select 1 from public.whatsapp_preview_notice_queue k
      where k.ride_id=new.ride_request_id and k.subject_id=new.id
        and k.kind in ('driver_arriving','driver_waiting','driver_reassigned')
    );
  end if;

  if v_reassigned then
    v_generation:=gen_random_uuid();
    insert into public.whatsapp_preview_notice_queue(ride_id,subject_id,kind,assigned_driver_id,assignment_generation)
    values(new.ride_request_id,new.id,'driver_reassigned',new.driver_id,v_generation);
  elsif new.status in ('driver_arriving','driver_waiting') then
    select coalesce((
      select k.assignment_generation from public.whatsapp_preview_notice_queue k
      where k.ride_id=new.ride_request_id and k.subject_id=new.id and k.kind='driver_reassigned'
      order by k.event_seq desc limit 1
    ),v_initial) into v_generation;
  end if;

  if (v_status_changed or (v_reassigned and new.status='driver_waiting'))
     and new.status in ('driver_arriving','driver_waiting','in_progress','completed')
     and not (v_reassigned and new.status='driver_arriving') then
    insert into public.whatsapp_preview_notice_queue(ride_id,subject_id,kind,assigned_driver_id,assignment_generation)
    values(new.ride_request_id,new.id,new.status,
      case when new.status in ('driver_arriving','driver_waiting') then new.driver_id end,v_generation)
    on conflict do nothing;
  end if;
  return new;
end
$function$;
drop trigger express_wa_preview_notice_queue on public.trips;
create trigger express_wa_preview_notice_queue
  after insert or update of status,driver_id on public.trips
  for each row when (new.channel='preview' and new.status in ('driver_assigned','driver_arriving','driver_waiting','in_progress','completed'))
  execute function public.whatsapp_preview_notice_queue_v1();
CREATE OR REPLACE FUNCTION public.whatsapp_preview_notice_claim_v1(p_ticket uuid, p_sender text, p_epoch bigint, p_mac text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare u uuid; v record; seen_at timestamptz; n text; placa text; pin text; vehicle_matches int; vehicle jsonb; share_token text;
begin
  if p_ticket is null or p_epoch is null or p_mac is null or p_mac !~ '^[0-9a-f]{64}$'
     or p_epoch not between extract(epoch from now())-45 and extract(epoch from now())+5
     or not exists(select 1 from public.whatsapp_preview_notice_signing k where k.singleton
          and encode(extensions.hmac(p_ticket::text||':'||p_epoch::text,k.secret,'sha256'),'hex')=p_mac)
  then return null; end if;
  u:=public.whatsapp_chat_private_passenger(p_sender);
  if u is null then return null; end if;
  update public.whatsapp_preview_notice_queue q set claimed_at=now()
   where q.id=p_ticket and q.claimed_at is null and q.created_at>now()-interval '6 minutes'
   and exists(select 1 from public.whatsapp_preview_notice_rides l where l.ride_id=q.ride_id and l.passenger_id=u)
   returning q.ride_id,q.subject_id,q.kind,q.assigned_driver_id,q.assignment_generation into v;
  if not found then return null; end if;
  select w.last_inbound_at into seen_at from public.whatsapp_preview_notice_windows w where w.passenger_id=u;
  if seen_at is null or seen_at+interval '24 hours'<=now()+interval '20 seconds' then return null; end if;
  if v.kind='expiry' then
    if seen_at+interval '24 hours'>now()+interval '15 minutes' or not exists (
      select 1 from public.ride_requests r where r.id=v.ride_id and r.passenger_id=u and r.channel='preview'
      and r.status in ('searching','offers_received') and r.expires_at>now()
    ) then return null; end if;
    return jsonb_build_object('kind',v.kind,'deadline',extract(epoch from seen_at+interval '24 hours')*1000);
  end if;
  select left(nullif(btrim(d.full_name),''),70),
         case when v.kind='driver_waiting' then t.boarding_pin end,
         (select count(*) from public.driver_vehicles dv where dv.driver_id=t.driver_id and dv.is_active and dv.vehicle_type='motorcycle'),
         (select max(nullif(btrim(dv.plate),'')) from public.driver_vehicles dv where dv.driver_id=t.driver_id and dv.is_active and dv.vehicle_type='motorcycle'),
         (select jsonb_build_object('brand',left(dv.brand,30),'model',left(dv.model,35),'color',left(dv.color,25))
           from public.driver_vehicles dv where dv.driver_id=t.driver_id and dv.is_active and dv.vehicle_type='motorcycle' limit 1)
    into n,pin,vehicle_matches,placa,vehicle
    from public.trips t join public.users d on d.id=t.driver_id
    join public.account_runtime_bindings a on a.user_id=t.driver_id and a.environment='preview'
   where t.id=v.subject_id and t.ride_request_id=v.ride_id and t.passenger_id=u
     and t.channel='preview'
     and (t.status=v.kind or (v.kind='driver_reassigned'
          and t.status in ('driver_assigned','driver_arriving','driver_waiting')))
     and (v.assigned_driver_id is null or t.driver_id=v.assigned_driver_id)
     and (v.kind not in ('driver_arriving','driver_waiting','driver_reassigned') or
       v.assignment_generation=coalesce((
         select k.assignment_generation from public.whatsapp_preview_notice_queue k
         where k.ride_id=v.ride_id and k.subject_id=v.subject_id and k.kind='driver_reassigned'
         order by k.event_seq desc limit 1
       ),'00000000-0000-0000-0000-000000000000'::uuid));
  if not found or (v.kind='driver_waiting' and (pin is null or pin !~ '^[0-9]{4}$')) then return null; end if;
  -- Only the signed, one-use assignment notice for this authorized test passenger can mint a map link.
  if v.kind in ('driver_arriving','driver_reassigned') and exists (
    select 1 from public.ride_requests r join public.service_zones z on z.id=r.zone_id
    where r.id=v.ride_id and r.passenger_id=u and r.channel='preview'
      and z.zone_key='iquique' and z.country_code='CL'
  ) and exists (select 1 from public.app_settings a where a.id=true and a.share_trip_enabled is true) then
    begin
      share_token:=encode(extensions.gen_random_bytes(32),'hex');
      insert into public.trip_share_links(trip_id,passenger_id,channel,token_hash,expires_at)
      values (v.subject_id,u,'preview',encode(extensions.digest(share_token,'sha256'),'hex'),now()+interval '2 hours');
    exception when others then
      -- A tracking link must never stop the ordinary ride notice.
      share_token:=null;
    end;
  end if;
  return jsonb_build_object('kind',v.kind,'name',n,'plate',case when vehicle_matches=1 then left(placa,20) end,
     'vehicle',case when vehicle_matches=1 then vehicle end,'pin',pin,'share_token',share_token,'deadline',extract(epoch from seen_at+interval '24 hours')*1000);
end $function$;
CREATE OR REPLACE FUNCTION public.whatsapp_preview_notice_tick_v1()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare job uuid; e bigint:=floor(extract(epoch from now())); k text;
begin
  select secret into strict k from public.whatsapp_preview_notice_signing where singleton;
  insert into public.whatsapp_preview_notice_queue(ride_id,subject_id,kind)
  select l.ride_id,l.ride_id,'expiry' from public.whatsapp_preview_notice_rides l
    join public.whatsapp_preview_notice_windows w on w.passenger_id=l.passenger_id
    join public.ride_requests r on r.id=l.ride_id and r.passenger_id=l.passenger_id
   where r.channel='preview' and r.status in ('searching','offers_received') and r.expires_at>now()
    and w.last_inbound_at+interval '24 hours'>now()+interval '20 seconds'
    and w.last_inbound_at+interval '24 hours'<=now()+interval '15 minutes'
  on conflict do nothing;
  for job in
    select id from public.whatsapp_preview_notice_queue
     where claimed_at is null and created_at>now()-interval '6 minutes' and wake_after<=now()
     order by created_at,event_seq limit 12 for update skip locked
  loop
    perform net.http_post(url:='https://zgpijrznvaskgcmauwxx.supabase.co/functions/v1/whatsapp-chat-notices',
      headers:='{"Content-Type":"application/json"}'::jsonb,body:=jsonb_build_object('ticket',job,'epoch',e,'mac',encode(extensions.hmac(job::text||':'||e::text,k,'sha256'),'hex')),timeout_milliseconds:=8000);
    update public.whatsapp_preview_notice_queue set wake_after=now()+interval '30 seconds' where id=job;
  end loop;
  delete from public.whatsapp_preview_notice_rides where created_at<now()-interval '2 days';
  delete from public.whatsapp_preview_notice_windows where last_inbound_at<now()-interval '2 days';
end $function$;
