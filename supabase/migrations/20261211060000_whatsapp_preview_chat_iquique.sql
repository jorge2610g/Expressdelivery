begin;
create table public.whatsapp_preview_chat_sessions (
  passenger_id uuid primary key references public.users(id) on delete cascade,
  draft jsonb,
  last_ride uuid,
  lease uuid,
  lease_until timestamptz,
  touched_at timestamptz not null default now()
);
create table public.whatsapp_preview_chat_events (
  event_hash text primary key check(event_hash ~ '^[a-f0-9]{64}$'),
  received_at timestamptz not null default now()
);
alter table public.whatsapp_preview_chat_sessions enable row level security;
alter table public.whatsapp_preview_chat_events enable row level security;
revoke all on public.whatsapp_preview_chat_sessions, public.whatsapp_preview_chat_events from public,anon,authenticated,service_role;

-- Access is limited to one already WhatsApp-verified Preview passenger. The
-- Edge gateway additionally enforces the separately configured tester number.
create function public.whatsapp_chat_private_passenger(p_sender text)
returns uuid language plpgsql stable set search_path=public as $$
declare v_ids uuid[];
begin
  if auth.role() is distinct from 'service_role' or p_sender !~ '^591[0-9]{8}$' then return null; end if;
  select array_agg(u.id) into v_ids
    from public.users u join public.account_runtime_bindings a on a.user_id=u.id
    join public.service_zones z on z.id=u.last_zone_id
   where u.account_status='active' and u.active_mode='passenger'
     and a.environment='preview' and public.is_active_audit_user(u.id)
     and u.whatsapp_verified_at is not null
     and regexp_replace(coalesce(u.whatsapp_verified_phone,''), '[^0-9]', '', 'g')=p_sender
     and regexp_replace(coalesce(u.phone,''), '[^0-9]', '', 'g') in (p_sender,right(p_sender,8))
     and z.zone_key='iquique' and z.country_code='CL' and z.active;
  if coalesce(cardinality(v_ids),0)<>1 then return null; end if;
  return v_ids[1];
end $$;
revoke all on function public.whatsapp_chat_private_passenger(text) from public,anon,authenticated,service_role;

create function public.whatsapp_chat_preview_claim_v1(p_sender text,p_event text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_user uuid; v_lease uuid := gen_random_uuid(); v public.whatsapp_preview_chat_sessions%rowtype; v_claimed text;
begin
  v_user:=public.whatsapp_chat_private_passenger(p_sender);
  if v_user is null or p_event is null or p_event !~ '^[a-f0-9]{64}$' then return jsonb_build_object('state','denied'); end if;
  insert into public.whatsapp_preview_chat_sessions(passenger_id) values(v_user) on conflict do nothing;
  select * into v from public.whatsapp_preview_chat_sessions where passenger_id=v_user for update;
  if exists(select 1 from public.whatsapp_preview_chat_events where event_hash=p_event) then
    return jsonb_build_object('state','duplicate');
  end if;
  if v.lease_until>now() then return jsonb_build_object('state','busy'); end if;
  insert into public.whatsapp_preview_chat_events(event_hash) values(p_event) on conflict do nothing returning event_hash into v_claimed;
  if v_claimed is null then return jsonb_build_object('state','duplicate'); end if;
  update public.whatsapp_preview_chat_sessions set lease=v_lease,lease_until=now()+interval '25 seconds',touched_at=now() where passenger_id=v_user;
  return jsonb_build_object('state','claimed','lease',v_lease,'draft',v.draft,'ride',v.last_ride);
end $$;

create function public.whatsapp_chat_preview_save_v1(p_sender text,p_lease uuid,p_draft jsonb,p_ride uuid)
returns boolean language plpgsql security definer set search_path=public as $$
declare v_user uuid;
begin
  v_user:=public.whatsapp_chat_private_passenger(p_sender);
  if v_user is null or octet_length(coalesce(p_draft::text,''))>5000 then return false; end if;
  if p_ride is not null and not exists (select 1 from public.ride_requests r where r.id=p_ride and r.passenger_id=v_user and r.channel='preview') then return false; end if;
  update public.whatsapp_preview_chat_sessions set lease=null,lease_until=null,draft=p_draft,last_ride=p_ride,touched_at=now()
   where passenger_id=v_user and lease=p_lease and lease_until>now();
  return found;
end $$;

-- No JWT or auth.uid() impersonation. A transaction-local identity is accepted
-- only from the service-role RPC after it verified the current tester and lease.
create function public.whatsapp_chat_private_effective_passenger()
returns uuid language sql stable set search_path=public as $$
  select coalesce(auth.uid(),case when auth.role()='service_role'
    then nullif(current_setting('express.wa_chat_verified_passenger',true),'')::uuid end)
$$;
revoke all on function public.whatsapp_chat_private_effective_passenger() from public,anon,authenticated,service_role;
do $fix$
declare v_quote text; v_guard text;
begin
  select pg_get_functiondef('public.quote_whatsapp_preview_fixed_v1(numeric,numeric,numeric,numeric,numeric,numeric)'::regprocedure) into v_quote;
  select pg_get_functiondef('public.apply_service_fixed_price()'::regprocedure) into v_guard;
  if v_quote not like '%auth.uid()%environment = ''preview''%'
     or strpos(v_guard,'new.passenger_id is distinct from auth.uid()')=0
     or strpos(v_guard,'new.whatsapp_preview_confirmed_fare')=0 then raise exception 'Revisar base del piloto'; end if;
  execute replace(v_quote,'auth.uid()','public.whatsapp_chat_private_effective_passenger()');
  execute replace(v_guard,'new.passenger_id is distinct from auth.uid()',
      'new.passenger_id is distinct from public.whatsapp_chat_private_effective_passenger()');
end $fix$;

create function public.whatsapp_chat_private_lease_user(p_sender text,p_lease uuid)
returns uuid language plpgsql stable set search_path=public as $$
declare v_id uuid;
begin
  v_id:=public.whatsapp_chat_private_passenger(p_sender);
  if v_id is null or p_lease is null or not exists(select 1 from public.whatsapp_preview_chat_sessions where passenger_id=v_id and lease=p_lease and lease_until>now()) then raise exception 'Piloto sin sesión autorizada';end if;
  return v_id;
end $$;
revoke all on function public.whatsapp_chat_private_lease_user(text,uuid) from public,anon,authenticated,service_role;

create function public.whatsapp_chat_preview_coverage_v1(p_sender text,p_lease uuid,p_lat numeric,p_lng numeric)
returns boolean language plpgsql security definer set search_path=public as $$
begin
  perform public.whatsapp_chat_private_lease_user(p_sender,p_lease);
  return exists(select 1 from public.service_zones z
    where z.id=public.service_zone_id_for_point(p_lat,p_lng) and z.zone_key='iquique' and z.country_code='CL' and z.active);
end $$;

create function public.whatsapp_chat_preview_quote_v1(p_sender text,p_lease uuid,
  p_km numeric,p_minutes numeric,p_lat numeric,p_lng numeric,p_dest_lat numeric,p_dest_lng numeric)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_user uuid;
begin
  v_user:=public.whatsapp_chat_private_lease_user(p_sender,p_lease);
  perform set_config('express.wa_chat_verified_passenger',v_user::text,true);
  return public.quote_whatsapp_preview_fixed_v1(p_km,p_minutes,p_lat,p_lng,p_dest_lat,p_dest_lng);
end $$;

create function public.whatsapp_chat_preview_confirm_v1(p_sender text,p_lease uuid,p_request uuid)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_user uuid; v_session public.whatsapp_preview_chat_sessions%rowtype;
  q jsonb; v_fare jsonb; v_id uuid; v_zone uuid;
  v_lat numeric; v_lng numeric; v_dest_lat numeric; v_dest_lng numeric; v_km numeric;
  v_minutes int; v_amount numeric;
begin
  v_user:=public.whatsapp_chat_private_lease_user(p_sender,p_lease);
  select * into v_session from public.whatsapp_preview_chat_sessions where passenger_id=v_user for update;
  if v_session.lease is distinct from p_lease or coalesce(v_session.lease_until,now())<=now() then return jsonb_build_object('state','stale'); end if;
  if exists (select 1 from public.ride_requests r where r.id=p_request and r.passenger_id=v_user and r.channel='preview' and r.whatsapp_preview_confirmed_fare is not null) then
    return jsonb_build_object('state','created','id',p_request);
  end if;
  q:=v_session.draft->'quote';
  if p_request is null or v_session.draft->>'step' is distinct from 'confirm'
     or q->>'id' is distinct from p_request::text or q->>'mode' is distinct from 'fixed'
     or q->>'currency' is distinct from 'CLP'
     or coalesce((q->>'until')::numeric,0)<=extract(epoch from now())*1000 then
    return jsonb_build_object('state','price_changed');
  end if;
  select r.id into v_id from public.ride_requests r
    where r.passenger_id=v_user and r.channel='preview' and
    ((r.status in ('searching','offers_received') and r.expires_at>now()) or exists(
      select 1 from public.trips t where t.ride_request_id=r.id and t.channel='preview'
      and t.status in ('driver_assigned','driver_arriving','driver_waiting','in_progress'))) order by r.created_at desc limit 1;
  if v_id is not null then return jsonb_build_object('state','existing_active','id',v_id); end if;
  v_lat:=(q->'pickup'->>'lat')::numeric; v_lng:=(q->'pickup'->>'lng')::numeric;
  v_dest_lat:=(q->'destination'->>'lat')::numeric; v_dest_lng:=(q->'destination'->>'lng')::numeric;
  v_km:=(q->>'km')::numeric; v_minutes:=(q->>'minutes')::integer; v_amount:=(q->>'amount')::numeric;
  v_zone:=public.service_zone_id_for_point(v_lat,v_lng);
  perform set_config('express.wa_chat_verified_passenger',v_user::text,true);
  v_fare:=public.quote_whatsapp_preview_fixed_v1(v_km,v_minutes,v_lat,v_lng,v_dest_lat,v_dest_lng);
  if v_amount is distinct from (v_fare->>'amount')::numeric then return jsonb_build_object('state','price_changed'); end if;
  -- Existing guard and dispatch triggers still run, including account/city,
  -- payment, eligibility, fixed pricing, and sequential driver dispatch.
  insert into public.ride_requests(id,passenger_id,zone_id,channel,category,service_mode,pricing_mode,
    proposed_fare,whatsapp_preview_confirmed_fare,currency,payment_method,status,expires_at,
    pickup_address,pickup_latitude,pickup_longitude,destination_address,destination_latitude,destination_longitude,
    route_distance_km,route_duration_minutes)
  values(p_request,v_user,v_zone,'preview','motorcycle','taxi','fixed',
    v_amount,v_amount,'CLP','cash','searching',now()+interval '3 minutes',
    coalesce(nullif(left(q->'pickup'->>'label',120),''),'Pin de recogida en WhatsApp'),v_lat,v_lng,
    coalesce(nullif(left(q->'destination'->>'label',120),''),'Pin de destino en WhatsApp'),v_dest_lat,v_dest_lng,
    v_km,v_minutes);
  return jsonb_build_object('state','created','id',p_request);
end $$;

create function public.whatsapp_chat_preview_status_v1(p_sender text,p_lease uuid,p_ride uuid)
returns text language plpgsql security definer set search_path=public as $$
declare v_user uuid; v_result text;
begin
  v_user:=public.whatsapp_chat_private_lease_user(p_sender,p_lease);
  select coalesce(t.status,case
    when r.status='driver_selected' then 'assigned'
    when r.status in ('searching','offers_received') and r.expires_at<=now() then 'expired'
    when r.status='offers_received' then 'searching' else r.status end)
  into v_result from public.ride_requests r
  left join public.trips t on t.ride_request_id=r.id and t.channel='preview'
   where r.id=p_ride and r.passenger_id=v_user and r.channel='preview';
  return v_result;
end $$;

do $grants$
declare f regprocedure;
begin
  foreach f in array array[
    'public.whatsapp_chat_preview_claim_v1(text,text)'::regprocedure,
    'public.whatsapp_chat_preview_save_v1(text,uuid,jsonb,uuid)'::regprocedure,
    'public.whatsapp_chat_preview_coverage_v1(text,uuid,numeric,numeric)'::regprocedure,
    'public.whatsapp_chat_preview_quote_v1(text,uuid,numeric,numeric,numeric,numeric,numeric,numeric)'::regprocedure,
    'public.whatsapp_chat_preview_confirm_v1(text,uuid,uuid)'::regprocedure,
    'public.whatsapp_chat_preview_status_v1(text,uuid,uuid)'::regprocedure
  ] loop
    execute format('revoke all on function %s from public,anon,authenticated',f);
    execute format('grant execute on function %s to service_role',f);
  end loop;
end $grants$;

-- Retire abandoned pins automatically, while keeping recent status pointers.
do $retention$
begin
  if exists(select 1 from pg_extension where extname='pg_cron') then
    perform cron.schedule('express-whatsapp-preview-chat-retention','*/15 * * * *',
      $clean$update public.whatsapp_preview_chat_sessions set draft=null where draft is not null and touched_at<now()-interval '12 minutes' and coalesce(lease_until,now())<=now();
      delete from public.whatsapp_preview_chat_sessions where touched_at<now()-interval '1 day';
      delete from public.whatsapp_preview_chat_events where received_at<now()-interval '1 day';$clean$);
  end if;
end $retention$;
commit;
