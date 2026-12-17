-- En la oferta al conductor, un pedido de «Solicitar repartidor» mostraba el nombre y la foto
-- de la cuenta que lo pidió. Ahora muestra el nombre y la foto del local, sin calificación ni
-- marca de pasajero verificado (el local no es un pasajero).
do $$
declare
  v_oid oid := 'public.available_ride_requests_for_driver_v4(text)'::regprocedure;
  v_def text; v_new text;
begin
  v_def := pg_get_functiondef(v_oid);
  v_new := v_def;
  v_new := replace(v_new, $a$'passenger_first_name', pu.first_name,$a$,
    $b$'passenger_first_name', coalesce(mc.name, pu.first_name),$b$);
  v_new := replace(v_new, $a$'passenger_avatar_url', pu.avatar_url,$a$,
    $b$'passenger_avatar_url', case when mc.name is not null then mc.image_url else pu.avatar_url end,$b$);
  v_new := replace(v_new, $a$'passenger_rating', pr.rating,$a$,
    $b$'passenger_rating', case when mc.name is not null then null else pr.rating end,$b$);
  v_new := replace(v_new, $a$'passenger_rating_count', coalesce(pr.rating_count, 0),$a$,
    $b$'passenger_rating_count', case when mc.name is not null then 0 else coalesce(pr.rating_count, 0) end,$b$);
  v_new := replace(v_new, $a$'passenger_verified', coalesce(pv.verified, false),$a$,
    $b$'passenger_verified', (mc.name is null and coalesce(pv.verified, false)),$b$);
  v_new := replace(v_new, $a$case when coalesce(pv.verified, false) then pu.profile_photo_path else null end$a$,
    $b$case when mc.name is null and coalesce(pv.verified, false) then pu.profile_photo_path else null end$b$);
  v_new := replace(v_new, $a$) pv on true;$a$,
    $b$) pv on true
  left join lateral (
    select m.name, nullif(btrim(coalesce(m.image_url, '')), '') as image_url
    from public.marketplace_courier_requests cr
    join public.marketplace_merchants m on m.id = cr.merchant_id
    where cr.ride_request_id = nullif(data.e->>'id', '')::uuid
    limit 1
  ) mc on true;$b$);
  if v_new = v_def then return; end if; -- ya aplicada
  if position('mc on true' in v_new) = 0 then
    raise exception 'No se pudo parchear available_ride_requests_for_driver_v4';
  end if;
  execute v_new;
end $$;
