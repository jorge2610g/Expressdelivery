-- Con el registro de una ciudad apagado, solo entra como conductor quien ya lo es o quien el
-- administrador registró. El permiso va en una tabla que el usuario no puede escribir: su propia
-- fila de `driver_profiles` sí la puede insertar él, así que no sirve como prueba.
create table if not exists public.driver_admin_invites (
  user_id uuid not null references public.users(id) on delete cascade,
  zone_id uuid not null references public.service_zones(id) on delete cascade,
  created_by uuid,
  created_at timestamptz not null default now(),
  primary key (user_id, zone_id)
);
alter table public.driver_admin_invites enable row level security;
revoke all on table public.driver_admin_invites from public, anon, authenticated;
grant select, insert, delete on table public.driver_admin_invites to service_role;

create or replace function public.driver_registration_allowed_v1(p_user uuid, p_zone uuid)
returns boolean language sql stable security definer set search_path to 'public'
as $function$
  select exists (
    select 1
      from public.service_zones z
      join public.service_countries c
        on c.country_code = upper(coalesce(z.country_code, '')) and c.active
     where z.id = p_zone and z.active
       and ((z.driver_registration_enabled and c.driver_registration_enabled)
         or exists (select 1 from public.driver_admin_invites i where i.user_id = p_user and i.zone_id = z.id)
         or exists (select 1 from public.driver_profiles d
              where d.id = p_user and d.zone_id = z.id
                and (d.approval_status <> 'pending'
                  or exists (select 1 from public.identity_verifications v
                       where v.user_id = p_user and v.provider = 'express_manual'
                         and v.document_type = 'driver_onboarding')))));
$function$;
revoke all on function public.driver_registration_allowed_v1(uuid, uuid) from public, anon, authenticated;

-- ¿La app le muestra a esta persona la opción de conducir?
create or replace function public.my_driver_signup_state_v1()
returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_zone uuid; v_phone text; v_country text; v_allowed boolean;
begin
  if v_uid is null then raise exception 'Autenticación requerida'; end if;
  if exists (select 1 from public.driver_admin_invites i where i.user_id = v_uid)
     or exists (select 1 from public.driver_profiles d where d.id = v_uid
                  and (d.approval_status <> 'pending' or public.driver_registration_allowed_v1(v_uid, d.zone_id))) then
    return jsonb_build_object('allowed', true);
  end if;
  select u.last_zone_id, coalesce(u.phone, '') into v_zone, v_phone from public.users u where u.id = v_uid;
  if v_zone is not null then
    v_allowed := public.driver_registration_allowed_v1(v_uid, v_zone);
  else
    -- Sin ciudad conocida: todas las del país de su teléfono (o todas) tienen que estar abiertas.
    v_country := case when v_phone like '+56%' then 'CL' when v_phone like '+591%' then 'BO' end;
    select bool_and(public.driver_registration_allowed_v1(v_uid, z.id)) into v_allowed
      from public.service_zones z
     where z.active and (v_country is null or upper(z.country_code) = v_country);
  end if;
  return jsonb_build_object('allowed', coalesce(v_allowed, false));
end;
$function$;
revoke all on function public.my_driver_signup_state_v1() from public, anon;
grant execute on function public.my_driver_signup_state_v1() to authenticated;

-- «Pasar a conductor»: la persona conserva su cuenta y queda pendiente de aprobar.
create or replace function public.admin_make_driver_v1(p_user_id uuid, p_zone_id uuid, p_channel text)
returns jsonb language plpgsql security definer set search_path to 'public'
as $function$
declare
  v_channel text; v_zone public.service_zones%rowtype; v_status text;
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  v_channel := public.admin_assert_target_environment(p_user_id, p_channel);
  select * into v_zone from public.service_zones where id = p_zone_id and active;
  if v_zone.id is null then raise exception 'Elige la ciudad del conductor'; end if;
  if not exists (select 1 from public.users u where u.id = p_user_id and u.account_status = 'active') then
    raise exception 'La cuenta no está activa';
  end if;
  select approval_status into v_status from public.driver_profiles where id = p_user_id for update;
  if v_status is not null and v_status <> 'pending' then
    raise exception 'Esta persona ya es conductor. Búscala en Conductores';
  end if;
  insert into public.driver_admin_invites(user_id, zone_id, created_by)
  values (p_user_id, v_zone.id, auth.uid()) on conflict do nothing;
  insert into public.driver_profiles(id, approval_status, online_status, city, zone_id, country_code)
  values (p_user_id, 'pending', 'offline', coalesce(v_zone.city, v_zone.name), v_zone.id, upper(v_zone.country_code))
  on conflict (id) do update
    set city = excluded.city, zone_id = excluded.zone_id, country_code = excluded.country_code, updated_at = now();
  perform public.admin_log_action('make_driver', 'driver_profile', p_user_id::text,
    jsonb_build_object('zone_id', v_zone.id, 'channel', v_channel));
  return jsonb_build_object('ok', true, 'user_id', p_user_id, 'zone_id', v_zone.id);
end;
$function$;
revoke all on function public.admin_make_driver_v1(uuid, uuid, text) from public, anon;
grant execute on function public.admin_make_driver_v1(uuid, uuid, text) to authenticated;

-- El registro usa la misma regla en todos sus pasos.
do $mig$
declare v_name text; v_def text; v_new text;
begin
  foreach v_name in array array['driver_onboarding_catalog', 'submit_driver_onboarding_v2', 'submit_driver_web_onboarding'] loop
    select pg_get_functiondef(p.oid) into strict v_def from pg_proc p
     where p.pronamespace = 'public'::regnamespace and p.proname = v_name;
    v_new := regexp_replace(v_def, 'z\.driver_registration_enabled\s*=\s*true',
      'public.driver_registration_allowed_v1(auth.uid(), z.id)', 'g');
    v_new := regexp_replace(v_new, 'c\.driver_registration_enabled\s*=\s*true', 'true', 'g');
    if v_new = v_def or v_new ~ '[zc]\.driver_registration_enabled' then
      raise exception 'No se pudo actualizar %', v_name;
    end if;
    execute v_new;
  end loop;

  select pg_get_functiondef(p.oid) into strict v_def from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proname = 'submit_driver_onboarding';
  v_new := regexp_replace(v_def,
    'if not exists \(\s*select 1 from public\.driver_profiles dp\s+where dp\.id = v_uid and dp\.zone_id = v_zone\.id\s*\) and not exists \(.*?driver_registration_enabled = true\s+and v_zone\.driver_registration_enabled = true\s*\) then',
    'if not public.driver_registration_allowed_v1(v_uid, v_zone.id) then');
  if v_new = v_def or v_new ~ '[ez]\.driver_registration_enabled' then
    raise exception 'No se pudo actualizar submit_driver_onboarding';
  end if;
  execute v_new;
end
$mig$;
