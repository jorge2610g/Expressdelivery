-- Progreso de los conductores en un reto (solo lectura, para el panel).
-- Replica la regla de settle_trip_benefits_for_payment: cuentan los viajes
-- completados y pagados del conductor desde que se inscribe en el ciclo
-- actual, en la zona del reto (o todas si zone_scope = 'all'), sin envios.
create or replace function public.admin_driver_challenge_progress_v1(
  p_program_id uuid,
  p_channel text
)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_context jsonb;
  v_prog public.benefit_programs%rowtype;
  v_goal integer;
  v_cs timestamptz;
  v_ce timestamptz;
  v_service text;
begin
  if auth.uid() is null or not public.is_admin()
    or p_channel not in ('preview','production')
    or not public.admin_environment_allowed(p_channel) then
    raise exception 'Acceso a beneficios no autorizado';
  end if;
  v_context := public.admin_access_context();
  if coalesce(v_context->>'role','') not in ('super_admin','zone_monitor') then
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

  v_goal := coalesce(nullif(v_prog.config->>'trip_goal','')::integer,
                     nullif(v_prog.config->>'trip_threshold','')::integer, 0);
  v_service := coalesce(v_prog.config->>'service_type', 'all');
  v_cs := public.benefit_challenge_cycle_start(v_prog.id, now());
  v_ce := least(
    case coalesce(v_prog.config->>'period','weekly')
      when 'daily' then date_trunc('day', now()) + interval '1 day'
      when 'monthly' then date_trunc('month', now()) + interval '1 month'
      when 'weekly' then date_trunc('week', now()) + interval '1 week'
      else coalesce(v_prog.ends_at, v_cs + interval '1 month') end,
    coalesce(v_prog.ends_at, 'infinity'::timestamptz));

  return jsonb_build_object(
    'goal', v_goal,
    'reward', nullif(v_prog.config->>'value','')::numeric,
    'reward_type', coalesce(v_prog.config->>'reward_type','wallet'),
    'service_type', v_service,
    'period', coalesce(v_prog.config->>'period','weekly'),
    'cycle_start', v_cs,
    'cycle_end', v_ce,
    'rows', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.counted desc, x.in_cycle desc, x.name)
      from (
        select d.id as user_id,
               coalesce(nullif(trim(u.full_name),''), 'Conductor') as name,
               u.phone as phone,
               (e.enrolled_at is not null) as enrolled,
               e.enrolled_at,
               case when e.enrolled_at is null then 0 else (
                 select count(*)::integer
                 from public.trips t join public.ride_requests r on r.id = t.ride_request_id
                 where t.driver_id = d.id and t.channel = p_channel
                   and t.status = 'completed' and t.payment_status = 'paid'
                   and t.completed_at >= greatest(v_cs, e.enrolled_at) and t.completed_at < v_ce
                   and (r.zone_id = v_prog.zone_id or v_prog.config->>'zone_scope' = 'all')
                   and r.service_mode <> 'parcel'
                   and (v_service in ('all', r.category)
                        or (v_service = 'moto' and r.category in ('motorcycle','moto')))
               ) end as counted,
               (
                 select count(*)::integer
                 from public.trips t join public.ride_requests r on r.id = t.ride_request_id
                 where t.driver_id = d.id and t.channel = p_channel
                   and t.status = 'completed' and t.payment_status = 'paid'
                   and t.completed_at >= v_cs and t.completed_at < v_ce
                   and (r.zone_id = v_prog.zone_id or v_prog.config->>'zone_scope' = 'all')
                   and r.service_mode <> 'parcel'
               ) as in_cycle,
               (select max(t.completed_at)
                  from public.trips t
                 where t.driver_id = d.id and t.channel = p_channel
                   and t.status = 'completed' and t.completed_at >= v_cs) as last_trip_at,
               exists (select 1 from public.benefit_driver_challenge_awards a
                        where a.program_id = v_prog.id and a.user_id = d.id
                          and a.cycle_start = v_cs) as completed
        from public.driver_profiles d
        join public.users u on u.id = d.id
        join public.account_runtime_bindings rb on rb.user_id = d.id and rb.environment = p_channel
        left join public.benefit_driver_challenge_enrollments e
          on e.program_id = v_prog.id and e.user_id = d.id and e.cycle_start = v_cs
        where d.approval_status = 'approved'
          and (d.zone_id = v_prog.zone_id or v_prog.config->>'zone_scope' = 'all')
      ) x
    ), '[]'::jsonb)
  );
end $function$;

revoke all on function public.admin_driver_challenge_progress_v1(uuid, text) from public, anon;
grant execute on function public.admin_driver_challenge_progress_v1(uuid, text) to authenticated;
