-- Avisos push solo a teléfonos y navegadores con la sesión abierta.
-- La app instalada cerraba la sesión sin dar de baja el teléfono, y seguían
-- llegando los avisos de esa cuenta. Ahora cada registro recuerda su sesión y,
-- antes de enviar, se da de baja el que ya la cerró. Sirve también para las
-- versiones instaladas, sin actualizar la app. Al volver a entrar se registra solo.

alter table public.native_push_tokens add column if not exists session_id uuid;
alter table public.push_subscriptions add column if not exists session_id uuid;

create or replace function public.push_remember_session_v1()
returns trigger
language plpgsql
set search_path to 'public'
as $function$
declare
  v_session text;
begin
  -- Solo cuando el propio dueño registra o renueva su aparato.
  if auth.uid() is null or new.user_id is distinct from auth.uid() then
    return new;
  end if;
  v_session := auth.jwt() ->> 'session_id';
  if v_session ~* '^[0-9a-f]{8}-([0-9a-f]{4}-){3}[0-9a-f]{12}$' then
    new.session_id := v_session::uuid;
  end if;
  return new;
end;
$function$;

drop trigger if exists push_remember_session on public.native_push_tokens;
create trigger push_remember_session
  before insert or update of last_seen_at, user_id on public.native_push_tokens
  for each row execute function public.push_remember_session_v1();

drop trigger if exists push_remember_session on public.push_subscriptions;
create trigger push_remember_session
  before insert or update of last_seen_at, user_id on public.push_subscriptions
  for each row execute function public.push_remember_session_v1();

-- Da de baja los aparatos de una persona cuya sesión ya no existe. Los que se
-- registraron antes de este cambio no tienen sesión anotada: solo se dan de
-- baja si la persona no tiene ninguna sesión abierta.
create or replace function public.push_close_signed_out_devices_v1(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  update public.native_push_tokens t
     set active = false, updated_at = now()
   where t.user_id = p_user_id and t.active
     and case when t.session_id is null
           then not exists (select 1 from auth.sessions s where s.user_id = p_user_id)
           else not exists (select 1 from auth.sessions s
                             where s.id = t.session_id and s.user_id = p_user_id) end;
  update public.push_subscriptions t
     set active = false, updated_at = now()
   where t.user_id = p_user_id and t.active
     and case when t.session_id is null
           then not exists (select 1 from auth.sessions s where s.user_id = p_user_id)
           else not exists (select 1 from auth.sessions s
                             where s.id = t.session_id and s.user_id = p_user_id) end;
exception when others then
  -- Revisar aparatos nunca puede cortar un viaje ni un pedido.
  raise warning 'push_close_signed_out_devices_v1: %', sqlerrm;
end;
$function$;

revoke all on function public.push_close_signed_out_devices_v1(uuid) from public, anon, authenticated;

-- Las dos salidas de avisos revisan primero los aparatos. Se cambia solo esa
-- línea para conservar el resto de cada función tal como está.
do $do$
declare
  v_def text;
  v_new text;
begin
  v_def := pg_get_functiondef('public.dispatch_push_notification()'::regprocedure);
  v_new := replace(v_def, '  perform net.http_post(',
    '  perform public.push_close_signed_out_devices_v1(new.user_id);' || E'\n\n' || '  perform net.http_post(');
  if v_new = v_def then raise exception 'dispatch_push_notification cambió'; end if;
  execute v_new;

  v_def := pg_get_functiondef('public.send_trip_tracking_push(uuid,boolean)'::regprocedure);
  v_new := replace(v_def, '  if v_payload is null then return; end if;',
    '  if v_payload is null then return; end if;' || E'\n' ||
    '  perform public.push_close_signed_out_devices_v1((v_payload ->> ''passenger_id'')::uuid);');
  if v_new = v_def then raise exception 'send_trip_tracking_push cambió'; end if;
  execute v_new;
end;
$do$;
