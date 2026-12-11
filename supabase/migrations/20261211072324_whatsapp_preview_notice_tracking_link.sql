-- Only for WhatsApp preview notices; preserves the existing service-only grants.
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
  -- Only the signed, one-use assignment notice for this authorized test passenger can mint a map link.
  if v.kind='driver_arriving' and exists (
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
revoke execute on function public.whatsapp_preview_notice_claim_v1(uuid,text,bigint,text) from public,anon,authenticated;
grant execute on function public.whatsapp_preview_notice_claim_v1(uuid,text,bigint,text) to service_role;
