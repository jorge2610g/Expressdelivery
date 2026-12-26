-- «Cambiar correo del conductor»: si el correo lo ocupa una cuenta vacia (el conductor entro
-- con Google y la app creo sola una cuenta de pasajero), el panel puede borrarla y cambiar el
-- correo en un paso. Solo las usa la Edge Function admin-driver-email (service_role).
--
-- Vacia = NO por defecto: se revisan todas las claves foraneas hacia auth.users y public.users;
-- cualquier fila fuera de la lista de tablas inofensivas cuenta como actividad. Una tabla
-- nueva cuenta como actividad sin tocar esta funcion.

create or replace function public.admin_email_holder_status(
  p_driver_id uuid,
  p_email text
) returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_email text := lower(btrim(coalesce(p_email, '')));
  v_ids uuid[];
  v_holder uuid;
  v_primary text;
  v_created timestamptz;
  v_name text;
  v_reasons text[] := '{}';
  v_found boolean;
  r record;
begin
  select array_agg(distinct c.id) into v_ids
  from (
    select u.id from auth.users u where lower(u.email) = v_email
    union all
    select i.user_id from auth.identities i where lower(i.identity_data ->> 'email') = v_email
  ) c
  where v_email <> '' and c.id <> p_driver_id;

  if v_ids is null then
    return jsonb_build_object('found', false, 'empty', false, 'reasons', '[]'::jsonb);
  end if;

  -- La cuenta que tiene el correo como principal va primero.
  select u.id, lower(u.email), u.created_at,
         coalesce(u.raw_user_meta_data ->> 'full_name', u.raw_user_meta_data ->> 'name')
    into v_holder, v_primary, v_created, v_name
  from auth.users u
  where u.id = any (v_ids)
  order by (lower(u.email) is not distinct from v_email) desc, u.created_at
  limit 1;

  select coalesce(nullif(btrim(p.full_name), ''), v_name) into v_name
  from (select 1) one
  left join public.users p on p.id = v_holder;

  if cardinality(v_ids) > 1 then
    v_reasons := v_reasons || 'multiple_accounts'::text;
  end if;
  if v_primary is distinct from v_email then
    v_reasons := v_reasons || 'identity_of_other_account'::text;
  end if;
  if exists (select 1 from public.admin_users a where a.user_id = v_holder) then
    v_reasons := v_reasons || 'admin'::text;
  end if;
  if coalesce((select b.environment from public.account_runtime_bindings b where b.user_id = v_holder), 'production')
     is distinct from
     coalesce((select b.environment from public.account_runtime_bindings b where b.user_id = p_driver_id), 'production') then
    v_reasons := v_reasons || 'other_environment'::text;
  end if;

  -- Con otro telefono puede ser de otra persona: no se ofrece borrarla.
  if exists (
    select 1
    from public.users h
    left join public.users d on d.id = p_driver_id
    cross join lateral (values (h.phone), (h.whatsapp_verified_phone)) as t(phone)
    where h.id = v_holder
      and coalesce(btrim(t.phone), '') <> ''
      and regexp_replace(t.phone, '\D', '', 'g') not in (
        regexp_replace(coalesce(d.phone, ''), '\D', '', 'g'),
        regexp_replace(coalesce(d.whatsapp_verified_phone, ''), '\D', '', 'g'))
  ) then
    v_reasons := v_reasons || 'other_phone'::text;
  end if;

  -- Claves foraneas de una columna hacia auth.users o public.users.
  for r in
    select c.conrelid::regclass as tbl, a.attname as col, n.nspname as sch, t.relname as name
    from pg_catalog.pg_constraint c
    join pg_catalog.pg_class t on t.oid = c.conrelid
    join pg_catalog.pg_namespace n on n.oid = t.relnamespace
    join pg_catalog.pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
    where c.contype = 'f'
      and pg_catalog.cardinality(c.conkey) = 1
      and c.confrelid in (
        pg_catalog.to_regclass('auth.users')::oid, pg_catalog.to_regclass('public.users')::oid)
      and n.nspname <> 'auth'
  loop
    -- Inofensivas: lo que la app crea sola al entrar.
    continue when r.sch = 'public' and (
      r.name in (
        'account_runtime_bindings', 'notifications', 'native_push_tokens', 'push_subscriptions',
        'app_error_logs', 'user_call_preferences', 'announcement_reads', 'driver_trip_view_presence',
        'map_provider_usage_report_guard', 'express_ad_events', 'audit_test_group_members',
        'whatsapp_verification_codes', 'whatsapp_verification_events')
      or (r.name = 'users' and r.col = 'id'));

    if r.sch = 'public' and r.name in ('wallet_accounts', 'wallet_country_accounts') then
      execute pg_catalog.format(
        'select exists (select 1 from %s where %I = $1 and balance is distinct from 0)', r.tbl, r.col)
        into v_found using v_holder;
    else
      execute pg_catalog.format('select exists (select 1 from %s where %I = $1)', r.tbl, r.col)
        into v_found using v_holder;
    end if;

    if v_found then
      v_reasons := v_reasons || pg_catalog.format('activity:%s.%s', r.sch, r.name);
    end if;
  end loop;

  -- Segundo freno: tablas de actividad conocidas, tengan o no clave foranea.
  for r in
    select pg_catalog.to_regclass('public.' || k.name) as tbl, k.col, k.name
    from (values
      ('driver_profiles', 'id'), ('driver_documents', 'driver_id'),
      ('ride_requests', 'passenger_id'), ('driver_offers', 'driver_id'),
      ('trips', 'passenger_id'), ('trips', 'driver_id'),
      ('delivery_requests', 'customer_id'), ('delivery_requests', 'courier_id'),
      ('marketplace_orders', 'customer_id'), ('wallet_transactions', 'user_id'),
      ('payment_transactions', 'payer_id'), ('payment_transactions', 'payee_id')
    ) as k(name, col)
    where exists (
      select 1 from pg_catalog.pg_attribute a
      where a.attrelid = pg_catalog.to_regclass('public.' || k.name)
        and a.attname = k.col and not a.attisdropped)
  loop
    execute pg_catalog.format('select exists (select 1 from %s where %I = $1)', r.tbl, r.col)
      into v_found using v_holder;
    if v_found and not (pg_catalog.format('activity:public.%s', r.name) = any (v_reasons)) then
      v_reasons := v_reasons || pg_catalog.format('activity:public.%s', r.name);
    end if;
  end loop;

  return jsonb_build_object(
    'found', true,
    'holder_id', v_holder,
    'name', v_name,
    'created_at', v_created,
    'empty', cardinality(v_reasons) = 0,
    'reasons', to_jsonb(v_reasons)
  );
end;
$function$;

create or replace function public.admin_release_empty_account(
  p_driver_id uuid,
  p_email text,
  p_actor uuid
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_email text := lower(btrim(coalesce(p_email, '')));
  v_status jsonb;
  v_holder uuid;
begin
  if not exists (select 1 from public.driver_profiles dp where dp.id = p_driver_id) then
    raise exception 'Este usuario no es conductor.';
  end if;

  v_holder := (public.admin_email_holder_status(p_driver_id, v_email) ->> 'holder_id')::uuid;
  if v_holder is null then
    raise exception 'No hay una cuenta que liberar.';
  end if;

  -- Bloquear primero y revisar despues: nada nuevo puede colgarse de la cuenta mientras tanto.
  perform 1 from auth.users u where u.id = v_holder for update;
  perform 1 from public.users p where p.id = v_holder for update;

  v_status := public.admin_email_holder_status(p_driver_id, v_email);
  if (v_status ->> 'holder_id') is distinct from v_holder::text
     or (v_status ->> 'empty') is distinct from 'true' then
    raise exception 'La cuenta ya no esta vacia; no se borro nada.';
  end if;

  -- public.users no siempre cae en cascada desde auth.users (ver delete_my_account).
  -- Las claves sin cascada frenan el borrado y se deshace todo.
  delete from public.users p where p.id = v_holder;
  delete from auth.users u where u.id = v_holder;

  insert into public.admin_audit_log(admin_user_id, action, entity_type, entity_id, details)
  values (
    p_actor,
    'empty_account_released',
    'users',
    v_holder::text,
    jsonb_build_object('email', v_email, 'for_driver', p_driver_id)
  );

  return jsonb_build_object('released', true);
end;
$function$;

revoke all on function public.admin_email_holder_status(uuid, text) from public, anon, authenticated;
revoke all on function public.admin_release_empty_account(uuid, text, uuid) from public, anon, authenticated;
grant execute on function public.admin_email_holder_status(uuid, text) to service_role;
grant execute on function public.admin_release_empty_account(uuid, text, uuid) to service_role;
