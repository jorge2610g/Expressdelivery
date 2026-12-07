-- El carnet del pasajero debe ser boliviano: si el lector ve otro país se le vuelve a pedir; si no se sabe, revisión manual.
alter table public.passenger_identity add column if not exists document_country text;

create or replace function public.passenger_identity_apply_v1(
  p_user uuid,
  p_check uuid,
  p_kind text,
  p_result jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  s record;
  r public.passenger_identity%rowtype;
  v_today date := public.passenger_identity_today_v1();
  v_rd jsonb := coalesce(p_result->'read', '{}'::jsonb);
  v_face jsonb := coalesce(p_result->'face', '{}'::jsonb);
  v_face_status text := coalesce(v_face->>'status', 'unavailable');
  v_sim numeric := nullif(v_face->>'similarity', '')::numeric;
  v_live numeric := nullif(v_face->>'liveness', '')::numeric;
  v_live_ok boolean := case when v_face ? 'live' and jsonb_typeof(v_face->'live') = 'boolean' then (v_face->>'live')::boolean else null end;
  v_is_doc boolean := case when v_rd ? 'is_identity_document' and jsonb_typeof(v_rd->'is_identity_document') = 'boolean' then (v_rd->>'is_identity_document')::boolean else null end;
  v_country text := upper(nullif(btrim(coalesce(v_rd->>'country', '')), ''));
  v_expiry date;
  v_birth date;
  v_issue date;
  v_name text := nullif(btrim(coalesce(v_rd->>'full_name', '')), '');
  v_status text;
  v_reasons text[] := '{}';
  v_sim_min numeric;
  v_live_min numeric;
  v_face_ok boolean;
begin
  select * into s from public.app_settings where id = true;
  select * into r from public.passenger_identity where user_id = p_user;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'not_found');
  end if;
  v_sim_min := coalesce(s.auto_approval_face_similarity_min, 0.85);
  v_live_min := coalesce(s.auto_approval_face_liveness_min, 0.6);
  begin v_expiry := nullif(v_rd->>'expiry_date', '')::date; exception when others then v_expiry := null; end;
  begin v_birth := nullif(v_rd->>'birth_date', '')::date; exception when others then v_birth := null; end;
  begin v_issue := nullif(v_rd->>'issue_date', '')::date; exception when others then v_issue := null; end;
  if v_name is not null and (length(v_name) not between 5 and 120 or v_name !~ '^[[:alpha:]][[:alpha:] ''’-]*$') then
    v_name := null;
  end if;

  update public.passenger_identity_checks
     set status = case when v_face_status = 'error' then 'error' else 'done' end,
         calls_spent = coalesce(nullif(p_result->>'calls_spent', '')::integer, 0),
         similarity = v_sim, liveness = v_live,
         error = left(p_result->>'error', 120), finished_at = now()
   where id = p_check and user_id = p_user;

  v_face_ok := v_face_status = 'done' and v_sim is not null and v_sim >= v_sim_min
               and coalesce(v_live_ok, v_live >= v_live_min, false);

  if p_kind = 'selfie' then
    -- Selfie diaria contra la foto verificada. Si no se puede comparar, no se quita la verificación.
    if v_face_status = 'done' and v_sim is not null and not v_face_ok then
      update public.passenger_identity
         set status = 'manual_review', similarity = v_sim, liveness = v_live,
             reasons = array[case when coalesce(v_live_ok, true) then 'selfie_mismatch' else 'selfie_liveness_failed' end],
             updated_at = now()
       where user_id = p_user;
      return jsonb_build_object('ok', true, 'decision', 'manual_review');
    end if;
    update public.passenger_identity
       set similarity = coalesce(v_sim, similarity), liveness = coalesce(v_live, liveness),
           reasons = case when v_face_ok then '{}' else array['face_unavailable'] end,
           updated_at = now()
     where user_id = p_user;
    return jsonb_build_object('ok', true, 'decision', case when v_face_ok then 'approved' else 'unchanged' end);
  end if;

  -- Primera vez: carnet + selfie.
  if jsonb_typeof(v_rd) = 'object' and v_rd = '{}'::jsonb then
    v_status := 'manual_review'; v_reasons := array['reader_unavailable'];
  elsif v_is_doc is distinct from true then
    v_status := 'retry'; v_reasons := array['not_identity_document'];
  elsif v_country in ('OTHER', 'CL') then
    v_status := 'retry'; v_reasons := array['not_bolivian'];
  elsif v_country is distinct from 'BO' then
    v_status := 'manual_review'; v_reasons := array['country_unknown'];
  elsif v_expiry is not null and v_expiry < v_today then
    v_status := 'retry'; v_reasons := array['expired'];
  elsif v_name is null then
    v_status := 'manual_review'; v_reasons := array['name_unreadable'];
  elsif v_face_ok then
    v_status := 'approved';
  elsif v_face_status = 'done' and v_sim is not null then
    v_status := 'manual_review';
    v_reasons := array[case when coalesce(v_live_ok, true) then 'face_mismatch' else 'liveness_failed' end];
  else
    v_status := 'manual_review'; v_reasons := array['face_unavailable'];
  end if;

  update public.passenger_identity
     set status = v_status,
         reasons = v_reasons,
         read_full_name = v_name,
         document_type = left(v_rd->>'document_type', 60),
         document_country = left(v_country, 10),
         document_number = left(v_rd->>'number', 40),
         birth_date = v_birth, issue_date = v_issue, expiry_date = v_expiry,
         is_identity_document = v_is_doc,
         similarity = v_sim, liveness = v_live,
         reference_path = case when v_status = 'approved' then selfie_path else reference_path end,
         verified_at = case when v_status = 'approved' then now() else verified_at end,
         last_selfie_on = case when v_status = 'approved' then v_today else last_selfie_on end,
         updated_at = now()
   where user_id = p_user;

  if v_status = 'approved' and v_name is not null then
    update public.users set full_name = v_name, updated_at = now() where id = p_user;
  end if;
  return jsonb_build_object('ok', true, 'decision', v_status);
end;
$$;
