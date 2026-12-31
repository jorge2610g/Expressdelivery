-- Ayudas y datos inventados para probar los permisos del operador sobre una copia local
-- de la estructura de la base (sin datos reales).
create schema if not exists t;
grant usage on schema t to anon, authenticated;
create table if not exists t.ids(k text primary key, v uuid not null default gen_random_uuid());
grant select on t.ids to anon, authenticated;
insert into t.ids(k) values ('david'),('otra'),('principal'),('operador'),('cliente'),('cliente_otra')
on conflict do nothing;
create or replace function t.id(p text) returns uuid language sql stable security definer as $$ select v from t.ids where k = p $$;

create or replace function t.persona(p_k text) returns uuid language plpgsql as $$
begin
  insert into auth.users(id, email) values (t.id(p_k), p_k || '@prueba.invalid') on conflict do nothing;
  insert into public.users(id) values (t.id(p_k)) on conflict do nothing;
  return t.id(p_k);
end $$;

insert into public.service_countries(country_code, name, currency_code) values ('PA','Panamá','USD'), ('BO','Bolivia','BOB') on conflict do nothing;
insert into public.service_zones(id, name, zone_key, country) values
  (t.id('david'), 'David', 'david', 'Panamá'), (t.id('otra'), 'Otra', 'otra', 'Bolivia') on conflict do nothing;
select t.persona(k) from t.ids where k in ('principal','operador','cliente','cliente_otra');
insert into public.admin_users(user_id, access_role, allow_preview, allow_production)
  values (t.id('principal'), 'super_admin', true, true) on conflict do nothing;
insert into public.admin_users(user_id, access_role, zone_id, allow_preview, allow_production, allowed_modules, allowed_permissions)
  values (t.id('operador'), 'operator', t.id('david'), false, true, '{}', '{}') on conflict do nothing;

-- Deja al operador con exactamente estos permisos.
create or replace function t.permisos(variadic p text[]) returns void language sql security definer as $$
  update public.admin_users set allowed_permissions = p,
    allowed_modules = array(select distinct split_part(k,'.',1) from unnest(p) k)
  where user_id = t.id('operador')
$$;

-- Actuar como una persona con sesión ('anon' = sin sesión).
create or replace function t.como(p_k text) returns void language plpgsql as $$
begin
  reset role;
  if p_k = 'anon' then
    perform set_config('request.jwt.claim.sub', '', false);
    set role anon;
  else
    perform set_config('request.jwt.claim.sub', (select v::text from t.ids where k = p_k), false);
    set role authenticated;
  end if;
end $$;

create or replace function t.ok(p_cond boolean, p_msg text) returns void language plpgsql as $$
begin
  if p_cond is not true then raise exception 'FALLA: %', p_msg; end if;
end $$;

-- La consulta debe dar error de permiso (no cualquier error).
create or replace function t.negado(p_sql text, p_msg text) returns void language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    if sqlerrm ~* 'autoriz|permiso|permission denied|zona|solo admin|solo el administrador|solo administraci|superadmin|row-level security' then return; end if;
    raise exception 'FALLA: % (otro error: %)', p_msg, sqlerrm;
  end;
  raise exception 'FALLA: % (se permitió)', p_msg;
end $$;
grant execute on all functions in schema t to anon, authenticated;
