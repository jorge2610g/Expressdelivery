-- Lo mínimo alrededor de la migración. Datos inventados.
create role anon; create role authenticated; create role service_role;
create schema auth; create schema storage; create schema cron; create schema net;
create table auth.users(id uuid primary key);
create table public.users(id uuid primary key references auth.users on delete cascade);
create table storage.objects(bucket_id text, name text);
create table public.push_server_config(id boolean primary key, webhook_secret text);
insert into public.push_server_config values (true, 'x');
create table net.llamadas(url text);
create function net.http_post(url text, body jsonb, headers jsonb, timeout_milliseconds int) returns bigint language sql as $$ insert into net.llamadas values (url); select 1::bigint $$;
create function cron.schedule(a text, b text, c text) returns bigint language sql as $$ select 1::bigint $$;
insert into auth.users values ('00000000-0000-0000-0000-000000000001'), ('00000000-0000-0000-0000-000000000002');
insert into public.users select id from auth.users;
insert into storage.objects values
  ('passenger-verification', '00000000-0000-0000-0000-000000000001/face_selfie-1.jpg'),
  ('driver-onboarding', '00000000-0000-0000-0000-000000000001/documents/a/front-1.jpg'),
  ('parcel-evidence', '00000000-0000-0000-0000-000000000001/entrega.jpg'),
  ('passenger-profile', '00000000-0000-0000-0000-000000000002/profile.jpg'),
  ('driver-onboarding', '00000000-0000-0000-0000-000000000009/documents/b/front-1.jpg'),
  ('driver-onboarding', 'sin-cuenta/x.jpg');
