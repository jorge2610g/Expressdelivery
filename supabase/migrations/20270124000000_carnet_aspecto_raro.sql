-- Carnet de Bolivia con aspecto raro (letra, posición, escudo, banderas o fondo que no son los oficiales).
-- Si Didit no lo aprueba, lo revisa una persona: no se aprueba solo, no se rechaza y no se pide subirlo de nuevo.
-- Lo escribe document-review-run; sin ese dato todo sigue igual que antes.
alter table public.document_review_jobs
  add column if not exists look_odd boolean not null default false,
  add column if not exists look_reasons text[] not null default '{}';

do $do$
declare
  f text; a text;
begin
  -- 1) Al terminar la lectura: guarda el aspecto y abre un caso «odd_look» para el panel.
  f := pg_get_functiondef('public.document_review_finish_v1(uuid,jsonb)'::regprocedure);
  if position('odd_look' in f) = 0 then
    a := $a$    if p_result->>'name_matches' = 'false' then$a$;
    if length(f) - length(replace(f, a, '')) <> length(a) then raise exception 'document_review_finish_v1 cambió'; end if;
    f := replace(f, a, $n$    if j.kind = 'identity_card' and p_result->>'look_odd' = 'true' then v_reasons := array_append(v_reasons, 'odd_look'); end if;
$n$ || a);
    a := $a$    status = 'done', finished_at = now(), error = null,$a$;
    if length(f) - length(replace(f, a, '')) <> length(a) then raise exception 'document_review_finish_v1 cambió'; end if;
    f := replace(f, a, a || $n$
    look_odd = coalesce(v_is_doc and j.kind = 'identity_card' and p_result->>'look_odd' = 'true', false),
    look_reasons = case when jsonb_typeof(p_result->'look_reasons') = 'array'
      then array(select left(x, 40) from jsonb_array_elements_text(p_result->'look_reasons') x limit 15) else '{}' end,$n$);
    execute f;
  end if;

  -- 2) La aprobación automática lo lleva como motivo propio.
  f := pg_get_functiondef('public.driver_auto_approval_read_check_v1(uuid,text)'::regprocedure);
  if position('_odd_look' in f) = 0 then
    a := $a$  if j.rut_valid is false then$a$;
    if length(f) - length(replace(f, a, '')) <> length(a) then raise exception 'driver_auto_approval_read_check_v1 cambió'; end if;
    execute replace(f, a, $n$  if j.look_odd then v_reasons := array_append(v_reasons, v_pref || '_odd_look'); end if;
$n$ || a);
  end if;

  -- 3) Con ese motivo no se le pide al conductor volver a subirlo: pasa a una persona.
  f := pg_get_functiondef('public.driver_auto_approval_evaluate_core_v1(uuid,boolean)'::regprocedure);
  if position('identity_odd_look' in f) = 0 then
    a := $a$'approval_failed', 'country_missing', 'photo_quality')$a$;
    if length(f) - length(replace(f, a, '')) <> length(a) then raise exception 'driver_auto_approval_evaluate_core_v1 cambió'; end if;
    execute replace(f, a, $n$'approval_failed', 'country_missing', 'photo_quality', 'identity_odd_look')$n$);
  end if;
end $do$;
