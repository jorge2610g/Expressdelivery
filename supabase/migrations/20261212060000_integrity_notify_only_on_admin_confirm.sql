-- Viajes sospechosos: ya no se avisa ni sanciona al conductor al detectar la irregularidad.
-- El aviso/sanción y la notificación se aplican solo cuando un administrador confirma.

create or replace function public.driver_integrity_apply(p_trip_id uuid)
 returns text
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  f public.trip_integrity_flags%rowtype;
  s public.driver_integrity_state%rowtype;
  v_action text := 'none'; v_number smallint; v_name text; v_until timestamptz;
  v_reasons text; v_admin uuid;
begin
  select * into f from public.trip_integrity_flags where trip_id = p_trip_id for update;
  if f.id is null or f.action_taken is not null then return f.action_taken; end if;
  -- Solo se aplica cuando un administrador confirmó la irregularidad; no toca
  -- action_taken para que se aplique al confirmar.
  if f.review_status is distinct from 'confirmed' then return null; end if;
  if f.channel <> 'production' then
    update public.trip_integrity_flags set action_taken = 'none' where id = f.id;
    return 'none';
  end if;

  insert into public.driver_integrity_state(driver_id) values (f.driver_id)
    on conflict (driver_id) do nothing;
  select * into s from public.driver_integrity_state where driver_id = f.driver_id for update;
  v_reasons := public.trip_integrity_reasons_text(f.reasons);

  if s.suspended_until is not null and s.suspended_until > now() then
    v_action := 'none';
  elsif s.cycle in (1, 2) and s.warnings_in_cycle < 3 then
    v_action := 'warning';
    v_number := s.warnings_in_cycle + 1;
    update public.driver_integrity_state
       set warnings_in_cycle = v_number, updated_at = now() where driver_id = s.driver_id;
    perform public.driver_integrity_notify(f.driver_id,
      'Aviso ' || v_number || ' de 3 · irregularidad en tu viaje',
      'Detectamos una irregularidad en uno de tus viajes (' || v_reasons || '). ' ||
      case when v_number >= 3
        then 'Este es tu último aviso: si ocurre otra irregularidad, ' ||
             case when s.cycle = 1 then 'tu cuenta será suspendida por un día.'
                  else 'tu cuenta pasará a revisión del administrador.' end
        else 'Si se repite, tu cuenta puede ser sancionada.' end,
      'trip_integrity_warning', f.trip_id);
  elsif s.cycle = 1 then
    v_action := 'suspension';
    v_until := now() + interval '1 day';
    v_number := s.suspension_count + 1;
    update public.driver_integrity_state
       set cycle = 2, warnings_in_cycle = 0, suspended_until = v_until,
           suspension_count = suspension_count + 1, updated_at = now()
     where driver_id = s.driver_id;
    update public.driver_profiles dp set online_status = 'offline', updated_at = now()
     where dp.id = f.driver_id and dp.online_status = 'online'
       and not exists (select 1 from public.trips t where t.driver_id = dp.id
                        and t.status not in ('completed','cancelled'));
    perform public.driver_integrity_notify(f.driver_id,
      'Cuenta suspendida por un día',
      'Estás suspendido por un día por irregularidad en tu cuenta (' || v_reasons ||
      '). Podrás volver a conectarte pasado ese tiempo. Después tendrás 3 avisos más ' ||
      'antes de que un administrador revise tu cuenta.',
      'trip_integrity_suspension', f.trip_id);
  elsif s.cycle = 2 then
    v_action := 'escalation';
    update public.driver_integrity_state
       set cycle = 3, escalated_at = now(), updated_at = now() where driver_id = s.driver_id;
    perform public.driver_integrity_notify(f.driver_id,
      'Tu cuenta está en revisión',
      'Detectamos irregularidades repetidas en tus viajes. Un administrador de Express ' ||
      'revisará tu cuenta y te avisará la decisión.',
      'trip_integrity_review', f.trip_id);
    select coalesce(nullif(trim(full_name), ''), 'Un conductor') into v_name
      from public.users where id = f.driver_id;
    for v_admin in select au.user_id from public.admin_users au
                    where au.active and au.access_role = 'super_admin' loop
      perform public.driver_integrity_notify(v_admin,
        'Conductor para revisión por irregularidades',
        v_name || ' repitió irregularidades después de una suspensión. ' ||
        'Revísalo en Operaciones › Viajes sospechosos.',
        'trip_integrity_admin_alert', f.trip_id);
    end loop;
  end if;

  update public.trip_integrity_flags
     set action_taken = v_action, action_number = v_number where id = f.id;
  return v_action;
end
$function$;

create or replace function public.admin_trip_integrity_review(p_flag_id uuid, p_decision text, p_note text default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare f public.trip_integrity_flags%rowtype; v_context jsonb;
begin
  if auth.uid() is null or not public.is_admin() then
    raise exception 'Acceso a viajes sospechosos no autorizado';
  end if;
  if p_decision not in ('cleared','confirmed') then
    raise exception 'Decisión no válida';
  end if;
  select * into f from public.trip_integrity_flags where id = p_flag_id for update;
  if f.id is null then raise exception 'Viaje marcado no encontrado'; end if;
  if f.channel not in ('preview','production') or not public.admin_environment_allowed(f.channel) then
    raise exception 'Acceso a viajes sospechosos no autorizado';
  end if;
  v_context := public.admin_access_context();
  if v_context->>'zone_id' is not null and (v_context->>'zone_id')::uuid <> f.zone_id then
    raise exception 'Zona administrativa no autorizada';
  end if;
  if p_decision = 'cleared' and f.review_status <> 'cleared' then
    if f.action_taken = 'warning' then
      update public.driver_integrity_state
         set warnings_in_cycle = greatest(0, warnings_in_cycle - 1), updated_at = now()
       where driver_id = f.driver_id;
    elsif f.action_taken = 'suspension' then
      update public.driver_integrity_state
         set cycle = 1, warnings_in_cycle = 3, suspended_until = null,
             suspension_count = greatest(0, suspension_count - 1), updated_at = now()
       where driver_id = f.driver_id;
      perform public.driver_integrity_notify(f.driver_id, 'Suspensión levantada',
        'Revisamos tu viaje y no hubo irregularidad. Tu cuenta vuelve a estar activa.',
        'trip_integrity_cleared', f.trip_id);
    elsif f.action_taken = 'escalation' then
      update public.driver_integrity_state
         set cycle = 2, warnings_in_cycle = 3, escalated_at = null, updated_at = now()
       where driver_id = f.driver_id;
    end if;
  end if;
  if p_decision = 'confirmed' and f.review_status = 'cleared' then
    if f.action_taken in ('suspension', 'escalation') then
      raise exception 'Esta irregularidad había generado una suspensión o un escalamiento que se levantó. Para volver a aplicarlo usa las acciones del conductor.';
    elsif f.action_taken = 'warning' then
      update public.driver_integrity_state
         set warnings_in_cycle = least(3, warnings_in_cycle + 1), updated_at = now()
       where driver_id = f.driver_id;
    end if;
  end if;
  update public.trip_integrity_flags
     set review_status = p_decision, reviewed_by = auth.uid(), reviewed_at = now(),
         review_note = nullif(trim(coalesce(p_note, '')), '')
   where id = f.id;
  -- Al confirmar recién se aplica el aviso o sanción y se notifica al conductor.
  if p_decision = 'confirmed' and f.action_taken is null then
    perform public.driver_integrity_apply(f.trip_id);
  end if;
  return jsonb_build_object('ok', true, 'review_status', p_decision,
    'action', (select action_taken from public.trip_integrity_flags where id = f.id));
end
$function$;

-- Función interna: solo se invoca desde admin_trip_integrity_review.
revoke all on function public.driver_integrity_apply(uuid) from public, anon, authenticated;

-- Marcas anteriores a este cambio que nunca aplicaron sanción (revisiones
-- retroactivas del campeonato): quedan sin sanción para que confirmarlas ahora
-- no avise al conductor por viajes antiguos. Solo las marcas nuevas siguen el
-- flujo «se avisa al confirmar».
update public.trip_integrity_flags
   set action_taken = 'none'
 where action_taken is null;
