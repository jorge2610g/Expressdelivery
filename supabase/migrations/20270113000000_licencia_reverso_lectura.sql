-- La lectura de la licencia también recibe la ruta del reverso: en Chile el vencimiento puede estar ahí.
-- Solo cambia ese dato en «document_review_claim_v1»; topes, orden y permisos siguen iguales.
do $do$
declare
  f text := pg_get_functiondef('public.document_review_claim_v1(uuid, integer)'::regprocedure);
  a text := $a$'back_path', case when j.kind = 'identity_card' and v_typed.back_object_path is distinct$a$;
begin
  if (length(f) - length(replace(f, a, ''))) <> length(a) then
    if position($b$'back_path', case when v_typed.back_object_path is distinct$b$ in f) > 0 then return; end if;
    raise exception 'document_review_claim_v1 cambió: revisar esta migración';
  end if;
  execute replace(f, a, $n$'back_path', case when v_typed.back_object_path is distinct$n$);
end $do$;
