begin;
create table public.whatsapp_preview_sim_debt (
 ride_id uuid primary key references public.whatsapp_preview_notice_rides(ride_id) on delete cascade,
 passenger_id uuid not null references public.users(id) on delete cascade,
 invoice uuid not null unique default gen_random_uuid(),
 amount_bob smallint not null check(amount_bob=2),
 created_at timestamptz not null default now(),
 qr_shown_at timestamptz,
 settled_at timestamptz
);
create table public.whatsapp_preview_sim_receipt (
 msg_hash text primary key check(msg_hash~'^[0-9a-f]{64}$'),
 ticket uuid unique references public.whatsapp_preview_notice_queue(id) on delete cascade,
 delivered_at timestamptz,
 created_at timestamptz not null default now()
);
alter table public.whatsapp_preview_sim_debt enable row level security;
alter table public.whatsapp_preview_sim_receipt enable row level security;
revoke all on public.whatsapp_preview_sim_debt,public.whatsapp_preview_sim_receipt from public,anon,authenticated,service_role;

create function public.whatsapp_preview_sim_record_notice(p_ticket uuid,p_sender text,p_hash text)
returns boolean language plpgsql security definer set search_path=pg_catalog,public as $$
declare u uuid:=public.whatsapp_chat_private_passenger(p_sender);
begin
 if u is null or coalesce(p_hash,'') !~ '^[0-9a-f]{64}$' or not exists(
  select 1 from public.whatsapp_preview_notice_queue q join public.whatsapp_preview_notice_rides l on l.ride_id=q.ride_id
  where q.id=p_ticket and q.kind='driver_arriving' and q.claimed_at>now()-interval '1 minute' and l.passenger_id=u
 ) then return false; end if;
 insert into public.whatsapp_preview_sim_receipt(msg_hash,ticket) values(p_hash,p_ticket)
 on conflict(msg_hash) do update set ticket=excluded.ticket where whatsapp_preview_sim_receipt.ticket is null;
 return found;
end $$;

create function public.whatsapp_preview_sim_notice_delivered(p_sender text,p_hash text,p_at bigint)
returns boolean language plpgsql security definer set search_path=pg_catalog,public as $$
declare u uuid:=public.whatsapp_chat_private_passenger(p_sender);
begin
 if u is null or coalesce(p_hash,'') !~ '^[0-9a-f]{64}$' or p_at is null
 or p_at not between extract(epoch from now())-600 and extract(epoch from now())+30 then return false; end if;
 if not exists(select 1 from public.whatsapp_preview_notice_queue q join public.whatsapp_preview_notice_rides l on l.ride_id=q.ride_id
 where q.kind='driver_arriving' and q.claimed_at>now()-interval '10 minutes' and l.passenger_id=u) then return false; end if;
 insert into public.whatsapp_preview_sim_receipt(msg_hash,delivered_at) values(p_hash,least(to_timestamp(p_at),now()))
 on conflict(msg_hash) do update set delivered_at=coalesce(whatsapp_preview_sim_receipt.delivered_at,excluded.delivered_at);
 delete from public.whatsapp_preview_sim_receipt where ticket is null and created_at<now()-interval '30 minutes';
 return true;
end $$;

create function public.whatsapp_preview_sim_debt_state(p_sender text,p_lease uuid,p_op text,p_invoice uuid default null)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public as $$
declare u uuid:=public.whatsapp_chat_private_lease_user(p_sender,p_lease);
 row_data record;
begin
 if p_op not in ('read','qr','pay') then return null; end if;
 if p_op='qr' then
  update public.whatsapp_preview_sim_debt set qr_shown_at=coalesce(qr_shown_at,now())
   where invoice=p_invoice and passenger_id=u and settled_at is null;
  if not found then return jsonb_build_object('state','unavailable');end if;
 elsif p_op='pay' then
  update public.whatsapp_preview_sim_debt set settled_at=now()
   where invoice=p_invoice and passenger_id=u and qr_shown_at is not null and settled_at is null;
  if found or exists(select 1 from public.whatsapp_preview_sim_debt where invoice=p_invoice and passenger_id=u and settled_at is not null)
  then return jsonb_build_object('state','paid');end if;
  return jsonb_build_object('state','unavailable');
 end if;
 select d.invoice,d.amount_bob,d.created_at,left(rr.pickup_address,75) origin,left(rr.destination_address,75) destination into row_data
  from public.whatsapp_preview_sim_debt d join public.ride_requests rr on rr.id=d.ride_id and rr.passenger_id=u and rr.channel='preview'
  where d.passenger_id=u and d.settled_at is null and (p_op='read' or d.invoice=p_invoice)
  order by d.created_at limit 1;
 if not found then return jsonb_build_object('state','clear');end if;
 return jsonb_build_object('state','due','invoice',row_data.invoice,'amount',row_data.amount_bob,
  'when',to_char(row_data.created_at at time zone 'America/Santiago','DD/MM/YYYY HH24:MI'),
  'from',row_data.origin,'to',row_data.destination);
end $$;

create function public.whatsapp_preview_sim_confirm(p_sender text,p_lease uuid,p_request uuid)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public as $$
declare u uuid:=public.whatsapp_chat_private_lease_user(p_sender,p_lease); outstanding jsonb;
begin
 outstanding:=public.whatsapp_preview_sim_debt_state(p_sender,p_lease,'read');
 if outstanding->>'state'='due' then return jsonb_build_object('state','debt','debt',outstanding);end if;
 return public.whatsapp_chat_preview_confirm_v1(p_sender,p_lease,p_request);
end $$;

create function public.whatsapp_preview_sim_cancel(p_sender text,p_lease uuid,p_ride uuid,p_consented_amount integer default null)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public as $$
declare u uuid:=public.whatsapp_chat_private_lease_user(p_sender,p_lease); r public.ride_requests%rowtype;t public.trips%rowtype; amount integer:=0;
begin
 if p_ride is null or not exists(select 1 from public.whatsapp_preview_chat_sessions s where s.passenger_id=u and s.last_ride=p_ride and s.lease=p_lease)
   or not exists(select 1 from public.whatsapp_preview_notice_rides l where l.ride_id=p_ride and l.passenger_id=u) then return jsonb_build_object('state','unavailable');end if;
 select * into r from public.ride_requests rr where rr.id=p_ride and rr.passenger_id=u and rr.channel='preview' and rr.whatsapp_preview_confirmed_fare is not null and rr.service_mode='taxi' and rr.category='motorcycle' for update;
 if not found then return jsonb_build_object('state','unavailable');end if;
 if r.status='cancelled' then
  return jsonb_build_object('state','cancelled','amount',coalesce((select d.amount_bob from public.whatsapp_preview_sim_debt d where d.ride_id=p_ride),0));
 end if;
 if r.status not in ('searching','offers_received','driver_selected') then return jsonb_build_object('state','unavailable');end if;
 select * into t from public.trips tr where tr.ride_request_id=p_ride and tr.passenger_id=u and tr.channel='preview'
 order by tr.created_at desc limit 1 for update;
 if t.id is not null and t.status not in ('driver_assigned','driver_arriving') then return jsonb_build_object('state','unavailable');end if;
 if r.status='driver_selected' and t.id is null then return jsonb_build_object('state','unavailable');end if;
 if t.id is not null and not exists(select 1 from public.account_runtime_bindings a where a.user_id=t.driver_id and a.environment='preview') then return jsonb_build_object('state','unavailable');end if;
 if t.status='driver_arriving' and exists(select 1 from public.whatsapp_preview_notice_queue q
   join public.whatsapp_preview_sim_receipt cr on cr.ticket=q.id and cr.delivered_at is not null
   where q.subject_id=t.id and q.ride_id=p_ride and q.kind='driver_arriving') then amount:=2; end if;
 if p_consented_amount is distinct from amount then return jsonb_build_object('state','quote','amount',amount);end if;
 if t.id is not null then
   update public.trips set status='cancelled',cancellation_reason='Cancelado por el pasajero en WhatsApp de Prueba'
    where id=t.id and channel='preview';
   insert into public.trip_status_history(trip_id,status,changed_by) values(t.id,'cancelled',u);
   update public.driver_profiles set online_status='online',updated_at=now() where id=t.driver_id and approval_status='approved';
   insert into public.notifications(user_id,title,body,type)
     values(t.driver_id,'Viaje de Prueba cancelado','El pasajero canceló la solicitud.','trip_cancelled');
 end if;
 update public.ride_requests set status='cancelled',cancellation_reason='Cancelado por el pasajero en WhatsApp de Prueba',updated_at=now()
  where id=p_ride and passenger_id=u and channel='preview';
 update public.driver_offers set status='declined' where ride_request_id=p_ride and status='pending';
 if amount=2 then insert into public.whatsapp_preview_sim_debt(ride_id,passenger_id,amount_bob) values(p_ride,u,2) on conflict do nothing;end if;
 return jsonb_build_object('state','cancelled','amount',amount);
end $$;

do $grants$ declare f regprocedure;begin
 foreach f in array array[
 'public.whatsapp_preview_sim_record_notice(uuid,text,text)'::regprocedure,
 'public.whatsapp_preview_sim_notice_delivered(text,text,bigint)'::regprocedure,
 'public.whatsapp_preview_sim_debt_state(text,uuid,text,uuid)'::regprocedure,
 'public.whatsapp_preview_sim_confirm(text,uuid,uuid)'::regprocedure,
 'public.whatsapp_preview_sim_cancel(text,uuid,uuid,integer)'::regprocedure
 ] loop
 execute format('revoke all on function %s from public,anon,authenticated',f);
 execute format('grant execute on function %s to service_role',f);
 end loop;
end $grants$;

alter table public.whatsapp_preview_notice_queue drop constraint whatsapp_preview_notice_queue_kind_check;
alter table public.whatsapp_preview_notice_queue add constraint whatsapp_preview_notice_queue_kind_check
 check(kind in ('driver_arriving','driver_waiting','in_progress','completed','expiry'));
drop trigger express_wa_preview_notice_queue on public.trips;
create trigger express_wa_preview_notice_queue after insert or update of status on public.trips
for each row when (new.channel='preview' and new.status in ('driver_arriving','driver_waiting','in_progress','completed'))
execute function public.whatsapp_preview_notice_queue_v1();
create or replace function public.whatsapp_preview_notice_claim_v1(p_ticket uuid,p_sender text,p_epoch bigint,p_mac text)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public as $$
declare u uuid; v record; seen_at timestamptz; n text; placa text; pin text; vehicle_matches int; vehicle jsonb;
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
         (select max(nullif(btrim(dv.plate),'')) from public.driver_vehicles dv where dv.driver_id=t.driver_id and dv.is_active and dv.vehicle_type='motorcycle'),
         (select jsonb_build_object('brand',left(dv.brand,30),'model',left(dv.model,35),'color',left(dv.color,25))
           from public.driver_vehicles dv where dv.driver_id=t.driver_id and dv.is_active and dv.vehicle_type='motorcycle' limit 1)
    into n,pin,vehicle_matches,placa,vehicle
    from public.trips t join public.users d on d.id=t.driver_id
    join public.account_runtime_bindings a on a.user_id=t.driver_id and a.environment='preview'
   where t.id=v.subject_id and t.ride_request_id=v.ride_id and t.passenger_id=u
     and t.channel='preview' and t.status=v.kind;
  if not found or (v.kind='driver_waiting' and (pin is null or pin !~ '^[0-9]{4}$')) then return null; end if;
  return jsonb_build_object('kind',v.kind,'name',n,'plate',case when vehicle_matches=1 then left(placa,20) end,
     'vehicle',case when vehicle_matches=1 then vehicle end,'pin',pin,'deadline',extract(epoch from seen_at+interval '24 hours')*1000);
end $$;
commit;
