-- El mismo carnet o licencia puede estar en dos cuentas si LAS DOS son de Prueba (el propietario prueba Chile y Bolivia con
-- su propio documento). Si una de las dos es de Producción, sigue siendo repetido y va a revisión, como siempre.
create or replace function public.both_test_accounts_v1(p_a uuid, p_b uuid) returns boolean
language sql stable security definer set search_path to 'public' as $$
  select p_a is not null and p_b is not null
     and public.feature_switch_env_v1(p_a) = 'preview' and public.feature_switch_env_v1(p_b) = 'preview'
$$;
revoke all on function public.both_test_accounts_v1(uuid, uuid) from public, anon, authenticated;
grant execute on function public.both_test_accounts_v1(uuid, uuid) to service_role;

do $do$
declare r record; v text; n integer;
begin
  for r in select * from (values
    ('public.driver_auto_approval_read_check_v1(uuid,text)', 'where o.driver_id <> d.driver_id', 'd.driver_id', 'o.driver_id'),
    ('public.driver_auto_approval_read_check_v1(uuid,text)', 'and c.driver_id <> d.driver_id', 'd.driver_id', 'c.driver_id'),
    ('public.socure_docv_identity_check_v1(uuid)', 'where o.driver_id <> d.driver_id', 'd.driver_id', 'o.driver_id'),
    ('public.socure_docv_identity_check_v1(uuid)', 'and x.driver_id <> d.driver_id', 'd.driver_id', 'x.driver_id'),
    ('public.socure_docv_identity_check_v1(uuid)', 'and y.user_id <> d.driver_id', 'd.driver_id', 'y.user_id'),
    ('public.document_review_finish_v1(uuid,jsonb)', 'where d.driver_id <> j.driver_id', 'j.driver_id', 'd.driver_id'),
    ('public.document_review_finish_v1(uuid,jsonb)', 'and c.driver_id <> j.driver_id', 'j.driver_id', 'c.driver_id'),
    ('public.admin_document_review_scan_typed_v1()', 'where o.driver_id <> d.driver_id', 'd.driver_id', 'o.driver_id')
  ) t(fn, old, a, b) loop
    v := pg_get_functiondef(r.fn::regprocedure);
    n := (length(v) - length(replace(v, r.old, ''))) / length(r.old);
    if n <> 1 then raise exception 'carnet_repetido: % aparece % veces en %', r.old, n, r.fn; end if;
    execute replace(v, r.old, format('%s and not public.both_test_accounts_v1(%s, %s)', r.old, r.a, r.b));
  end loop;
end $do$;

-- Casos ya abiertos entre dos cuentas de Prueba: dejan de frenar a la cuenta.
update public.document_review_cases c
   set status = case when c.reasons <@ array['number_duplicate'] then 'same_person' else c.status end,
       resolved_at = case when c.reasons <@ array['number_duplicate'] then now() else c.resolved_at end,
       blocks_online = false, updated_at = now()
 where c.status = 'pending' and c.blocks_online and c.linked_count = 1 and public.both_test_accounts_v1(c.driver_id, c.linked_driver_id);
