-- Pedido del propietario: en «Solicitudes», con Iquique elegido salían los carnés por revisar
-- de Trinidad. La lista y sus cantidades reciben ahora la ciudad elegida en el panel.
-- Un operador sigue viendo solo su ciudad, pida la que pida. Sin ciudad responde como antes:
-- la app instalada y «Lectura de documentos» la llaman así.
do $mig$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.admin_document_review_overview_v1(text,integer)'::regprocedure);
  v_new := replace(v_def, 'p_limit integer DEFAULT 100)', 'p_limit integer DEFAULT 100, p_zone_id uuid DEFAULT NULL::uuid)');
  if v_new = v_def then raise exception 'No se encontró la firma esperada'; end if;
  v_def := v_new;
  v_new := replace(v_def, 'v_zone := nullif(v_ctx->>''zone_id'', '''')::uuid;',
                          'v_zone := coalesce(nullif(v_ctx->>''zone_id'', '''')::uuid, p_zone_id);');
  if v_new = v_def then raise exception 'No se encontró la ciudad esperada'; end if;
  -- Se reemplaza la anterior: con las dos, una llamada sin ciudad sería ambigua.
  drop function public.admin_document_review_overview_v1(text, integer);
  execute v_new;
end $mig$;

revoke all on function public.admin_document_review_overview_v1(text, integer, uuid) from public, anon;
grant execute on function public.admin_document_review_overview_v1(text, integer, uuid) to authenticated, service_role;

notify pgrst, 'reload schema';
