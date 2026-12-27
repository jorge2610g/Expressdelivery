-- Pedido por el propietario: lo que el conductor puede arreglar se lo pedimos a él; a una persona solo llega si no lo logra.
--  · Número mal escrito: se le dice que no coincide con el documento que subió y lo escribe de nuevo, sin otra foto.
--  · Carnet con aspecto raro: se le pide cargarlo otra vez (antes iba directo a una persona).
--  · En Bolivia también en Producción: antes llegaba el aviso, pero la app no dejaba cambiar nada.
-- Sigue el máximo de 3 intentos; después lo ve una persona.
create or replace function public.driver_document_retry_open_v1(p_driver uuid, p_reasons text[]) returns integer
language plpgsql security definer set search_path to 'public' as $$
declare d record; v_pref text; r text; v_text text; v_number boolean; v_n integer := 0;
begin
  if not exists (select 1 from public.driver_profiles where id = p_driver and approval_status = 'pending')
     or not (public.driver_photo_quality_enabled_v1(p_driver) or exists (
       select 1 from public.driver_profiles p left join public.service_zones z on z.id = p.zone_id
        where p.id = p_driver and upper(coalesce(z.country_code, p.country_code)) = 'BO')) then return 0; end if;
  for d in
    select x.id, public.driver_auto_approval_code_kind_v1(q.code) as kind
      from public.driver_documents x join public.driver_document_requirements q on q.id = x.requirement_id and q.active
      join public.driver_profiles p on p.id = x.driver_id
     where x.driver_id = p_driver and (q.country_code is null or upper(q.country_code) = upper(p.country_code))
       and (q.zone_id is null or q.zone_id = p.zone_id) and x.status in ('pending', 'verified')
       and public.driver_auto_approval_code_kind_v1(q.code) in ('identity', 'license')
     for update of x
  loop
    v_pref := d.kind || '\_%';
    -- El número va último: si además la foto no sirve, primero se pide la foto.
    select x into r from unnest(p_reasons) x where x like v_pref or x in ('names_differ', 'names_unreadable')
     order by x like 'names%', x like '%\_number\_mismatch', x limit 1;
    if r is null then continue; end if;
    v_number := r ~ '_number_mismatch$';
    v_text := case
      when r ~ '_(not_document|wrong_type)$' then 'La foto no muestra este documento. Toma una del original.'
      when v_number and d.kind = 'identity' then 'El número no coincide con el del carnet que subiste. Escríbelo de nuevo; no hace falta otra foto.'
      when v_number then 'El número no coincide con el de la licencia que subiste. Escríbelo de nuevo; no hace falta otra foto.'
      when r ~ '_odd_look$' then 'No se ve como un carnet oficial. Toma la foto del original: completo, a color y sin nada encima.'
      when r ~ '_expired$' then 'El documento está vencido.'
      when r = 'names_differ' then 'El nombre no coincide con el de tu otro documento.'
      else 'No se lee bien. Toma la foto con buena luz, completa y sin reflejos.' end;
    update public.driver_documents x set updated_at = now(), reviewed_at = now(), review_parts = x.review_parts ||
        (select jsonb_object_agg(k, (e - 'fix') || jsonb_build_object('status', 'rejected', 'reason', v_text,
            'version', coalesce((e->>'version')::integer, 0) + 1, 'reviewed_at', now())
            || case when v_number then '{"fix":"number"}'::jsonb else '{}'::jsonb end)
           from jsonb_each(x.review_parts) p(k, e)
          where k = any(case when v_number then array['front'] else array['front', 'back'] end)
            and nullif(e->>'path', '') is not null)
      where x.id = d.id and coalesce(x.review_parts->'front'->>'path', '') <> '';
    if found then v_n := v_n + 1; end if;
  end loop;
  return v_n;
end $$;
revoke all on function public.driver_document_retry_open_v1(uuid, text[]) from public, anon, authenticated;
grant execute on function public.driver_document_retry_open_v1(uuid, text[]) to service_role;

-- Al cambiar el número, la foto que solo esperaba ese cambio vuelve a «En revisión» y el documento se lee otra vez.
-- Va antes que los disparadores que calculan el estado del documento (se ejecutan por orden alfabético).
create or replace function public.trg_driver_number_corrected() returns trigger
language plpgsql security definer set search_path to 'public' as $$
declare s text; e jsonb;
begin
  if current_setting('app.driver_restore', true) = 'on' then return new; end if;
  foreach s in array array['front', 'back'] loop
    e := old.review_parts->s;
    if e->>'fix' = 'number' and e->>'status' = 'rejected' then
      new.review_parts := jsonb_set(new.review_parts, array[s], (e - 'fix' - 'reviewed_at') || jsonb_build_object(
        'status', 'pending', 'reason', null, 'version', coalesce((e->>'version')::integer, 0) + 1));
    end if;
  end loop;
  return new;
end $$;
revoke all on function public.trg_driver_number_corrected() from public, anon, authenticated;
drop trigger if exists trg_a_driver_number_corrected on public.driver_documents;
create trigger trg_a_driver_number_corrected before update on public.driver_documents
  for each row when (new.document_number is distinct from old.document_number and nullif(trim(coalesce(new.document_number, '')), '') is not null)
  execute function public.trg_driver_number_corrected();

do $do$
declare
  f text := pg_get_functiondef('public.driver_auto_approval_evaluate_core_v1(uuid,boolean)'::regprocedure);
  g text := pg_get_functiondef('public.driver_renewal_retry_v1(uuid)'::regprocedure);
  a text; b text;
begin
  if position('v_only_number' in f) = 0 then
    foreach a in array array[
      $a$, 'photo_quality', 'identity_odd_look')$a$,
      $a$                        or (r like '%\_number\_mismatch' and v_reasons <@ array['identity_number_mismatch', 'license_number_mismatch']::text[])
$a$,
      $a$v_prior_docs integer := 0;$a$,
      $a$'Vuelve a subir tus documentos'$a$,
      $a$'No pudimos leer bien tus documentos. Entra a Mis documentos y súbelos de nuevo con buena luz, completos, de frente y sin reflejos. Te quedan '$a$]
    loop
      if length(f) - length(replace(f, a, '')) <> length(a) then raise exception 'driver_auto_approval_evaluate_core_v1 cambió: %', a; end if;
      b := case
        when a like '%odd_look%' then $b$, 'photo_quality')$b$
        when a like '%number%' then ''
        when a like 'v_prior%' then a || ' v_only_number boolean := false;'
        when a like '%Vuelve%' then $b$case when v_only_number then 'Revisa el número de tu documento' else 'Vuelve a subir tus documentos' end$b$
        else $b$case when v_only_number then 'El número que escribiste no coincide con el documento que subiste. Entra a Mis documentos y escríbelo de nuevo; no hace falta otra foto. Te quedan '
                when 'identity_odd_look' = any(v_reasons) then 'Tu carnet no se ve como uno oficial. Entra a Mis documentos y toma la foto del original: completo, a color y sin nada encima. Te quedan '
                else $b$ || a || ' end' end;
      f := replace(f, a, b);
    end loop;
    a := $a$  if v_decision = 'document_retry' and not v_renewal then$a$;
    if length(f) - length(replace(f, a, '')) <> length(a) then raise exception 'driver_auto_approval_evaluate_core_v1 cambió'; end if;
    execute replace(f, a, $n$  v_only_number := v_reasons <@ array['identity_number_mismatch', 'license_number_mismatch']::text[];
$n$ || a);
  end if;

  -- Renovación de un conductor ya aprobado: sigue con lo anterior y el aviso dice que revise el número.
  if position('number_mismatch' in g) = 0 then
    a := $a$      else 'No pudimos verificar tus documentos nuevos. Siguen los anteriores. Súbelos$a$;
    if length(g) - length(replace(g, a, '')) <> length(a) then raise exception 'driver_renewal_retry_v1 cambió'; end if;
    execute replace(g, a, $n$      when (select x.reasons <@ array['identity_number_mismatch', 'license_number_mismatch']::text[]
              from public.driver_auto_approval_decisions x where x.driver_id = p_driver order by x.updated_at desc limit 1)
        then 'El número que escribiste no coincide con el documento nuevo. Siguen los anteriores. Vuelve a enviarlo con el número correcto.'
$n$ || a);
  end if;
end $do$;
