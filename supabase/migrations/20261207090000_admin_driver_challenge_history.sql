-- Historial de un reto de conductores (solo lectura, para el panel).
-- Por cada semana/ciclo en que hubo inscritos o premios: cuántos se inscribieron, cuántos hicieron viajes,
-- cuántos completaron, cuánto se pagó y el detalle por conductor. Usa la misma regla de conteo que el progreso:
-- viajes completados y pagados desde la inscripción, en la zona del reto, sin envíos.
create or replace function public.admin_driver_challenge_history_v1(p_program_id uuid, p_channel text)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare
  v_context jsonb;
  v_prog public.benefit_programs%rowtype;
  v_goal integer;
  v_service text;
  v_period text;
begin
  if auth.uid() is null or not public.is_admin()
    or p_channel not in ('preview', 'production')
    or not public.admin_environment_allowed(p_channel) then
    raise exception 'Acceso a beneficios no autorizado';
  end if;
  v_context := public.admin_access_context();
  if coalesce(v_context->>'role', '') not in ('super_admin', 'zone_monitor') then
    raise exception 'El módulo de beneficios requiere rol administrativo central';
  end if;
  select * into v_prog from public.benefit_programs
    where id = p_program_id and channel = p_channel and program_type = 'driver_challenge';
  if not found then
    raise exception 'Reto no encontrado';
  end if;
  if v_context->>'zone_id' is not null
    and (v_context->>'zone_id')::uuid <> v_prog.zone_id then
    raise exception 'Zona administrativa no autorizada';
  end if;

  v_goal := coalesce(nullif(v_prog.config->>'trip_goal', '')::integer,
                     nullif(v_prog.config->>'trip_threshold', '')::integer, 0);
  v_service := coalesce(v_prog.config->>'service_type', 'all');
  v_period := coalesce(v_prog.config->>'period', 'weekly');

  return jsonb_build_object(
    'goal', v_goal,
    'period', v_period,
    'reward', nullif(v_prog.config->>'value', '')::numeric,
    'reward_type', coalesce(v_prog.config->>'reward_type', 'wallet'),
    'cycles', coalesce((
      select jsonb_agg(c.cycle order by c.cs desc)
      from (
        select cs.cs,
          jsonb_build_object(
            'cycle_start', cs.cs,
            'cycle_end', cs.ce,
            'enrolled', (select count(*) from public.benefit_driver_challenge_enrollments e
                          where e.program_id = v_prog.id and e.cycle_start = cs.cs),
            'with_trips', (select count(*) from jsonb_array_elements(d.rows) r where (r->>'counted')::integer > 0),
            'completed', (select count(*) from jsonb_array_elements(d.rows) r where (r->>'completed')::boolean),
            'paid_total', (select coalesce(sum(a.amount), 0) from public.benefit_driver_challenge_awards a
                            where a.program_id = v_prog.id and a.cycle_start = cs.cs),
            'free_trips_total', (select coalesce(sum(a.commission_free_trips), 0) from public.benefit_driver_challenge_awards a
                                  where a.program_id = v_prog.id and a.cycle_start = cs.cs),
            'drivers', d.rows
          ) as cycle
        from (
          select x.cs,
            least(
              case v_period
                when 'daily' then date_trunc('day', x.cs) + interval '1 day'
                when 'monthly' then date_trunc('month', x.cs) + interval '1 month'
                when 'weekly' then date_trunc('week', x.cs) + interval '1 week'
                else coalesce(v_prog.ends_at, x.cs + interval '1 month') end,
              coalesce(v_prog.ends_at, 'infinity'::timestamptz)) as ce
          from (
            select e.cycle_start as cs from public.benefit_driver_challenge_enrollments e where e.program_id = v_prog.id
            union
            select a.cycle_start from public.benefit_driver_challenge_awards a where a.program_id = v_prog.id
          ) x
        ) cs
        cross join lateral (
          select coalesce(jsonb_agg(to_jsonb(y) order by y.counted desc, y.name), '[]'::jsonb) as rows
          from (
            select e.user_id,
              coalesce(nullif(trim(u.full_name), ''), 'Conductor') as name,
              u.phone as phone,
              e.enrolled_at,
              (select count(*)::integer
                 from public.trips t join public.ride_requests r on r.id = t.ride_request_id
                where t.driver_id = e.user_id and t.channel = p_channel
                  and t.status = 'completed' and t.payment_status = 'paid'
                  and t.completed_at >= greatest(cs.cs, e.enrolled_at) and t.completed_at < cs.ce
                  and (r.zone_id = v_prog.zone_id or v_prog.config->>'zone_scope' = 'all')
                  and r.service_mode <> 'parcel'
                  and (v_service in ('all', r.category)
                       or (v_service = 'moto' and r.category in ('motorcycle', 'moto')))) as counted,
              (select count(*)::integer
                 from public.trips t join public.ride_requests r on r.id = t.ride_request_id
                where t.driver_id = e.user_id and t.channel = p_channel
                  and t.status = 'completed' and t.payment_status = 'paid'
                  and t.completed_at >= cs.cs and t.completed_at < cs.ce
                  and (r.zone_id = v_prog.zone_id or v_prog.config->>'zone_scope' = 'all')
                  and r.service_mode <> 'parcel') as in_cycle,
              exists (select 1 from public.benefit_driver_challenge_awards a
                       where a.program_id = v_prog.id and a.user_id = e.user_id and a.cycle_start = cs.cs) as completed,
              (select a.amount from public.benefit_driver_challenge_awards a
                where a.program_id = v_prog.id and a.user_id = e.user_id and a.cycle_start = cs.cs limit 1) as prize_amount,
              (select a.commission_free_trips from public.benefit_driver_challenge_awards a
                where a.program_id = v_prog.id and a.user_id = e.user_id and a.cycle_start = cs.cs limit 1) as prize_free_trips
            from public.benefit_driver_challenge_enrollments e
            join public.users u on u.id = e.user_id
            where e.program_id = v_prog.id and e.cycle_start = cs.cs
          ) y
        ) d
      ) c
    ), '[]'::jsonb)
  );
end $function$;

revoke all on function public.admin_driver_challenge_history_v1(uuid, text) from public, anon;
grant execute on function public.admin_driver_challenge_history_v1(uuid, text) to authenticated;
