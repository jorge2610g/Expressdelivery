-- El día, la semana y el mes empiezan a la medianoche de la ciudad, no a las 00:00 UTC
-- (20:00 en Trinidad) ni con la hora de Bolivia en Iquique.
create or replace function public.zone_period_start_v1(p_zone_id uuid, p_unit text, p_at timestamptz default now(), p_next integer default 0)
returns timestamptz language sql stable security definer set search_path to 'public' as $f$
  select (date_trunc(p_unit, p_at at time zone tz) + p_next * ('1 ' || p_unit)::interval) at time zone tz
  from (select coalesce((select z.timezone from public.service_zones z where z.id = p_zone_id), 'America/La_Paz') tz) q
$f$;
revoke all on function public.zone_period_start_v1(uuid, text, timestamptz, integer) from public, anon, authenticated;
grant execute on function public.zone_period_start_v1(uuid, text, timestamptz, integer) to service_role;

do $patch$
declare r record; d text; n integer;
begin
  for r in select * from (values
    ('admin_dashboard_state_v2', $a$date_trunc('day', now() at time zone 'America/La_Paz') at time zone 'America/La_Paz'$a$, $b$public.zone_period_start_v1(v_zone,'day')$b$, 1),
    ('admin_services_list_v1', $a$date_trunc('day', now())$a$, $b$public.zone_period_start_v1(v_zone,'day')$b$, 1),
    ('benefit_challenge_cycle_start', $a$date_trunc('day',p_at)$a$, $b$public.zone_period_start_v1(v_program.zone_id,'day',p_at)$b$, 1),
    ('benefit_challenge_cycle_start', $a$date_trunc('week',p_at)$a$, $b$public.zone_period_start_v1(v_program.zone_id,'week',p_at)$b$, 3),
    ('benefit_challenge_cycle_start', $a$date_trunc('month',p_at)$a$, $b$public.zone_period_start_v1(v_program.zone_id,'month',p_at)$b$, 1),
    ('my_benefits_overview', $a$date_trunc('day',now())+interval '1 day'$a$, $b$public.zone_period_start_v1(p.zone_id,'day',now(),1)$b$, 1),
    ('my_benefits_overview', $a$date_trunc('week',now())+interval '1 week'$a$, $b$public.zone_period_start_v1(p.zone_id,'week',now(),1)$b$, 1),
    ('my_benefits_overview', $a$date_trunc('month',now())+interval '1 month'$a$, $b$public.zone_period_start_v1(p.zone_id,'month',now(),1)$b$, 1),
    ('admin_driver_challenge_progress_v1', $a$date_trunc('day', now()) + interval '1 day'$a$, $b$public.zone_period_start_v1(v_prog.zone_id,'day',now(),1)$b$, 1),
    ('admin_driver_challenge_progress_v1', $a$date_trunc('week', now()) + interval '1 week'$a$, $b$public.zone_period_start_v1(v_prog.zone_id,'week',now(),1)$b$, 1),
    ('admin_driver_challenge_progress_v1', $a$date_trunc('month', now()) + interval '1 month'$a$, $b$public.zone_period_start_v1(v_prog.zone_id,'month',now(),1)$b$, 1),
    ('settle_trip_benefits_for_payment', $a$date_trunc('day',now())+interval '2 days'$a$, $b$public.zone_period_start_v1(v_program.zone_id,'day',now(),2)$b$, 1),
    ('settle_trip_benefits_for_payment', $a$date_trunc('day',now())+interval '1 day'$a$, $b$public.zone_period_start_v1(v_program.zone_id,'day',now(),1)$b$, 3),
    ('settle_trip_benefits_for_payment', $a$date_trunc('week',now())+interval '1 week'$a$, $b$public.zone_period_start_v1(v_program.zone_id,'week',now(),1)$b$, 1),
    ('settle_trip_benefits_for_payment', $a$date_trunc('month',now())+interval '1 month'$a$, $b$public.zone_period_start_v1(v_program.zone_id,'month',now(),1)$b$, 1),
    ('settle_trip_benefits_for_payment', $a$date_trunc('day',now())$a$, $b$public.zone_period_start_v1(v_program.zone_id,'day')$b$, 2),
    ('settle_trip_benefits_for_payment', $a$date_trunc('week',now())$a$, $b$public.zone_period_start_v1(v_program.zone_id,'week')$b$, 3),
    ('settle_trip_benefits_for_payment', $a$date_trunc('month',now())$a$, $b$public.zone_period_start_v1(v_program.zone_id,'month')$b$, 1)
  ) v(fn, old, new, times) loop
    select pg_get_functiondef(p.oid) into strict d from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = r.fn;
    n := (length(d) - length(replace(d, r.old, ''))) / length(r.old);
    if n <> r.times then raise exception '% : se esperaban % y hay % de %', r.fn, r.times, n, r.old; end if;
    execute replace(d, r.old, r.new);
  end loop;
end $patch$;
