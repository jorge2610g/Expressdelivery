-- Didit (US$ 0,20 por carnet) queda solo para emergencias. Un carnet dudoso primero se le pide otra vez al conductor.
-- Didit entra únicamente si:
--   a) Gemini no responde y ya es el último intento de ese trabajo (p_technical), o
--   b) el conductor ya volvió a subir el carnet dos veces y sigue dudoso. Una sola vez por ronda (30 días o hasta aprobarse).
create or replace function public.didit_emergency_v1(p_job uuid, p_technical boolean default false) returns boolean
language plpgsql stable security definer set search_path to 'public' as $$
declare j public.document_review_jobs%rowtype; v_max integer; v_since timestamptz;
begin
  select * into j from public.document_review_jobs where id = p_job and kind = 'identity_card';
  if not found then return false; end if;
  if p_technical then
    select coalesce(doc_review_max_attempts, 3) into v_max from public.app_settings where id = true;
    return j.attempts >= coalesce(v_max, 3);
  end if;
  select greatest(now() - interval '30 days', coalesce(max(a.updated_at), '-infinity'::timestamptz)) into v_since
    from public.driver_auto_approval_decisions a where a.driver_id = j.driver_id and a.decision = 'approved';
  return (select count(*) from public.driver_auto_approval_decisions d
           where d.driver_id = j.driver_id and d.decision = 'document_retry' and d.created_at > v_since
             and exists (select 1 from unnest(d.reasons) r where r like 'identity\_%')) >= 2
     and not exists (select 1 from public.document_review_jobs x
           where x.driver_id = j.driver_id and x.id <> j.id and x.kind = 'identity_card'
             and x.model = 'didit-id-verification' and x.finished_at > v_since);
end $$;
revoke all on function public.didit_emergency_v1(uuid, boolean) from public, anon, authenticated;
grant execute on function public.didit_emergency_v1(uuid, boolean) to service_role;
