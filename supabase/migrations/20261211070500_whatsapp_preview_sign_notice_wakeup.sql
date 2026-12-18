begin;
create or replace function public.whatsapp_preview_notice_tick_v1()
returns void language plpgsql security definer set search_path=pg_catalog,public as $$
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
     order by created_at limit 12 for update skip locked
  loop
    perform net.http_post(url:='https://zgpijrznvaskgcmauwxx.supabase.co/functions/v1/whatsapp-chat-notices',
      headers:='{"Content-Type":"application/json"}'::jsonb,body:=jsonb_build_object('ticket',job,'epoch',e,'mac',encode(extensions.hmac(job::text||':'||e::text,k,'sha256'),'hex')),timeout_milliseconds:=8000);
    update public.whatsapp_preview_notice_queue set wake_after=now()+interval '30 seconds' where id=job;
  end loop;
  delete from public.whatsapp_preview_notice_rides where created_at<now()-interval '2 days';
  delete from public.whatsapp_preview_notice_windows where last_inbound_at<now()-interval '2 days';
end $$;
commit;
