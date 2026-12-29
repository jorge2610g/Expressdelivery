-- Pedido del propietario: en «Solicitudes», con Iquique elegido salían los carnés por revisar
-- de Trinidad. La lista y sus cantidades reciben ahora la ciudad elegida en el panel.
-- Un operador sigue viendo solo su ciudad, pida la que pida. Sin ciudad responde como antes:
-- la app instalada y «Lectura de documentos» la llaman así. Igual «Aprobación automática».
do $mig$
declare v_def text; v_new text; x record;
begin
  v_def := pg_get_functiondef('public.admin_document_review_overview_v1(text,integer)'::regprocedure);
  v_new := replace(v_def, 'p_limit integer DEFAULT 100)', 'p_limit integer DEFAULT 100, p_zone_id uuid DEFAULT NULL::uuid)');
  if v_new = v_def then raise exception 'No se encontró la firma esperada'; end if;
  v_def := v_new;
  v_new := replace(v_def, 'v_zone := nullif(v_ctx->>''zone_id'', '''')::uuid;',
                          'v_zone := coalesce(nullif(v_ctx->>''zone_id'', '''')::uuid, p_zone_id);');
  if v_new = v_def then raise exception 'No se encontró la ciudad esperada'; end if;
  -- Se reemplaza la anterior: con las dos, una llamada sin ciudad sería ambigua.
  drop function public.admin_document_review_overview_v1(text, integer);
  execute v_new;

  -- «Aprobación automática»: la lista, los totales y los que esperan, de la misma ciudad.
  v_def := pg_get_functiondef('public.admin_auto_approval_overview_v1(text,integer)'::regprocedure);
  for x in select * from (values
    ('p_limit integer DEFAULT 100)', 'p_limit integer DEFAULT 100, p_zone_id uuid DEFAULT NULL::uuid)'),
    ('v_zone := nullif(public.admin_access_context()->>''zone_id'', '''')::uuid;',
     'v_zone := coalesce(nullif(public.admin_access_context()->>''zone_id'', '''')::uuid, p_zone_id);'),
    ('where p_mode is null or p_mode = ''all'' or q.mode = p_mode),',
     'where (p_mode is null or p_mode = ''all'' or q.mode = p_mode)
        and (v_zone is null or exists (select 1 from public.driver_profiles z where z.id = q.driver_id and z.zone_id = v_zone))),'),
    ('where dp.approval_status = ''pending''',
     'where dp.approval_status = ''pending'' and (v_zone is null or dp.zone_id = v_zone)')
  ) t(antes, despues) loop
    v_new := replace(v_def, x.antes, x.despues);
    if v_new = v_def then raise exception 'No se encontró: %', x.antes; end if;
    v_def := v_new;
  end loop;
  drop function public.admin_auto_approval_overview_v1(text, integer);
  execute v_def;
end $mig$;

-- El entorno elegido arriba en el panel. Billeteras, deudas y documentos usaban el de la cuenta;
-- ahora, si el panel dice cuál está mirando y la cuenta lo tiene permitido, manda ese.
-- Solo el administrador central. Sin la cabecera (app instalada) responde como antes.
do $mig$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.admin_current_runtime_environment()'::regprocedure);
  v_new := regexp_replace(v_def, '  select b\.environment\s+into v_environment', $new$  if v_role = 'super_admin' then
    v_environment := lower(nullif(current_setting('request.headers', true), '')::json->>'x-admin-environment');
    if (v_environment = 'preview' and v_allow_preview) or (v_environment = 'production' and v_allow_production) then
      return v_environment;
    end if;
    v_environment := null;
  end if;

  select b.environment
    into v_environment$new$);
  if v_new = v_def then raise exception 'No se encontró el entorno esperado'; end if;
  execute v_new;
end $mig$;

-- Cobros, recargas y prueba del teléfono: solo la ciudad y el entorno elegidos.
-- Cobros de Producción sumaba también los viajes de Prueba.
do $mig$
declare v_def text; v_new text; x record;
begin
  for x in select * from (values
    ('admin_payment_overview_v2(timestamptz,timestamptz,uuid,integer,integer)', 'p_offset integer DEFAULT 0)', $r$p_offset integer DEFAULT 0, p_channel text DEFAULT 'production'::text)$r$),
    ('', $r$perform public.admin_assert_environment('production');$r$, 'p_channel := public.admin_assert_environment(p_channel);'),
    ('', $r$where p.status='paid'$r$, $r$where p.channel=p_channel and p.status='paid'$r$),
    ('', $r$where p.status='pending'$r$, $r$where p.channel=p_channel and p.status='pending'$r$),
    ('', 'where (p_from is null or p.created_at>=p_from)', 'where p.channel=p_channel and (p_from is null or p.created_at>=p_from)'),
    ('admin_topup_requests(text)', $r$p_status text DEFAULT 'pending'::text)$r$, $r$p_status text DEFAULT 'pending'::text, p_zone_id uuid DEFAULT NULL::uuid, p_channel text DEFAULT 'production'::text)$r$),
    ('', $r$perform public.admin_assert_environment('production');$r$, 'p_channel := public.admin_assert_environment(p_channel);'),
    ('', 'left join public.users u on u.id = r.user_id', 'left join public.users u on u.id = r.user_id left join public.driver_profiles dp on dp.id = r.user_id'),
    ('', 'where p_status is null or r.status = p_status', 'where r.channel = p_channel and (p_status is null or r.status = p_status)
      and (p_zone_id is null or coalesce(dp.zone_id, u.last_zone_id) = p_zone_id)'),
    ('admin_driver_phone_tests_v1(text,integer)', 'p_limit integer DEFAULT 100)', 'p_limit integer DEFAULT 100, p_zone_id uuid DEFAULT NULL::uuid)'),
    ('', 'driver_phone_tests where channel = p_channel', 'driver_phone_tests t where t.channel = p_channel'),
    ('', 'where t.channel = p_channel', 'where t.channel = p_channel and (p_zone_id is null or exists (select 1 from public.driver_profiles z where z.id = t.driver_id and z.zone_id = p_zone_id))')
  ) t(firma, antes, despues) loop
    if x.firma <> '' then
      if v_def is not null then execute v_def; end if;
      v_def := pg_get_functiondef(('public.' || x.firma)::regprocedure);
      execute 'drop function public.' || x.firma;
    end if;
    v_new := replace(v_def, x.antes, x.despues);
    if v_new = v_def then raise exception 'No se encontró: %', x.antes; end if;
    v_def := v_new;
  end loop;
  execute v_def;
end $mig$;

-- Una recarga se resuelve con permiso del entorno al que pertenece (antes exigía siempre Producción).
do $mig$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.admin_resolve_wallet_topup(uuid,text)'::regprocedure);
  v_new := replace(v_def, $r$perform public.admin_assert_environment('production');$r$, '');
  if v_new = v_def then raise exception 'No se encontró el permiso esperado'; end if;
  v_def := v_new;
  v_new := replace(v_def, $r$if v_req.status<>'pending' then$r$, $r$perform public.admin_assert_environment(public.normalize_runtime_channel(v_req.channel));
  if v_req.status<>'pending' then$r$);
  if v_new = v_def then raise exception 'No se encontró el estado esperado'; end if;
  execute v_new;
end $mig$;

-- «Quién hizo qué»: de qué ciudad y entorno es cada acción, por lo que la acción tocó:
-- la ciudad misma, un viaje, un pedido, un local o una persona. Sin nada de eso, es general.
create or replace function public.admin_audit_place_v1(p_entity_id text, p_details jsonb, out zone uuid, out env text)
language plpgsql stable security definer set search_path to 'public' as $function$
declare d jsonb := case when jsonb_typeof(p_details) = 'object' then p_details else '{}'::jsonb end; ids uuid[];
begin
  select array_agg(m[1]::uuid) into ids
  from unnest(array[d->>'zone_id', d->>'zones', d->>'trip_id', d->>'delivery_id', d->>'merchant_id', d->>'driver_id', d->>'user_id', p_entity_id]) v,
    lateral regexp_match(v, '[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}') m
  where m is not null;
  if ids is null then return; end if;

  select r.zone_id, r.channel into zone, env from public.trips t join public.ride_requests r on r.id = t.ride_request_id where t.id = any(ids) limit 1;
  if env is null then select r.zone_id, r.channel into zone, env from public.ride_requests r where r.id = any(ids) limit 1; end if;
  if env is null then select o.zone_id, o.channel into zone, env from public.marketplace_orders o where o.id = any(ids) limit 1; end if;
  if zone is null then select z.id into zone from public.service_zones z where z.id = any(ids) limit 1; end if;
  if zone is null then select m.zone_id into zone from public.marketplace_merchants m where m.id = any(ids) limit 1; end if;
  if zone is null then
    select coalesce(dp.zone_id, u.last_zone_id) into zone
    from public.users u left join public.driver_profiles dp on dp.id = u.id
    where u.id = any(ids || array(select c.driver_id from public.document_review_cases c where c.id = any(ids)))
    limit 1;
  end if;
end $function$;
revoke all on function public.admin_audit_place_v1(text, jsonb) from public, anon, authenticated;

do $mig$
declare v_def text; v_new text; x record;
begin
  v_def := pg_get_functiondef('public.admin_audit_list_v2(text,integer)'::regprocedure);
  for x in select * from (values
    ('p_limit integer DEFAULT 200)', 'p_limit integer DEFAULT 200, p_zone_id uuid DEFAULT NULL::uuid)'),
    ($r$'created_at',a.created_at$r$, $r$'created_at',a.created_at,
          'general',a.place_zone is null$r$),
    ('select l.*,', 'select l.*, pl.zone as place_zone,'),
    ($r$nullif(l.details->>'channel',''),$r$, $r$nullif(l.details->>'channel',''),
          pl.env,$r$),
    ('from public.admin_audit_log l', 'from public.admin_audit_log l
      cross join lateral public.admin_audit_place_v1(l.entity_id::text, l.details) pl'),
    ('where a.resolved_environment=v_channel', 'where a.resolved_environment=v_channel
      and (p_zone_id is null or a.place_zone is null or a.place_zone=p_zone_id)')
  ) t(antes, despues) loop
    v_new := replace(v_def, x.antes, x.despues);
    if v_new = v_def then raise exception 'No se encontró: %', x.antes; end if;
    v_def := v_new;
  end loop;
  drop function public.admin_audit_list_v2(text, integer);
  execute v_def;
end $mig$;

do $mig$
declare f text;
begin
  foreach f in array array['admin_document_review_overview_v1(text,integer,uuid)', 'admin_auto_approval_overview_v1(text,integer,uuid)',
    'admin_payment_overview_v2(timestamptz,timestamptz,uuid,integer,integer,text)', 'admin_topup_requests(text,uuid,text)',
    'admin_driver_phone_tests_v1(text,integer,uuid)', 'admin_audit_list_v2(text,integer,uuid)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated, service_role', f);
  end loop;
end $mig$;

notify pgrst, 'reload schema';
