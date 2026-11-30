-- Mensajes automáticos del conductor en el chat del viaje:
--  * al aceptar / ir en camino: «Hola, soy <nombre>, tu conductor. En este momento
--    voy en camino hacia tu ubicación.»
--  * al llegar (driver_waiting): «Hola, soy <nombre>, tu conductor. Ya estoy afuera
--    de tu ubicación.»
-- Solo viajes de pasajeros (no envíos). Se envían como el conductor y no se
-- repiten. Se apagan con app_settings.auto_trip_messages_enabled = false.
alter table public.app_settings
  add column if not exists auto_trip_messages_enabled boolean not null default true;

create or replace function public.trip_auto_chat_message_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_kind text;
  v_name text;
  v_body text;
begin
  if not coalesce((select s.auto_trip_messages_enabled from public.app_settings s where s.id = true), true) then
    return new;
  end if;
  if new.driver_id is null then return new; end if;

  if new.status in ('driver_assigned','driver_arriving')
     and (tg_op = 'INSERT' or old.status is distinct from new.status) then
    v_kind := 'enroute';
  elsif new.status = 'driver_waiting'
     and (tg_op = 'INSERT' or old.status is distinct from new.status) then
    v_kind := 'arrived';
  else
    return new;
  end if;

  if exists (select 1 from public.ride_requests r where r.id = new.ride_request_id and r.service_mode = 'parcel') then
    return new;
  end if;

  select nullif(split_part(btrim(coalesce(u.full_name, '')), ' ', 1), '') into v_name
  from public.users u where u.id = new.driver_id;

  v_body := case v_kind
    when 'enroute' then
      'Hola, soy ' || coalesce(v_name, 'tu conductor') || case when v_name is null then '' else ', tu conductor' end
      || '. En este momento voy en camino hacia tu ubicación.'
    else
      'Hola, soy ' || coalesce(v_name, 'tu conductor') || case when v_name is null then '' else ', tu conductor' end
      || '. Ya estoy afuera de tu ubicación.'
  end;

  if not exists (
    select 1 from public.service_messages m
    where m.trip_id = new.id and m.sender_id = new.driver_id and m.body = v_body
  ) then
    insert into public.service_messages(trip_id, sender_id, body) values (new.id, new.driver_id, v_body);
  end if;
  return new;
end;
$$;

drop trigger if exists trg_trip_auto_chat_message on public.trips;
create trigger trg_trip_auto_chat_message
  after insert or update of status on public.trips
  for each row execute function public.trip_auto_chat_message_v1();

revoke all on function public.trip_auto_chat_message_v1() from public, anon, authenticated;
