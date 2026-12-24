-- Un operador de zona tenía permisos asignados que el servidor no le dejaba usar: varias
-- funciones y la carpeta de fotos solo aceptaban al administrador central.
-- Aquí se le permite lo que ya tiene concedido, siempre dentro de su ciudad y en Producción
-- (lo comprueba admin_can). Lo que no tiene marcado sigue cerrado.

-- 1) Subir la foto de perfil («Editar ficha») o un documento («Revisar documentos»).
create or replace function public.admin_operator_can_upload_driver_file(p_name text)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select case
    when split_part(coalesce(p_name, ''), '/', 1) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      and split_part(p_name, '/', 2) in ('profile', 'documents')
    then coalesce(public.admin_can(
      case split_part(p_name, '/', 2) when 'profile' then 'drivers.edit' else 'drivers.review_documents' end,
      public.admin_zone_of_user(split_part(p_name, '/', 1)::uuid)), false)
    else false
  end;
$$;
revoke all on function public.admin_operator_can_upload_driver_file(text) from public, anon;
grant execute on function public.admin_operator_can_upload_driver_file(text) to authenticated;

drop policy if exists driver_onboarding_operator_insert on storage.objects;
create policy driver_onboarding_operator_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'driver-onboarding' and public.admin_operator_can_upload_driver_file(name));

-- 2) a 5) Cambios puntuales en funciones que ya existen. Si el texto esperado no está, no se aplica nada.
do $mig$
declare
  x record; v_def text;
begin
  for x in select * from (values
    -- 2) Guardar la ficha: al terminar pedía una función exclusiva del administrador central y se deshacía todo.
    ('public.admin_update_driver_profile(uuid,text,text,text,text,text,uuid,text,text,text,text,text,text,text,integer)',
     'return public.admin_driver_detail(p_user_id);',
     'if public.admin_zone_role_now() = ''operator'' then return public.admin_operator_driver_detail(p_user_id); end if;
  return public.admin_driver_detail(p_user_id);'),
    -- 3) Tamaños de paquete por vehículo: mismo permiso que los servicios del conductor.
    ('public.admin_set_driver_parcel_vehicle_grant(uuid,uuid,text,text,boolean)',
     'if auth.uid() is null or not public.is_admin() then',
     'if auth.uid() is null or not public.admin_can(''drivers.work_permissions'', public.admin_zone_of_user(p_driver_id)) then'),
    -- 4) Datos leídos de los documentos.
    ('public.admin_driver_document_reads_v1(uuid,text)',
     'if auth.uid() is null or not public.is_admin() then',
     'if auth.uid() is null or not public.admin_can(''drivers.view_documents'', public.admin_zone_of_user(p_user_id)) then'),
    ('public.admin_driver_document_reads_v1(uuid,text)',
     'if public.admin_zone_role_now() = ''operator'' then return ''[]''::jsonb; end if;', ''),
    -- 5) «Documentos por revisar»: ver y resolver los de su ciudad.
    ('public.admin_document_review_overview_v1(text,integer)',
     'if not public.document_review_admin_ok_v1(false) then',
     'if not (public.document_review_admin_ok_v1(false) or (public.admin_zone_role_now() = ''operator''
    and public.admin_can(''drivers.review_documents'', nullif(public.admin_access_context()->>''zone_id'', '''')::uuid))) then'),
    ('public.admin_document_review_overview_v1(text,integer)',
     'join public.account_runtime_bindings b on b.user_id = c.driver_id and b.environment = v_env
        group by c.status',
     'join public.account_runtime_bindings b on b.user_id = c.driver_id and b.environment = v_env
        left join public.driver_profiles zp on zp.id = c.driver_id
        where v_zone is null or zp.zone_id = v_zone
        group by c.status'),
    ('public.admin_document_review_resolve_v1(uuid,text)',
     'if not public.document_review_admin_ok_v1(true) then',
     'if not (public.document_review_admin_ok_v1(true) or (public.admin_zone_role_now() = ''operator''
    and public.admin_can(''drivers.review_documents'', public.admin_zone_of_user(
      (select k.driver_id from public.document_review_cases k where k.id = p_case))))) then')
  ) t(fn, antes, despues) loop
    v_def := pg_get_functiondef(x.fn::regprocedure);
    if length(v_def) - length(replace(v_def, x.antes, '')) <> length(x.antes) then
      raise exception 'Texto esperado no encontrado una sola vez en %', x.fn;
    end if;
    execute replace(v_def, x.antes, x.despues);
  end loop;
end $mig$;

-- 6) Cambiar el estado desde la ficha: el operador usa los mismos controles que los botones de la lista
-- (permiso de aprobar, rechazar o suspender, e identidad revisada).
create or replace function public.admin_update_driver_profile_v2(
  p_user_id uuid, p_full_name text, p_phone text, p_account_status text, p_license_number text, p_city text,
  p_zone_id uuid, p_approval_status text, p_online_status text, p_vehicle_type text, p_vehicle_brand text,
  p_vehicle_model text, p_vehicle_color text, p_vehicle_plate text, p_vehicle_year integer, p_channel text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  v_result jsonb;
begin
  perform public.admin_assert_target_environment(p_user_id,p_channel);
  if public.admin_zone_role_now() = 'operator' then
    if p_approval_status is distinct from (select approval_status from public.driver_profiles where id = p_user_id) then
      perform public.admin_set_driver_approval(p_user_id, p_approval_status);
    end if;
    if p_account_status is distinct from (select account_status from public.users where id = p_user_id) then
      perform public.admin_set_account_status(p_user_id, p_account_status);
    end if;
  end if;
  v_result := public.admin_update_driver_profile(
    p_user_id,p_full_name,p_phone,p_account_status,p_license_number,p_city,
    p_zone_id,p_approval_status,p_online_status,p_vehicle_type,p_vehicle_brand,
    p_vehicle_model,p_vehicle_color,p_vehicle_plate,p_vehicle_year
  );
  perform public.admin_log_action(
    'admin_scope_confirmed','driver_profile',p_user_id::text,
    jsonb_build_object('environment',lower(trim(p_channel)))
  );
  return v_result;
end;
$$;

-- 7) «Resolver emergencias SOS» se añadió después de dar el módulo de Seguridad: quien ya lo tenía
-- lo recibe, para que la alerta no se quede solo en lectura.
update public.admin_users
  set allowed_permissions = (select array_agg(distinct k order by k) from unnest(allowed_permissions || array['safety_sos.resolve']) k),
      updated_at = now()
  where access_role = 'operator' and active and 'safety_sos.view' = any(allowed_permissions)
    and not ('safety_sos.resolve' = any(allowed_permissions));
