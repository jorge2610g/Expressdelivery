\set iq '''00000000-0000-0000-0000-0000000000b1'''
\set tr '''00000000-0000-0000-0000-0000000000a1'''
\set ar '''00000000-0000-0000-0000-0000000000b2'''
\o /dev/null
-- 1. Recién aplicada, todos ven exactamente lo de hoy.
do $$ declare n int; begin
  foreach n in array array[11,12,13,14,15] loop
    perform soy(n); perform igual('sin enlaces propios, la cuenta ' || n || ' ve lo de hoy', app_social_links_public_v1(), (select j from lo_de_hoy));
  end loop;
  perform soy(null); perform igual('sin sesión se ve lo de hoy', app_social_links_public_v1(), (select j from lo_de_hoy));
end $$;

-- 2. El administrador carga Chile, Iquique y oculta uno.
select soy(1);
select admin_app_social_links_save_v1('passenger','instagram','https://chile/ig','cl');
select admin_app_social_links_save_v1('passenger','tiktok','https://chile/tt','CL');
select admin_app_social_links_save_v1('passenger','tiktok',' https://iquique/tt ', null, :iq);
select admin_app_social_links_save_v1('passenger','facebook','', null, :iq);
select admin_app_social_links_save_v1('driver','tiktok','https://trinidad/tt', null, :tr);

select soy(12);
select igual('Iquique: lo suyo, luego lo de Chile, y Facebook oculto', app_social_links_public_v1()->'passenger',
  '{"tiktok":"https://iquique/tt","instagram":"https://chile/ig"}'::jsonb);
select soy(13);
select igual('Arica: lo de Chile y, si falta, lo general', app_social_links_public_v1()->'passenger',
  '{"tiktok":"https://chile/tt","instagram":"https://chile/ig","facebook":"https://general/passenger/facebook"}'::jsonb);
select soy(11);
select igual('Trinidad pasajero no cambia', app_social_links_public_v1()->'passenger', (select j->'passenger' from lo_de_hoy));
select igual('Trinidad conductor: el suyo', app_social_links_public_v1()->'driver'->>'tiktok', 'https://trinidad/tt'::text);
select soy(14);
select igual('fuera de cobertura: lo general', app_social_links_public_v1(), (select j from lo_de_hoy));
select soy(15);
select igual('conductor de Trinidad en Iquique, menú de conductor', app_social_links_public_v1()->'driver'->>'tiktok', 'https://trinidad/tt'::text);
select igual('conductor de Trinidad en Iquique, menú de pasajero', app_social_links_public_v1()->'passenger'->>'tiktok', 'https://iquique/tt'::text);

-- 3. El panel publicado hoy sigue igual: seis filas generales, y guarda lo general con tres datos.
select soy(1);
select igual('panel anterior: seis filas', jsonb_array_length(admin_app_social_links_list_v1()), 6);
select igual('panel anterior: solo generales', (select bool_and(e->>'url' like 'https://general/%') from jsonb_array_elements(admin_app_social_links_list_v1()) e), true);
select admin_app_social_links_save_v1(p_audience => 'driver', p_network => 'facebook', p_url => 'https://general/nuevo');
select igual('panel anterior guarda lo general', (select url from app_social_links where audience='driver' and network='facebook' and country_code is null and zone_id is null), 'https://general/nuevo'::text);
select igual('sin duplicar filas', (select count(*)::int from app_social_links where audience='driver' and network='facebook'), 1);

-- 4. Panel nuevo.
select igual('tres niveles de Iquique', (select jsonb_object_agg(level, n) from (
  select e->>'level' as level, count(*) n from jsonb_array_elements(admin_app_social_links_scope_v1(:iq)->'links') e group by 1) x),
  '{"zone":2,"country":2,"general":6}'::jsonb);
select igual('nombre de la ciudad y del país', admin_app_social_links_scope_v1(:iq) - 'links',
  jsonb_build_object('zone_id', :iq, 'zone_name','Iquique','country_code','CL','country_name','Chile'));
select igual('sin ciudad, solo generales', jsonb_array_length(admin_app_social_links_scope_v1()->'links'), 6);
select admin_app_social_links_save_v1('passenger','facebook', null, null, :iq);
select admin_app_social_links_save_v1('passenger','tiktok', null, null, :iq);
select soy(12);
select igual('al quitar lo de Iquique vuelve a lo de arriba', app_social_links_public_v1()->'passenger',
  '{"tiktok":"https://chile/tt","instagram":"https://chile/ig","facebook":"https://general/passenger/facebook"}'::jsonb);
select igual('queda registrado', (select count(*)::int from registro where accion = 'save_social_link' and detalle->>'inherits' = 'true'), 2);

-- 5. Seguridad y errores.
select soy(1);
select falla('país y ciudad a la vez', $$select admin_app_social_links_save_v1('driver','tiktok','https://x','CL','00000000-0000-0000-0000-0000000000b1')$$, 'no los dos');
select falla('ciudad inexistente', $$select admin_app_social_links_save_v1('driver','tiktok','https://x',null,'00000000-0000-0000-0000-0000000000ff')$$, 'ciudad no existe');
select falla('país inexistente', $$select admin_app_social_links_save_v1('driver','tiktok','https://x','AR')$$, 'país no existe');
select falla('sin https', $$select admin_app_social_links_save_v1('driver','tiktok','http://x','CL')$$, 'https://');
select soy(2);
select falla('un operador no guarda', $$select admin_app_social_links_save_v1('driver','tiktok','https://x',null,'00000000-0000-0000-0000-0000000000a1')$$, 'permiso');
select igual('un operador lee solo su ciudad', admin_app_social_links_scope_v1(:iq)->>'zone_name', 'Trinidad'::text);
select soy(12);
select falla('un pasajero no lee el panel', $$select admin_app_social_links_scope_v1()$$, 'No autorizado');
set role anon;
select falla('sin sesión no se entra a la lectura del panel', $$select public.admin_app_social_links_scope_v1()$$, 'permission denied');
select falla('sin sesión no se guarda', $$select public.admin_app_social_links_save_v1('driver','tiktok','https://x')$$, 'permission denied');
select falla('sin sesión no se escribe la tabla', $$delete from public.app_social_links$$, 'permission denied');
select igual('sin sesión sí se leen los de la app', (select public.app_social_links_public_v1()->'driver'->>'facebook'), 'https://general/nuevo'::text);
reset role;
