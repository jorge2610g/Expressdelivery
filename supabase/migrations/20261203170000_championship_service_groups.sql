-- Campeonato de conductores: el servicio puede ser un grupo.
--   'moto'               = Moto Express (motorcycle) + Moto Plus (motorcycle_comfort)
--   'motorcycle'         = solo Moto Express
--   'motorcycle_comfort' = solo Moto Plus
--   '*'                  = todos los servicios
-- El conteo ya es dinamico, asi que al cambiar el servicio los viajes pasados
-- del periodo cuentan de inmediato.

create or replace function public.championship_service_keys(p_key text)
returns text[]
language sql
immutable
set search_path to 'public'
as $$
  select case
    when p_key = '*' then null
    when p_key = 'moto' then array['motorcycle','motorcycle_comfort']
    else array[p_key]
  end
$$;

create or replace function public.championship_service_matches(p_champ_service text, p_category text)
returns boolean
language sql
immutable
set search_path to 'public'
as $$
  select p_champ_service is null
      or p_champ_service = '*'
      or p_category = any(public.championship_service_keys(p_champ_service))
$$;

create or replace function public.championship_services_overlap(p_a text, p_b text)
returns boolean
language sql
immutable
set search_path to 'public'
as $$
  select p_a = '*' or p_b = '*'
      or public.championship_service_keys(p_a) && public.championship_service_keys(p_b)
$$;

grant execute on function public.championship_service_keys(text) to authenticated;
grant execute on function public.championship_service_matches(text, text) to authenticated;
grant execute on function public.championship_services_overlap(text, text) to authenticated;

do $do$
declare
  v_def text;
  v_new text;
  r record;
begin
  for r in
    select * from (values
      ('admin_driver_championship_driver_trips', 'r.category = v_service',
         'public.championship_service_matches(v_service, r.category)'),
      ('admin_driver_championship_ranking', 'r.category = v_service',
         'public.championship_service_matches(v_service, r.category)'),
      ('championship_standings_v1', 'r.category = v_champ.service_key',
         'public.championship_service_matches(v_champ.service_key, r.category)'),
      ('championship_daily_pattern_v1', 'r.category=ch.service_key',
         'public.championship_service_matches(ch.service_key, r.category)'),
      ('championship_pair_audit_v1', 'r.category=ch.service_key',
         'public.championship_service_matches(ch.service_key, r.category)'),
      ('admin_driver_championship_save',
         $a$p_service_key not in ('*','economy','motorcycle','comfort','xl')$a$,
         $b$p_service_key not in ('*','economy','motorcycle','motorcycle_comfort','moto','comfort','xl')$b$),
      ('admin_driver_championship_save',
         'zs.service_key = p_service_key',
         $c$zs.service_key = case when p_service_key = 'moto' then 'motorcycle' else p_service_key end$c$),
      ('admin_driver_championship_save',
         '(c.service_key = ''*'' or p_service_key = ''*'' or c.service_key = p_service_key)',
         'public.championship_services_overlap(c.service_key, p_service_key)')
    ) as t(fname, old_txt, new_txt)
  loop
    select pg_get_functiondef(p.oid) into v_def
    from pg_proc p
    where p.pronamespace = 'public'::regnamespace and p.proname = r.fname;
    if v_def is null then raise exception 'Funcion % no encontrada', r.fname; end if;
    if position(r.old_txt in v_def) = 0 then
      raise exception 'Texto no encontrado en %: %', r.fname, r.old_txt;
    end if;
    v_new := replace(v_def, r.old_txt, r.new_txt);
    execute v_new;
  end loop;
end
$do$;
