-- Socure DocV para conductores de Chile (pedido del propietario, 2026-12-27).
-- Usa el interruptor que ya existe (`socure_docv_enabled`): no crea ninguno ni cambia reglas.
-- Producción sigue sin regla = apagado. Solo país CL; en Bolivia sigue Didit como hoy.
-- Un resultado «accepted» reemplaza la lectura del carnet (Gemini/Didit) dentro de la aprobación automática.
-- Licencia, vehículo, demás documentos y la foto de perfil (Luxand) se siguen comprobando igual.
-- No se guarda ninguna foto ni número de documento: huellas HMAC, vencimiento y decisión.

begin;

-- Lo guardado hasta hoy se creó en el sandbox (Prueba). Las filas nuevas deben decir su entorno.
alter table public.socure_docv_checks
  add column if not exists environment text not null default 'preview'
    check (environment in ('preview','production')),
  add column if not exists number_hmac text,
  add column if not exists name_token_hashes text[],
  add column if not exists document_expires_on date,
  add column if not exists review_reason text,
  add column if not exists number_match boolean,
  add column if not exists number_match_sig text;
alter table public.socure_docv_checks alter column environment drop default;

-- El conductor solo puede ver el estado; las huellas quedan para el servidor.
revoke select on public.socure_docv_checks from authenticated;
grant select (id, user_id, status, environment, created_at, completed_at)
  on public.socure_docv_checks to authenticated;

-- Tope de gasto como el de Didit. Solo cuenta Producción (el sandbox es gratis).
alter table public.app_settings
  add column if not exists socure_monthly_cap_usd numeric(8,2) not null default 9.00,
  add column if not exists socure_eval_cost_usd numeric(8,2) not null default 1.00;
comment on column public.app_settings.socure_monthly_cap_usd is
  'Gasto mensual máximo (US$) en verificaciones Socure de Producción. Al llegar sigue el camino de siempre.';
comment on column public.app_settings.socure_eval_cost_usd is
  'Costo estimado (US$) de una verificación Socure. Ajustar al precio real del contrato.';

-- ¿Puede este usuario verificarse con Socure? null = sí.
create or replace function public.socure_docv_access_v1(p_user uuid, p_zone uuid default null)
returns text
language plpgsql stable security definer set search_path to 'public' as $$
declare v_prof public.driver_profiles%rowtype; v_zone uuid;
begin
  if p_user is null then return 'not_allowed'; end if;
  select * into v_prof from public.driver_profiles where id = p_user;
  -- Solo registro de conductor: a un aprobado, rechazado, suspendido o en manos de una persona no se le pide.
  if v_prof.id is not null and (v_prof.approval_status is distinct from 'pending' or v_prof.manual_review_required) then
    return 'not_allowed';
  end if;
  v_zone := coalesce(v_prof.zone_id, p_zone, (select u.last_zone_id from public.users u where u.id = p_user));
  if not exists (select 1 from public.service_zones z
                 where z.id = v_zone and z.active and upper(z.country_code) = 'CL') then
    return 'feature_off';
  end if;
  -- Sin aprobación automática el resultado no sirve de nada: camino de siempre.
  if not public.feature_switch_enabled_v1('socure_docv_enabled', p_user, v_zone)
     or not public.feature_switch_enabled_v1('auto_approval_shadow_enabled', p_user, v_zone)
     or not public.feature_switch_enabled_v1('doc_review_shadow_enabled', p_user, v_zone) then
    return 'feature_off';
  end if;
  return null;
end $$;
revoke all on function public.socure_docv_access_v1(uuid, uuid) from public, anon, authenticated;
grant execute on function public.socure_docv_access_v1(uuid, uuid) to service_role;

-- Lo que la app necesita para mostrar (o no) la verificación y su estado.
create or replace function public.my_socure_docv_state_v1(p_zone uuid default null)
returns jsonb
language sql stable security definer set search_path to 'public' as $$
  select case when public.socure_docv_access_v1(auth.uid(), p_zone) is not null
    then jsonb_build_object('available', false)
    else jsonb_build_object('available', true, 'status', (
      select c.status from public.socure_docv_checks c
       where c.user_id = auth.uid() and c.environment = public.feature_switch_env_v1(auth.uid())
         and c.eval_id not like 'reserva-%'
       order by c.created_at desc limit 1))
    end
$$;
revoke all on function public.my_socure_docv_state_v1(uuid) from public, anon;
grant execute on function public.my_socure_docv_state_v1(uuid) to authenticated, service_role;

-- Aparta un intento (límite diario y tope mensual) antes de llamar a Socure.
create or replace function public.socure_docv_reserve_v1(p_user uuid, p_zone uuid default null)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare s record; v_error text; v_env text; v_used integer; v_id uuid := gen_random_uuid();
begin
  v_error := public.socure_docv_access_v1(p_user, p_zone);
  if v_error is not null then return jsonb_build_object('ok', false, 'error', v_error); end if;
  perform pg_advisory_xact_lock(hashtext('socure_docv_reserve'));
  v_env := public.feature_switch_env_v1(p_user);
  if (select count(*) from public.socure_docv_checks
       where user_id = p_user and created_at >= now() - interval '24 hours') >= 5 then
    return jsonb_build_object('ok', false, 'error', 'too_many');
  end if;
  if v_env = 'production' then
    select * into s from public.app_settings where id = true;
    select count(*) into v_used from public.socure_docv_checks
      where environment = 'production'
        and created_at >= date_trunc('month', now() at time zone 'utc') at time zone 'utc'
        and not (eval_id like 'reserva-%' and status = 'error');
    if (v_used + 1) * s.socure_eval_cost_usd > s.socure_monthly_cap_usd then
      return jsonb_build_object('ok', false, 'error', 'monthly_cap');
    end if;
  end if;
  insert into public.socure_docv_checks(id, user_id, role, eval_id, status, environment)
  values (v_id, p_user, 'driver', 'reserva-' || v_id, 'pending', v_env);
  return jsonb_build_object('ok', true, 'check_id', v_id, 'environment', v_env);
end $$;
revoke all on function public.socure_docv_reserve_v1(uuid, uuid) from public, anon, authenticated;
grant execute on function public.socure_docv_reserve_v1(uuid, uuid) to service_role;

-- La verificación que cuenta para aprobar: la última con resultado, del mismo entorno que la cuenta,
-- de un conductor de Chile que todavía está registrándose y con el interruptor encendido.
create or replace function public.socure_docv_current_v1(p_driver uuid)
returns public.socure_docv_checks
language sql stable security definer set search_path to 'public' as $$
  select c.* from public.socure_docv_checks c
    join public.driver_profiles p on p.id = c.user_id
   where c.user_id = p_driver
     and p.approval_status = 'pending' and upper(p.country_code) = 'CL'
     and c.environment = public.feature_switch_env_v1(p_driver)
     and c.status in ('accepted', 'rejected', 'review')
     and public.feature_switch_enabled_v1('socure_docv_enabled', p_driver, p.zone_id)
   order by c.completed_at desc nulls last, c.created_at desc limit 1
$$;
revoke all on function public.socure_docv_current_v1(uuid) from public, anon, authenticated;
grant execute on function public.socure_docv_current_v1(uuid) to service_role;

-- El número tecleado se compara en el servidor de funciones (el secreto de las huellas no está en la base).
create or replace function public.socure_docv_number_pending_v1(p_driver uuid)
returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare c public.socure_docv_checks; v_number text;
begin
  c := public.socure_docv_current_v1(p_driver);
  if c.id is null or c.status <> 'accepted' then return null; end if;
  select nullif(trim(d.document_number), '') into v_number
    from public.driver_documents d join public.driver_document_requirements r on r.id = d.requirement_id
   where d.driver_id = p_driver and public.driver_auto_approval_code_kind_v1(r.code) = 'identity'
   order by d.updated_at desc nulls last limit 1;
  if v_number is null or c.number_match_sig is not distinct from md5(v_number) then return null; end if;
  return jsonb_build_object('check_id', c.id, 'number', v_number, 'number_hmac', c.number_hmac);
end $$;
revoke all on function public.socure_docv_number_pending_v1(uuid) from public, anon, authenticated;
grant execute on function public.socure_docv_number_pending_v1(uuid) to service_role;

create or replace function public.socure_docv_number_result_v1(p_check uuid, p_number text, p_match boolean)
returns void
language sql security definer set search_path to 'public' as $$
  update public.socure_docv_checks
     set number_match = coalesce(p_match, false), number_match_sig = md5(p_number), updated_at = now()
   where id = p_check
$$;
revoke all on function public.socure_docv_number_result_v1(uuid, text, boolean) from public, anon, authenticated;
grant execute on function public.socure_docv_number_result_v1(uuid, text, boolean) to service_role;

-- Misma forma que driver_auto_approval_read_check_v1. null = no hay resultado de Socure: se lee el carnet.
create or replace function public.socure_docv_identity_check_v1(p_doc uuid)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare
  d public.driver_documents%rowtype; c public.socure_docv_checks;
  v_reasons text[] := '{}'; v_keys text[]; v_dups integer := 0;
begin
  select * into d from public.driver_documents where id = p_doc;
  if not found then return null; end if;
  c := public.socure_docv_current_v1(d.driver_id);
  if c.id is null then
    -- Si la lectura se saltó por un resultado que ya no vale (interruptor apagado), se pide ahora.
    if exists (select 1 from public.socure_docv_checks x where x.user_id = d.driver_id and x.status = 'accepted') then
      perform public.document_review_enqueue_v1(d.id, 'submit', null);
    end if;
    return null;
  end if;
  if c.status <> 'accepted' then
    return jsonb_build_object('reasons', to_jsonb(array['socure_' || c.status]), 'missing', '[]'::jsonb);
  end if;
  if nullif(trim(coalesce(d.front_object_path, '')), '') is null
     or nullif(trim(coalesce(d.document_number, '')), '') is null then
    return jsonb_build_object('reasons', '[]'::jsonb, 'missing', to_jsonb(array['identity_incomplete']));
  end if;
  if c.number_match_sig is distinct from md5(trim(d.document_number)) then
    return jsonb_build_object('reasons', '[]'::jsonb, 'missing', to_jsonb(array['read_identity']));
  end if;
  if c.number_match is not true then v_reasons := array_append(v_reasons, 'socure_number_mismatch'); end if;
  if c.document_expires_on is not null and c.document_expires_on < current_date then
    v_reasons := array_append(v_reasons, 'socure_expired');
  end if;
  if coalesce(array_length(c.name_token_hashes, 1), 0) = 0 or c.number_hmac is null then
    v_reasons := array_append(v_reasons, 'socure_data_missing');
  end if;

  v_keys := public.document_number_keys_v1(d.document_number, 'CL');
  select count(distinct o.driver_id) into v_dups
    from public.driver_documents o
    left join public.driver_profiles op on op.id = o.driver_id
   where o.driver_id <> d.driver_id and o.document_type = 'identity_card' and o.document_number is not null
     and v_keys[1] is not null and v_keys[1] = any(public.document_number_keys_v1(o.document_number, 'CL'))
     and (op.country_code is null or op.country_code = 'CL')
     and not exists (select 1 from public.document_review_cases r
                     where r.driver_id = d.driver_id and r.kind = 'identity_card'
                       and r.status in ('approved', 'same_person') and r.linked_driver_id = o.driver_id);
  if v_dups = 0 and c.number_hmac is not null then
    select count(*) into v_dups from (
      select x.driver_id from public.document_review_cases x
       where x.number_hmac = c.number_hmac and x.kind = 'identity_card' and x.driver_id <> d.driver_id
      union
      select y.user_id from public.socure_docv_checks y
       where y.number_hmac = c.number_hmac and y.environment = c.environment and y.user_id <> d.driver_id
    ) o(driver_id)
    where not exists (select 1 from public.document_review_cases r
                      where r.driver_id = d.driver_id and r.kind = 'identity_card'
                        and r.status in ('approved', 'same_person') and r.linked_driver_id = o.driver_id);
  end if;
  if v_dups > 0 then v_reasons := array_append(v_reasons, 'identity_number_duplicate'); end if;

  return jsonb_build_object('reasons', to_jsonb(v_reasons), 'missing', '[]'::jsonb,
    'hashes', to_jsonb(coalesce(c.name_token_hashes, '{}'::text[])));
end $$;
revoke all on function public.socure_docv_identity_check_v1(uuid) from public, anon, authenticated;
grant execute on function public.socure_docv_identity_check_v1(uuid) to service_role;

-- Cambios puntuales sobre las funciones vigentes: si el texto esperado no está, la migración se detiene.
do $mig$
declare p record; v_def text;
begin
  for p in select * from (values
    ('public.driver_auto_approval_evaluate_core_v1(uuid,boolean)',
     'v_ri := public.driver_auto_approval_read_check_v1(v_idd.id, ''identity_card'');',
     'v_ri := coalesce(public.socure_docv_identity_check_v1(v_idd.id),
      public.driver_auto_approval_read_check_v1(v_idd.id, ''identity_card''));'),
    -- Lo que Socure rechaza o duda lo ve una persona: no se pide volver a subir documentos.
    ('public.driver_auto_approval_evaluate_core_v1(uuid,boolean)',
     'or right(r, 17) = ''_number_duplicate'')',
     'or right(r, 17) = ''_number_duplicate'' or left(r, 7) = ''socure_'')'),
    -- Carnet ya comprobado por Socure: no se paga otra lectura.
    ('public.document_review_enqueue_v1(uuid,text,uuid)',
     'if public.doc_review_access_v1(d.driver_id) is not null then return false; end if;',
     'if public.doc_review_access_v1(d.driver_id) is not null then return false; end if;
  if p_source = ''submit'' and d.document_type = ''identity_card''
     and (public.socure_docv_current_v1(d.driver_id)).status = ''accepted'' then
    return false;
  end if;')
  ) as x(fn, old_text, new_text) loop
    v_def := pg_get_functiondef(p.fn::regprocedure);
    if position(p.new_text in v_def) > 0 then continue; end if;
    if position(p.old_text in v_def) = 0 then raise exception 'texto esperado no encontrado en %: %', p.fn, p.old_text; end if;
    execute replace(v_def, p.old_text, p.new_text);
  end loop;
end
$mig$;

commit;
