-- Si se rechaza el carnet, la verificación anterior de Socure deja de valer: el conductor vuelve a Socure (no al
-- formulario) y esa aprobación ya no cuenta para el carnet que envíe después. «error» = se puede repetir.
create or replace function public.trg_socure_docv_document_rejected() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.socure_docv_checks set status = 'error', review_reason = 'document_rejected', updated_at = now()
   where user_id = new.driver_id and status in ('accepted', 'review', 'rejected');
  return null;
end $$;
revoke all on function public.trg_socure_docv_document_rejected() from public, anon, authenticated;

drop trigger if exists zz_socure_docv_document_rejected on public.driver_documents;
create trigger zz_socure_docv_document_rejected after update on public.driver_documents
  for each row when (new.status = 'rejected' and old.status is distinct from 'rejected' and new.document_type = 'identity_card')
  execute function public.trg_socure_docv_document_rejected();
