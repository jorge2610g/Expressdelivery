-- Un pedido de restaurante o súper se califica una sola vez. El servidor lo
-- impide y le dice a la app si ya está calificado, para quitar el botón.
do $do$
declare
  v_def text;
  v_new text;
begin
  v_def := pg_get_functiondef('public.marketplace_submit_review(uuid,integer,text,uuid)'::regprocedure);
  v_new := replace(v_def, '  insert into public.marketplace_reviews(',
    '  -- El pedido ya está bloqueado (for update): dos toques seguidos no pasan.' || E'\n' ||
    '  if exists(select 1 from public.marketplace_reviews r where r.order_id=p_order_id and r.user_id=v_uid) then' || E'\n' ||
    '    raise exception ''Ya calificaste este pedido.'';' || E'\n' ||
    '  end if;' || E'\n\n' || '  insert into public.marketplace_reviews(');
  if v_new = v_def then raise exception 'marketplace_submit_review cambió'; end if;
  v_def := v_new;
  v_new := regexp_replace(v_def, '(and customer_id=v_uid\s+and status=''delivered'')', E'\\1\n  for update');
  if v_new = v_def then raise exception 'marketplace_submit_review: pedido'; end if;
  execute v_new;

  v_def := pg_get_functiondef('public.marketplace_order_detail(uuid)'::regprocedure);
  v_new := replace(v_def, '''order'',v_order_json,',
    '''order'',v_order_json,' || E'\n    ' ||
    '''reviewed'',exists(select 1 from public.marketplace_reviews r where r.order_id=p_order_id and r.user_id=v_uid),');
  if v_new = v_def then raise exception 'marketplace_order_detail cambió'; end if;
  execute v_new;

  v_def := pg_get_functiondef('public.marketplace_my_orders_v2(text,integer)'::regprocedure);
  v_new := replace(v_def, 'm.name merchant_name,',
    'exists(select 1 from public.marketplace_reviews r where r.order_id=o.id and r.user_id=v_uid) reviewed,' || E'\n      ' ||
    'm.name merchant_name,');
  if v_new = v_def then raise exception 'marketplace_my_orders_v2 cambió'; end if;
  execute v_new;
end;
$do$;
