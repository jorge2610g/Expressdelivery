-- Al eliminar una cuenta de Express se borran también sus fotos (propietario, 2027-01-01).
-- Antes `delete_my_account` borraba los datos, pero quedaban la selfie, el carnet, el perfil y los QR.
-- La base anota la cuenta eliminada y la función `deleted-account-files` borra sus archivos con la
-- API de Storage, que es la única que puede hacerlo. Sirve para todas las versiones de la app.

create table if not exists public.deleted_account_files_queue (
  user_id uuid primary key,
  created_at timestamptz not null default now()
);
alter table public.deleted_account_files_queue enable row level security;
revoke all on public.deleted_account_files_queue from public, anon, authenticated;

create or replace function public.queue_deleted_account_files_v1()
returns trigger language plpgsql security definer set search_path to 'public' as $f$
begin
  insert into public.deleted_account_files_queue(user_id) values (old.id) on conflict do nothing;
  return old;
end $f$;
revoke all on function public.queue_deleted_account_files_v1() from public, anon, authenticated;
drop trigger if exists queue_deleted_account_files on public.users;
create trigger queue_deleted_account_files after delete on public.users
  for each row execute function public.queue_deleted_account_files_v1();

-- Archivos por borrar. Nunca los de una cuenta que todavía existe.
create or replace function public.service_deleted_account_files_v1()
returns table(bucket text, path text) language sql stable security definer set search_path to 'public' as $f$
  select o.bucket_id, o.name
    from public.deleted_account_files_queue q
    join storage.objects o
      on o.bucket_id in ('passenger-verification', 'driver-onboarding', 'passenger-profile',
                         'driver-payment-qr', 'withdrawal-qr')
     and split_part(o.name, '/', 1) = q.user_id::text
   where not exists (select 1 from auth.users u where u.id = q.user_id)
     and not exists (select 1 from public.users u where u.id = q.user_id)
   order by q.created_at, o.name
   limit 200
$f$;
revoke all on function public.service_deleted_account_files_v1() from public, anon, authenticated;
grant execute on function public.service_deleted_account_files_v1() to service_role;

-- Quita de la lista a quien ya no tiene archivos, o a quien resultó tener la cuenta viva.
create or replace function public.service_deleted_account_files_done_v1()
returns integer language plpgsql security definer set search_path to 'public' as $f$
declare v integer;
begin
  delete from public.deleted_account_files_queue q
   where q.created_at < now() - interval '1 minute'
     and not exists (
       select 1 from storage.objects o
        where o.bucket_id in ('passenger-verification', 'driver-onboarding', 'passenger-profile',
                              'driver-payment-qr', 'withdrawal-qr')
          and split_part(o.name, '/', 1) = q.user_id::text
          and not exists (select 1 from auth.users u where u.id = q.user_id)
          and not exists (select 1 from public.users u where u.id = q.user_id));
  get diagnostics v = row_count;
  return v;
end $f$;
revoke all on function public.service_deleted_account_files_done_v1() from public, anon, authenticated;
grant execute on function public.service_deleted_account_files_done_v1() to service_role;

create or replace function public.deleted_account_files_tick_v1()
returns void language plpgsql security definer set search_path to 'public' as $f$
declare v_secret text;
begin
  perform public.service_deleted_account_files_done_v1();
  if not exists (select 1 from public.service_deleted_account_files_v1()) then return; end if;
  select webhook_secret into v_secret from public.push_server_config where id = true;
  if v_secret is null then return; end if;
  perform net.http_post(
    url := 'https://zgpijrznvaskgcmauwxx.supabase.co/functions/v1/deleted-account-files',
    body := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-express-push-secret', v_secret),
    timeout_milliseconds := 20000);
end $f$;
revoke all on function public.deleted_account_files_tick_v1() from public, anon, authenticated;
select cron.schedule('deleted-account-files', '*/10 * * * *', 'select public.deleted_account_files_tick_v1()');

-- Lo que quedó de cuentas ya eliminadas (al escribir esto: una cuenta, 2 archivos).
insert into public.deleted_account_files_queue(user_id)
select distinct split_part(o.name, '/', 1)::uuid
  from storage.objects o
 where o.bucket_id in ('passenger-verification', 'driver-onboarding', 'passenger-profile',
                       'driver-payment-qr', 'withdrawal-qr')
   and split_part(o.name, '/', 1) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
   and not exists (select 1 from auth.users u where u.id::text = split_part(o.name, '/', 1))
   and not exists (select 1 from public.users u where u.id::text = split_part(o.name, '/', 1))
on conflict do nothing;
