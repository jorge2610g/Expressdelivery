-- Historial de retos: una sola semana por periodo y un solo renglón por conductor.
-- Si la fecha de inicio de un reto se cambió a mitad de semana, un conductor podía quedar inscrito en dos ciclos
-- de la misma semana y su avance se partía. Ahora las inscripciones de una misma semana (o día/mes según el
-- periodo del reto) se juntan: cuenta desde la PRIMERA inscripción del conductor hasta el cierre de esa semana.
-- Sigue siendo solo lectura. El cierre de la semana es la fecha de fin configurada del reto cuando cae dentro del día
-- siguiente al fin natural de la semana (por ejemplo, un reto que vence el domingo a las 23:00 hora Bolivia).
create or replace function public.admin_challenge_period_key_v1(p_period text, p_at timestamptz, p_start timestamptz)
 returns timestamptz
 language sql
 stable
 set search_path to 'public'
as $function$
  select case p_period
    when 'daily' then date_trunc('day', p_at)
    when 'monthly' then date_trunc('month', p_at)
    when 'weekly' then date_trunc('week', p_at)
    else coalesce(p_start, p_at) end
$function$;

revoke all on function public.admin_challenge_period_key_v1(text, timestamptz, timestamptz) from public, anon;
grant execute on function public.admin_challenge_period_key_v1(text, timestamptz, timestamptz) to authenticated;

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
    'starts_at', v_prog.starts_at,
    'ends_at', v_prog.ends_at,
    'state', v_prog.state,
    'cycles', coalesce((
      select jsonb_agg(c.cycle order by c.gs desc)
      from (
        select g.gs,
          jsonb_build_object(
            'cycle_start', g.gs,
            'cycle_end', g.ce,
            'enrolled', jsonb_array_length(d.rows),
            'with_trips', (select count(*) from jsonb_array_elements(d.rows) r where (r->>'counted')::integer > 0),
            'completed', (select count(*) from jsonb_array_elements(d.rows) r where (r->>'completed')::boolean),
            'paid_total', (select coalesce(sum(a.amount), 0) from public.benefit_driver_challenge_awards a
                            where a.program_id = v_prog.id
                              and public.admin_challenge_period_key_v1(v_period, a.cycle_start, v_prog.starts_at) = g.k),
            'free_trips_total', (select coalesce(sum(a.commission_free_trips), 0) from public.benefit_driver_challenge_awards a
                                  where a.program_id = v_prog.id
                                    and public.admin_challenge_period_key_v1(v_period, a.cycle_start, v_prog.starts_at) = g.k),
            'drivers', d.rows
          ) as cycle
        from (
          select q.k, q.gs,
            case when v_prog.ends_at is null then q.ne
                 when v_prog.ends_at > q.ne and v_prog.ends_at <= q.ne + interval '1 day' then v_prog.ends_at
                 else least(q.ne, v_prog.ends_at) end as ce
          from (
            select k2.k, min(k2.cs) as gs,
              case v_period
                when 'daily' then k2.k + interval '1 day'
                when 'monthly' then k2.k + interval '1 month'
                when 'weekly' then k2.k + interval '1 week'
                else coalesce(v_prog.ends_at, min(k2.cs) + interval '1 month') end as ne
            from (
              select public.admin_challenge_period_key_v1(v_period, x.cs, v_prog.starts_at) as k, x.cs
              from (
                select e.cycle_start as cs from public.benefit_driver_challenge_enrollments e where e.program_id = v_prog.id
                union
                select a.cycle_start from public.benefit_driver_challenge_awards a where a.program_id = v_prog.id
              ) x
            ) k2
            group by k2.k
          ) q
        ) g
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
                  and t.completed_at >= greatest(g.gs, e.enrolled_at) and t.completed_at < g.ce
                  and (r.zone_id = v_prog.zone_id or v_prog.config->>'zone_scope' = 'all')
                  and r.service_mode <> 'parcel'
                  and (v_service in ('all', r.category)
                       or (v_service = 'moto' and r.category in ('motorcycle', 'moto')))) as counted,
              exists (select 1 from public.benefit_driver_challenge_awards a
                       where a.program_id = v_prog.id and a.user_id = e.user_id
                         and public.admin_challenge_period_key_v1(v_period, a.cycle_start, v_prog.starts_at) = g.k) as completed,
              (select a.amount from public.benefit_driver_challenge_awards a
                where a.program_id = v_prog.id and a.user_id = e.user_id
                  and public.admin_challenge_period_key_v1(v_period, a.cycle_start, v_prog.starts_at) = g.k limit 1) as prize_amount,
              (select a.commission_free_trips from public.benefit_driver_challenge_awards a
                where a.program_id = v_prog.id and a.user_id = e.user_id
                  and public.admin_challenge_period_key_v1(v_period, a.cycle_start, v_prog.starts_at) = g.k limit 1) as prize_free_trips
            from (
              select en.user_id, min(en.enrolled_at) as enrolled_at
              from public.benefit_driver_challenge_enrollments en
              where en.program_id = v_prog.id
                and public.admin_challenge_period_key_v1(v_period, en.cycle_start, v_prog.starts_at) = g.k
              group by en.user_id
            ) e
            join public.users u on u.id = e.user_id
          ) y
        ) d
      ) c
    ), '[]'::jsonb)
  );
end $function$;

revoke all on function public.admin_driver_challenge_history_v1(uuid, text) from public, anon;
grant execute on function public.admin_driver_challenge_history_v1(uuid, text) to authenticated;
