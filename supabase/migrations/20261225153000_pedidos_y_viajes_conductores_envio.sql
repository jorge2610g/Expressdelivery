-- La lista para asignar un envío solo muestra a quien puede llevarlo por su vehículo.
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.admin_service_drivers_v1(text,uuid)'::regprocedure);
  if position('parcel_driver_can_carry' in d) > 0 then return; end if;
  n := replace(d, '    order by 6, 5 nulls last limit 60', '      and (l.kind <> ''ride'' or v_key is null or public.parcel_driver_can_carry(p.id, l.id))
    order by 6, 5 nulls last limit 60');
  if n = d then raise exception 'admin_service_drivers_v1 cambió'; end if;
  execute n;
end $$;
