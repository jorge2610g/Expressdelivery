-- Durable, single-flight direct replies for the private WhatsApp pilot.
-- A Meta redelivery may retry a definitively rejected send, but never re-run the ride action.
create table if not exists public.whatsapp_preview_reply_outbox (
  event_hash text primary key check (event_hash ~ '^[0-9a-f]{64}$'),
  passenger_id uuid not null,
  reply jsonb,
  state text not null default 'ready' check (state in ('ready','attempted','terminal')),
  attempt_id uuid,
  attempt_count smallint not null default 0 check (attempt_count between 0 and 3),
  expires_at timestamptz not null default now()+interval '5 minutes'
);
alter table public.whatsapp_preview_reply_outbox enable row level security;
revoke all on public.whatsapp_preview_reply_outbox from public,anon,authenticated,service_role;
create index if not exists whatsapp_preview_reply_expires_idx on public.whatsapp_preview_reply_outbox(expires_at);

create or replace function public.whatsapp_chat_preview_save_reply_v1(
  p_sender text,p_lease uuid,p_draft jsonb,p_ride uuid,p_event text,p_reply jsonb
) returns boolean language plpgsql security definer set search_path to '' as $fn$
declare u uuid;
begin
  u:=public.whatsapp_chat_private_passenger(p_sender);
  if u is null or p_event is null or p_event !~ '^[0-9a-f]{64}$'
     or not exists (select 1 from public.whatsapp_preview_chat_events e where e.event_hash=p_event)
     or p_reply is null or jsonb_typeof(p_reply) is distinct from 'object'
     or octet_length(p_reply::text)>5000
     or coalesce(p_reply->>'type','') not in ('text','interactive') then return false; end if;
  if not public.whatsapp_chat_preview_save_v1(p_sender,p_lease,p_draft,p_ride) then return false; end if;
  insert into public.whatsapp_preview_reply_outbox(event_hash,passenger_id,reply) values(p_event,u,p_reply);
  return true;
end $fn$;

create or replace function public.whatsapp_chat_preview_reply_take_v1(p_sender text,p_event text)
returns jsonb language plpgsql security definer set search_path to '' as $fn$
declare u uuid; a uuid:=gen_random_uuid(); body jsonb;
begin
  u:=public.whatsapp_chat_private_passenger(p_sender);
  if u is null or p_event is null or p_event !~ '^[0-9a-f]{64}$' then return null; end if;
  update public.whatsapp_preview_reply_outbox
    set state='attempted',attempt_id=a,attempt_count=attempt_count+1
    where event_hash=p_event and passenger_id=u and expires_at>now() and state='ready'
      and attempt_count<3 and reply is not null
    returning reply into body;
  if not found then return null; end if;
  return jsonb_build_object('id',a,'reply',body);
end $fn$;

create or replace function public.whatsapp_chat_preview_reply_settle_v1(
  p_sender text,p_event text,p_attempt uuid,p_http_status int
) returns boolean language plpgsql security definer set search_path to '' as $fn$
declare u uuid; next_state text;
begin
  u:=public.whatsapp_chat_private_passenger(p_sender);
  if u is null or p_event is null or p_event !~ '^[0-9a-f]{64}$' or p_attempt is null then return false; end if;
  update public.whatsapp_preview_reply_outbox
  set state=case when p_http_status in (401,403,429) and expires_at>now() and attempt_count<3 then 'ready' else 'terminal' end,
      reply=case when p_http_status in (401,403,429) and expires_at>now() and attempt_count<3 then reply else null end
  where event_hash=p_event and passenger_id=u and state='attempted' and attempt_id=p_attempt
  returning state into next_state;
  return coalesce(next_state='ready',false);
end $fn$;

revoke execute on function public.whatsapp_chat_preview_save_reply_v1(text,uuid,jsonb,uuid,text,jsonb) from public,anon,authenticated;
revoke execute on function public.whatsapp_chat_preview_reply_take_v1(text,text) from public,anon,authenticated;
revoke execute on function public.whatsapp_chat_preview_reply_settle_v1(text,text,uuid,int) from public,anon,authenticated;
grant execute on function public.whatsapp_chat_preview_save_reply_v1(text,uuid,jsonb,uuid,text,jsonb) to service_role;
grant execute on function public.whatsapp_chat_preview_reply_take_v1(text,text) to service_role;
grant execute on function public.whatsapp_chat_preview_reply_settle_v1(text,text,uuid,int) to service_role;

select cron.schedule('express-wa-preview-reply-cleanup','* * * * *',
  $$delete from public.whatsapp_preview_reply_outbox where expires_at<=now()$$);
