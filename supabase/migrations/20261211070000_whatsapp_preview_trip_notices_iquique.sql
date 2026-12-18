begin;
create table public.whatsapp_preview_notice_signing (
  singleton boolean primary key check(singleton),
  secret text not null
);
insert into public.whatsapp_preview_notice_signing values(true,gen_random_uuid()::text||gen_random_uuid()::text);
alter table public.whatsapp_preview_notice_signing enable row level security;
revoke all on public.whatsapp_preview_notice_signing from public,anon,authenticated,service_role;
create table public.whatsapp_preview_notice_windows (
  passenger_id uuid primary key references public.users(id) on delete cascade,
  last_inbound_at timestamptz not null
);
create table public.whatsapp_preview_notice_rides (
  ride_id uuid primary key references public.ride_requests(id) on delete cascade,
  passenger_id uuid not null references public.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
create table public.whatsapp_preview_notice_queue (
  id uuid primary key default gen_random_uuid(),
  ride_id uuid not null references public.whatsapp_preview_notice_rides(ride_id) on delete cascade,
  subject_id uuid not null,
  kind text not null check(kind in ('driver_arriving','driver_waiting','completed','expiry')),
  created_at timestamptz not null default now(),
  wake_after timestamptz not null default now(),
  claimed_at timestamptz,
  unique(ride_id,subject_id,kind)
);
alter table public.whatsapp_preview_notice_windows enable row level security;
alter table public.whatsapp_preview_notice_rides enable row level security;
alter table public.whatsapp_preview_notice_queue enable row level security;
revoke all on public.whatsapp_preview_notice_windows,public.whatsapp_preview_notice_rides,public.whatsapp_preview_notice_queue from public,anon,authenticated,service_role;

create function public.whatsapp_preview_notice_inbound_v1(p_sender text,p_at bigint)
returns boolean language plpgsql security definer set search_path=pg_catalog,public as $$
declare u uuid; t timestamptz; v_now timestamptz:=now();
begin
  u:=public.whatsapp_chat_private_passenger(p_sender);
  if u is null or p_at is null or p_at not between extract(epoch from v_now)-300 and extract(epoch from v_now)+30 then return false; end if;
  t:=least(to_timestamp(p_at),v_now);
  insert into public.whatsapp_preview_notice_windows values(u,t)
  on conflict(passenger_id) do update set last_inbound_at=greatest(excluded.last_inbound_at,whatsapp_preview_notice_windows.last_inbound_at);
  return true;
end $$;
revoke all on function public.whatsapp_preview_notice_inbound_v1(text,bigint) from public,anon,authenticated;
grant execute on function public.whatsapp_preview_notice_inbound_v1(text,bigint) to service_role;

create function public.whatsapp_preview_notice_bind_v1()
returns trigger language plpgsql security definer set search_path=pg_catalog,public as $$
begin
  if new.channel='preview' and new.category='motorcycle' and new.service_mode='taxi' and
     new.currency='CLP' and new.whatsapp_preview_confirmed_fare is not null and
     current_setting('express.wa_chat_verified_passenger',true)=new.passenger_id::text and
     exists(select 1 from public.service_zones z where z.id=new.zone_id and z.zone_key='iquique' and z.country_code='CL') and
     exists(select 1 from public.whatsapp_preview_chat_sessions s
            where s.passenger_id=new.passenger_id and s.lease_until>now()
            and s.draft->'quote'->>'id'=new.id::text) and
     exists(select 1 from public.whatsapp_preview_notice_windows w
            where w.passenger_id=new.passenger_id and w.last_inbound_at>now()-interval '24 hours')
  then
    insert into public.whatsapp_preview_notice_rides(ride_id,passenger_id) values(new.id,new.passenger_id)
    on conflict do nothing;
  end if;
  return new;
end $$;
revoke all on function public.whatsapp_preview_notice_bind_v1() from public,anon,authenticated,service_role;
create trigger express_wa_preview_notice_bind after insert on public.ride_requests
for each row when (new.channel='preview' and new.whatsapp_preview_confirmed_fare is not null)
execute function public.whatsapp_preview_notice_bind_v1();

create function public.whatsapp_preview_notice_queue_v1()
returns trigger language plpgsql security definer set search_path=pg_catalog,public as $$
begin
  if tg_op='UPDATE' and new.status is not distinct from old.status then return new; end if;
  if exists(select 1 from public.whatsapp_preview_notice_rides l where l.ride_id=new.ride_request_id and l.passenger_id=new.passenger_id) then
    insert into public.whatsapp_preview_notice_queue(ride_id,subject_id,kind)
    values(new.ride_request_id,new.id,new.status) on conflict do nothing;
  end if;
  return new;
end $$;
revoke all on function public.whatsapp_preview_notice_queue_v1() from public,anon,authenticated,service_role;
create trigger express_wa_preview_notice_queue after insert or update of status on public.trips
for each row when (new.channel='preview' and new.status in ('driver_arriving','driver_waiting','completed'))
execute function public.whatsapp_preview_notice_queue_v1();

create function public.whatsapp_preview_notice_claim_v1(p_ticket uuid,p_sender text,p_epoch bigint,p_mac text)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public as $$
declare u uuid; v record; seen_at timestamptz; n text; placa text; pin text; vehicle_matches int;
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
   returning q.ride_id,q.subject_id,q.kind into v;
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
         (select max(nullif(btrim(dv.plate),'')) from public.driver_vehicles dv where dv.driver_id=t.driver_id and dv.is_active and dv.vehicle_type='motorcycle')
    into n,pin,vehicle_matches,placa
    from public.trips t join public.users d on d.id=t.driver_id
    join public.account_runtime_bindings a on a.user_id=t.driver_id and a.environment='preview'
   where t.id=v.subject_id and t.ride_request_id=v.ride_id and t.passenger_id=u
     and t.channel='preview' and t.status=v.kind;
  if not found or (v.kind='driver_waiting' and (pin is null or pin !~ '^[0-9]{4}$')) then return null; end if;
  return jsonb_build_object('kind',v.kind,'name',n,'plate',case when vehicle_matches=1 then left(placa,20) end,
    'pin',pin,'deadline',extract(epoch from seen_at+interval '24 hours')*1000);
end $$;
revoke all on function public.whatsapp_preview_notice_claim_v1(uuid,text,bigint,text) from public,anon,authenticated;
grant execute on function public.whatsapp_preview_notice_claim_v1(uuid,text,bigint,text) to service_role;

create function public.whatsapp_preview_notice_tick_v1()
returns void language plpgsql security definer set search_path=pg_catalog,public as $$
declare job uuid;
begin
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
     order by created_at limit 12 for update skip locked
  loop
    perform net.http_post(url:='https://zgpijrznvaskgcmauwxx.supabase.co/functions/v1/whatsapp-chat-notices',
      headers:='{"Content-Type":"application/json"}'::jsonb,body:=jsonb_build_object('ticket',job),timeout_milliseconds:=8000);
    update public.whatsapp_preview_notice_queue set wake_after=now()+interval '30 seconds' where id=job;
  end loop;
  delete from public.whatsapp_preview_notice_rides where created_at<now()-interval '2 days';
  delete from public.whatsapp_preview_notice_windows where last_inbound_at<now()-interval '2 days';
end $$;
revoke all on function public.whatsapp_preview_notice_tick_v1() from public,anon,authenticated,service_role;
select cron.schedule('express-wa-preview-trip-notices','10 seconds',$job$select public.whatsapp_preview_notice_tick_v1();$job$);
commit;
