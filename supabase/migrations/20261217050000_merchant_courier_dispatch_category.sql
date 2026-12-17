-- «Solicitar repartidor» creaba siempre el envío con la categoría 'economy'. En zonas donde
-- 'economy' está apagado (Iquique: solo queda 'motorcycle'), el despacho no encontraba ningún
-- conductor y la solicitud se quedaba buscando sin avisar a nadie. Ahora usa 'economy' si está
-- visible para conductores en la zona del local y, si no, 'motorcycle' (como los Envíos normales).
do $$
declare
  v_oid oid := 'public.marketplace_merchant_request_courier(uuid,text,text,text,text,numeric,numeric,numeric,numeric,text,numeric,text,numeric,integer,text,text)'::regprocedure;
  v_def text; v_new text;
begin
  v_def := pg_get_functiondef(v_oid);
  v_new := replace(v_def, $a$auth.uid(), p_channel, 'economy', 'parcel', 'moto',$a$,
    $b$auth.uid(), p_channel,
    (case when exists (select 1 from public.zone_service_catalog zs
        where zs.zone_id = public.service_zone_id_for_point(m.latitude, m.longitude)
          and zs.service_key = 'economy' and zs.enabled and zs.driver_visible)
      then 'economy' else 'motorcycle' end),
    'parcel', 'moto',$b$);
  if v_new = v_def then
    if position($m$zs.service_key = 'economy'$m$ in v_def) > 0 then return; end if; -- ya aplicada
    raise exception 'No se pudo parchear la función: el texto esperado cambió';
  end if;
  execute v_new;
end $$;
