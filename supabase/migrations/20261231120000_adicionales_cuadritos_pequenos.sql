-- Adicionales por zona: cuadritos pequeños (R=50 m, cerca de una cuadra) en vez de 150 m,
-- para dibujar zonas que sigan las calles sin tapar la ciudad.
--
-- La clave de cada cuadrito («q,r») depende del tamaño, así que solo se cambia si no hay
-- zonas de Producción guardadas. Las de Prueba eran de ejemplo y se vuelven a dibujar.

do $$
begin
  if exists (select 1 from public.driver_zone_extra_slots where channel = 'production') then
    raise exception 'Hay adicionales guardados en Producción: hay que convertir sus cuadritos';
  end if;
end $$;

delete from public.driver_zone_extra_settings where channel = 'preview';
delete from public.driver_zone_extra_slots where channel = 'preview';

-- Único lugar donde se fija el tamaño; app y panel lo reciben del servidor.
create or replace function public.driver_zone_extra_radius_v1()
returns double precision
language sql
immutable
set search_path to ''
as $function$ select 50::double precision $function$;

revoke all on function public.driver_zone_extra_radius_v1() from public, anon, authenticated;

do $$
declare
  f regprocedure; v_def text; v_new text;
begin
  foreach f in array array[
    'public.driver_zone_extra_cell_v1(double precision,double precision,double precision,double precision)'::regprocedure,
    'public.my_driver_zone_extras_v1(text)'::regprocedure,
    'public.admin_zone_extras_get_v1(uuid,text)'::regprocedure
  ] loop
    v_def := pg_get_functiondef(f);
    v_new := regexp_replace(
      replace(v_def, 'r_m constant double precision := 150;',
        'r_m constant double precision := public.driver_zone_extra_radius_v1();'),
      '''radius'',\s*150', '''radius'', public.driver_zone_extra_radius_v1()');
    if v_new = v_def then raise exception 'No se encontró el tamaño en %', f; end if;
    execute v_new;
  end loop;
end $$;
