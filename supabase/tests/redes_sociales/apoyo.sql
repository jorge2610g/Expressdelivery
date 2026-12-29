-- Lo mínimo de la base que usan las redes: roles, cuentas, ciudades y permisos del panel.
\set VERBOSITY terse
create role anon; create role authenticated; create role service_role;
grant usage on schema public to anon, authenticated, service_role;
create schema auth;
grant usage on schema auth to anon, authenticated;
create function auth.uid() returns uuid language sql stable as
  $$ select nullif(current_setting('prueba.uid', true), '')::uuid $$;
create table public.service_countries(country_code text primary key, name text not null);
create table public.service_zones(id uuid primary key, name text not null, country_code text);
create table public.users(id uuid primary key, account_status text not null default 'active', last_zone_id uuid);
create table public.driver_profiles(id uuid primary key, zone_id uuid);
create table public.admin_users(user_id uuid primary key, access_role text, zone_id uuid, active boolean default true);
create table public.registro(accion text, entidad text, detalle jsonb);
create function public.is_admin() returns boolean language sql stable security definer set search_path = public as
  $$ select exists(select 1 from admin_users a where a.user_id = auth.uid() and a.active and a.access_role = 'super_admin') $$;
create function public.admin_operator_assert_module(text) returns void language sql as $$ select $$;
create function public.admin_require_permission(p_perm text, p_zone uuid) returns void language plpgsql security definer set search_path = public as
  $$ begin if not is_admin() then raise exception 'No tienes permiso'; end if; end $$;
create function public.admin_log_action(a text, b text, c text, d jsonb) returns uuid language sql security definer set search_path = public as
  $$ insert into registro values (a, c, d); select null::uuid $$;

insert into service_countries values ('BO','Bolivia'), ('CL','Chile');
insert into service_zones values
  ('00000000-0000-0000-0000-0000000000a1','Trinidad','BO'),
  ('00000000-0000-0000-0000-0000000000b1','Iquique','CL'),
  ('00000000-0000-0000-0000-0000000000b2','Arica','cl');
insert into users(id, last_zone_id) values
  ('00000000-0000-0000-0000-000000000001', null),                                   -- administrador
  ('00000000-0000-0000-0000-000000000002', null),                                   -- operador de Trinidad
  ('00000000-0000-0000-0000-000000000011','00000000-0000-0000-0000-0000000000a1'),  -- pasajero en Trinidad
  ('00000000-0000-0000-0000-000000000012','00000000-0000-0000-0000-0000000000b1'),  -- pasajero en Iquique
  ('00000000-0000-0000-0000-000000000013','00000000-0000-0000-0000-0000000000b2'),  -- pasajero en Arica
  ('00000000-0000-0000-0000-000000000014', null),                                   -- fuera de toda ciudad
  ('00000000-0000-0000-0000-000000000015','00000000-0000-0000-0000-0000000000b1');  -- conductor de Trinidad, hoy en Iquique
insert into driver_profiles values ('00000000-0000-0000-0000-000000000015','00000000-0000-0000-0000-0000000000a1');
insert into admin_users values
  ('00000000-0000-0000-0000-000000000001','super_admin', null, true),
  ('00000000-0000-0000-0000-000000000002','operator','00000000-0000-0000-0000-0000000000a1', true);

create function public.soy(n int) returns void language sql as
  $$ select set_config('prueba.uid', case when n is null then '' else '00000000-0000-0000-0000-' || lpad(n::text, 12, '0') end, false) $$;
create function public.igual(que text, sale anyelement, esperado anyelement) returns void language plpgsql as
  $$ begin if sale is distinct from esperado then raise exception 'FALLA %: salió % y se esperaba %', que, sale, esperado; end if;
     raise notice 'ok  %', que; end $$;
create function public.falla(que text, consulta text, motivo text) returns void language plpgsql as
  $$ begin
       begin execute consulta; exception when others then
         if sqlerrm like '%' || motivo || '%' then raise notice 'ok  %', que; return; end if;
         raise exception 'FALLA %: otro error: %', que, sqlerrm;
       end;
       raise exception 'FALLA %: no dio error', que;
     end $$;
