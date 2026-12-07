-- Datos leídos del carné y de la licencia (los ve solo el panel de administración).
-- Antes el lector (Gemini) solo dejaba banderas: el número quedaba como huella y la fecha de vencimiento
-- se usaba para decidir «vencido» sin guardarla. Ahora se guardan los valores leídos y validados para que
-- el panel muestre número, nacimiento, emisión y vencimiento. NO se guardan fotos ni nombres.
-- No es una función grande: no lleva interruptor propio (solo ocurre cuando ya está encendida la lectura).
--
-- * Tabla nueva driver_document_reads: RLS activa y SIN permisos para anon/authenticated. Ni el conductor
--   la lee; solo el servidor y la función de panel de abajo.
-- * document_review_save_read_v1 (solo service_role, la llama la función de borde antes de cerrar el trabajo):
--   guarda los valores leídos, rellena driver_documents.expires_at si está vacío y el vencimiento leído es
--   futuro, y rellena driver_profiles.license_number solo si está vacío (nunca pisa lo que puso un admin).
-- * admin_driver_document_reads_v1: lectura para la ficha del conductor en el panel.

create table if not exists public.driver_document_reads (
  document_id uuid primary key references public.driver_documents(id) on delete cascade,
  driver_id uuid not null references public.users(id) on delete cascade,
  kind text not null check (kind in ('identity_card', 'driver_license')),
  read_number text,
  birth_date date,
  issue_date date,
  expiry_date date,
  job_id uuid references public.document_review_jobs(id) on delete set null,
  read_at timestamptz not null default now()
);
create index if not exists driver_document_reads_driver_idx on public.driver_document_reads(driver_id);
alter table public.driver_document_reads enable row level security;
revoke all on public.driver_document_reads from public, anon, authenticated;
grant all on public.driver_document_reads to service_role;

-- Si el conductor cambia la foto del frente, lo leído de la foto anterior deja de valer.
create or replace function public.trg_driver_document_reads_clear()
returns trigger
language plpgsql security definer set search_path to 'public' as $$
begin
  if new.front_object_path is distinct from old.front_object_path then
    delete from public.driver_document_reads where document_id = new.id;
  end if;
  return new;
end $$;
revoke all on function public.trg_driver_document_reads_clear() from public, anon, authenticated;
drop trigger if exists trg_zz_driver_document_reads_clear on public.driver_documents;
create trigger trg_zz_driver_document_reads_clear
  after update of front_object_path on public.driver_documents
  for each row execute function public.trg_driver_document_reads_clear();

-- p_read: { document_type, number, birth_date, issue_date, expiry_date } ya normalizados por la función de borde.
-- Se vuelve a validar aquí. El trabajo debe estar «running». Devuelve solo banderas, nunca los datos.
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
  -- Se guarda a las 03:00 UTC como los vencimientos que ya existen.
  if d.expires_at is null and v_expiry is not null and v_expiry >= current_date then
    v_new_expires := (v_expiry::timestamp + interval '3 hours') at time zone 'UTC';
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

-- Ficha del conductor en el panel: lo leído por documento. Mismo control de entorno que el detalle del conductor.
create or replace function public.admin_driver_document_reads_v1(p_user_id uuid, p_channel text)
returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
begin
  if auth.uid() is null or not public.is_admin() then raise exception 'No autorizado'; end if;
  perform public.admin_assert_target_environment(p_user_id, p_channel);
  if public.admin_zone_role_now() = 'operator' then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'document_id', r.document_id, 'kind', r.kind, 'read_number', r.read_number,
      'birth_date', r.birth_date, 'issue_date', r.issue_date, 'expiry_date', r.expiry_date,
      'read_at', r.read_at) order by r.read_at desc)
    from public.driver_document_reads r where r.driver_id = p_user_id), '[]'::jsonb);
end $$;
revoke all on function public.admin_driver_document_reads_v1(uuid, text) from public, anon;
grant execute on function public.admin_driver_document_reads_v1(uuid, text) to authenticated;
