-- Corrige el día del vencimiento que rellena la lectura automática. Antes se guardaba el día leído a las
-- 03:00 UTC, que es el INICIO de ese día en Chile (el documento quedaba vencido un día antes). Ahora usa la misma
-- regla que el resto de la app (driver_doc_expiration_end): la medianoche que termina ese día en el país del conductor.
-- Solo cambia cómo se calcula al rellenar un vencimiento vacío; no toca los datos ya guardados.

create or replace function public.document_review_save_read_v1(p_job uuid, p_read jsonb)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare
  j public.document_review_jobs%rowtype;
  d public.driver_documents%rowtype;
  v_type text := p_read->>'document_type';
  v_kind text;
  v_num text; v_birth date; v_issue date; v_expiry date;
  v_old_sig text; v_new_sig text; v_new_expires timestamptz;
  v_filled_expiry boolean := false; v_filled_license boolean := false; v_n integer;
begin
  select * into j from public.document_review_jobs where id = p_job and status = 'running';
  if not found or j.document_id is null then return jsonb_build_object('ok', false); end if;
  v_kind := case when v_type = 'licencia_conducir' then 'driver_license'
                 when v_type in ('cedula_identidad', 'cedula_extranjero') then 'identity_card' end;
  -- Solo se guarda lo leído si es el mismo tipo de documento que se subió (nunca un carné como licencia).
  if v_kind is null or v_kind <> j.kind then return jsonb_build_object('ok', false, 'reason', 'kind_mismatch'); end if;
  select * into d from public.driver_documents where id = j.document_id;
  if not found then return jsonb_build_object('ok', false); end if;

  v_num := upper(regexp_replace(trim(coalesce(p_read->>'number', '')), '\s+', ' ', 'g'));
  if length(v_num) > 30 or v_num !~ '^[0-9A-Z][0-9A-Z .\-/]*$'
     or length(regexp_replace(v_num, '[^0-9A-Z]', '', 'g')) < 5 then
    v_num := null;
  end if;
  begin v_birth := nullif(p_read->>'birth_date', '')::date; exception when others then v_birth := null; end;
  begin v_issue := nullif(p_read->>'issue_date', '')::date; exception when others then v_issue := null; end;
  begin v_expiry := nullif(p_read->>'expiry_date', '')::date; exception when others then v_expiry := null; end;
  if v_birth is not null and (v_birth < date '1900-01-01' or v_birth > current_date) then v_birth := null; end if;
  if v_issue is not null and (v_issue < date '1950-01-01' or v_issue > current_date + 1) then v_issue := null; end if;
  if v_expiry is not null and (v_expiry < date '1990-01-01' or v_expiry > date '2100-01-01') then v_expiry := null; end if;
  -- Emisión posterior al vencimiento: lectura contradictoria, se descartan las dos fechas.
  if v_issue is not null and v_expiry is not null and v_issue > v_expiry then v_issue := null; v_expiry := null; end if;

  insert into public.driver_document_reads(document_id, driver_id, kind, read_number, birth_date, issue_date, expiry_date, job_id, read_at)
  values (d.id, d.driver_id, j.kind, v_num, v_birth, v_issue, v_expiry, j.id, now())
  on conflict (document_id) do update set
    driver_id = excluded.driver_id, kind = excluded.kind, read_number = excluded.read_number,
    birth_date = excluded.birth_date, issue_date = excluded.issue_date, expiry_date = excluded.expiry_date,
    job_id = excluded.job_id, read_at = excluded.read_at;

  -- Vencimiento del documento: solo si estaba vacío y lo leído es de hoy en adelante (un vencimiento
  -- pasado mal leído bloquearía al conductor para ponerse en línea; lo leído igual se ve en el panel).
  -- Se guarda como los demás vencimientos: el instante en que termina ese día en la zona del país
  -- (la medianoche siguiente), así el último día de vigencia es el que dice el documento.
  if d.expires_at is null and v_expiry is not null and v_expiry >= current_date then
    v_new_expires := public.driver_doc_expiration_end(
      v_expiry, (select p.country_code from public.driver_profiles p where p.id = d.driver_id));
    v_old_sig := j.signature;
    v_new_sig := public.doc_review_signature_v1(d.front_object_path, d.document_number, v_new_expires);
    -- La firma del documento incluye el vencimiento: el trabajo toma la firma nueva ANTES de guardar,
    -- así no se encola otra lectura de la misma foto y la decisión automática sigue encontrando el trabajo.
    if v_new_sig <> v_old_sig and not exists (
         select 1 from public.document_review_jobs o where o.document_id = d.id and o.signature = v_new_sig) then
      update public.document_review_jobs set signature = v_new_sig where id = j.id;
    end if;
    update public.driver_documents set expires_at = v_new_expires where id = d.id and expires_at is null;
    get diagnostics v_n = row_count;
    v_filled_expiry := v_n > 0;
  end if;

  -- Número de licencia del conductor: solo si está vacío. No se toca updated_at.
  if j.kind = 'driver_license' and v_num is not null then
    update public.driver_profiles set license_number = left(v_num, 30)
      where id = d.driver_id and nullif(trim(coalesce(license_number, '')), '') is null;
    get diagnostics v_n = row_count;
    v_filled_license := v_n > 0;
  end if;

  return jsonb_build_object('ok', true, 'filled_expiry', v_filled_expiry, 'filled_license', v_filled_license);
end $$;

revoke all on function public.document_review_save_read_v1(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.document_review_save_read_v1(uuid, jsonb) to service_role;
