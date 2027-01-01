-- Quien entra sin dar la ubicación elige su punto en el mapa: la app lo abre en la última ciudad
-- de la cuenta. Solo agrega el centro de la ciudad a la respuesta.
do $do$
declare v text; n text;
begin
  v := pg_get_functiondef('public.current_operating_context()'::regprocedure);
  if v like '%center_latitude%' then return; end if;
  n := replace(v, '''currency_code'',v_zone.currency_code',
    '''currency_code'',v_zone.currency_code,' || chr(10) ||
    '    ''center_latitude'',v_zone.center_latitude,' || chr(10) ||
    '    ''center_longitude'',v_zone.center_longitude');
  if n = v then raise exception 'current_operating_context no es la esperada'; end if;
  execute n;
end
$do$;
