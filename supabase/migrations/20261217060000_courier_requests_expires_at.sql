-- «Mis solicitudes» muestra un temporizador mientras se busca repartidor: la lista
-- necesita la hora en que la solicitud se cancela sola (ride_requests.expires_at).
do $$
declare
  v_oid oid := 'public.marketplace_merchant_courier_requests(uuid,text)'::regprocedure;
  v_def text; v_new text;
begin
  v_def := pg_get_functiondef(v_oid);
  v_new := replace(v_def, $a$'status', r.status,$a$, $b$'status', r.status, 'expires_at', r.expires_at,$b$);
  if v_new = v_def then raise exception 'No se pudo parchear marketplace_merchant_courier_requests'; end if;
  execute v_new;
end $$;
