-- Lo que faltaba del panel para el operador de zona, solo de su ciudad y en Producción:
-- Reportes, Demanda (ver), despacho manual, viajes sospechosos, tutoriales, redes sociales y
-- prioridad de conductores (ver). El administrador principal pasa igual que antes.
-- Siguen siendo solo del principal: los ajustes de la demanda y de la prioridad (son de toda la
-- app), las redes generales y por país, el QR de descarga, las cifras de todas las ciudades,
-- escribir la tarifa de un viaje con precio propuesto por el conductor, las reglas de viajes e
-- interruptores, zonas de riesgo (no guardan ciudad), operadores, versiones, ajustes generales,
-- pagos, asesores, pruebas y registro de actividad.

insert into public.admin_permission_catalog(key, module_key, group_label, label, sort_order, sensitive) values
  ('integrity.view','integrity','Viajes sospechosos','Ver viajes sospechosos, sancionados y avisos de su ciudad',600,true),
  ('integrity.review','integrity','Viajes sospechosos','Confirmar o descartar avisos y sancionar conductores',601,true),
  ('tutorials.view','tutorials','Tutoriales','Ver los videos de su ciudad',610,false),
  ('tutorials.edit','tutorials','Tutoriales','Subir, cambiar y borrar videos de su ciudad',611,false)
on conflict (key) do nothing;

update public.admin_permission_catalog c set group_label = x.g, label = x.l, sensitive = x.s
from (values
  ('reports.view','Reportes','Ver los resultados de su ciudad', false),
  ('reports.export','Reportes','Exportar los resultados de su ciudad', true),
  ('dynamic_pricing.view','Demanda','Ver el precio por demanda y lo que pasó en su ciudad', false),
  ('manual_dispatch.view','Despacho manual','Ver el despacho de su ciudad', false),
  ('manual_dispatch.create','Despacho manual','Asignar a mano un conductor a un viaje de su ciudad', true),
  ('driver_priority.view','Prioridad de conductores','Ver la prioridad de los conductores de su ciudad', false)
) x(k, g, l, s) where c.key = x.k;

insert into public.admin_operator_module_capabilities(module_key, runtime_ready)
values ('integrity', false), ('tutorials', false) on conflict (module_key) do nothing;

-- Cambios puntuales. Si el texto esperado no está una sola vez, no se aplica nada.
do $mig$
declare x record; v_def text; v_oid oid;
  no_admin constant text := $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$;
begin
  for x in select * from (values
  -- ── Reportes: el operador solo el detalle de su ciudad (el resumen de todas sigue central) ──
  ('admin_report_detail_v1', null,
   $b$if not public.is_admin() then p_zone_id := public.admin_zone_any_v1(array['reports.view'], p_zone_id, p_channel); end if;$b$),

  -- ── Demanda: solo ver (los ajustes son de toda la app) ──
  ('admin_demand_summary_v1', null,
   $b$if not public.is_admin() then p_zone_id := public.admin_zone_any_v1(array['dynamic_pricing.view'], p_zone_id, p_channel); end if;$b$),
  ('admin_dynamic_pricing_qa_state_scoped(uuid,text)', null,
   $b$if not public.is_admin() then p_zone_id := public.admin_zone_any_v1(array['dynamic_pricing.view'], p_zone_id, v_channel); end if;$b$),
  ('admin_dynamic_pricing_qa_state_scoped(uuid,text)', $a$select to_jsonb(s)$a$,
   $b$select case when public.is_admin() then to_jsonb(s) else to_jsonb(s) - 'updated_by' end$b$),

  -- ── Prioridad de conductores: solo ver; la lista trae nombres y pide además «Conductores» ──
  ('admin_driver_priority_state_scoped', null,
   $b$if not (public.is_admin() or (public.admin_zone_op_v1(array['driver_priority.view'], p_zone_id, v_channel)
      and public.admin_zone_op_v1(array['drivers.view'], p_zone_id, v_channel))) then
    raise exception 'No autorizado';
  end if;$b$),

  -- ── Despacho manual ──
  ('admin_dispatch_scope', $a$p_zone_id := public.admin_effective_zone_id(p_zone_id);$a$,
   $b$p_zone_id := public.admin_zone_any_v1(array['manual_dispatch.view'], p_zone_id, public.normalize_runtime_channel(p_channel));$b$),
  -- Quien ya es de otra ciudad no sale con su nombre; sin «Conductores», sin nombre ni teléfono.
  ('admin_dispatch_driver_stats_v1', $a$'driver_id', a.driver_id, 'name', u.full_name, 'phone', u.phone,$a$,
   $b$'driver_id', case when public.is_admin() or dp.zone_id = v_zone then a.driver_id end,
        'name', case when public.is_admin() then u.full_name when dp.zone_id is distinct from v_zone then 'Persona de otra ciudad'
          when public.admin_can('drivers.view', v_zone) then u.full_name else 'Conductor' end,
        'phone', case when public.is_admin() or (dp.zone_id = v_zone and public.admin_can('drivers.view', v_zone)) then u.phone end,$b$),
  ('admin_dispatch_driver_stats_v1', $a$'online', dp.online_status,$a$,
   $b$'online', case when public.is_admin() or dp.zone_id = v_zone then dp.online_status end,$b$),
  ('admin_dispatch_request_drivers_v1', $a$'driver_id', d.driver_id, 'name', u.full_name, 'phone', u.phone,$a$,
   $b$'driver_id', case when public.is_admin() or public.admin_zone_of_user(d.driver_id) = v_zone then d.driver_id end,
        'name', case when public.is_admin() then u.full_name when public.admin_zone_of_user(d.driver_id) is distinct from v_zone then 'Persona de otra ciudad'
          when public.admin_can('drivers.view', v_zone) then u.full_name else 'Conductor' end,
        'phone', case when public.is_admin() or (public.admin_zone_of_user(d.driver_id) = v_zone and public.admin_can('drivers.view', v_zone)) then u.phone end,$b$),
  ('admin_dispatch_unserved_v1', $a$r.dispatch_exhausted_at, r.passenger_id,$a$,
   $b$r.dispatch_exhausted_at,
             case when public.is_admin() or public.admin_can('trips.view', v_zone) then r.passenger_id end passenger_id,$b$),
  ('admin_dispatch_unserved_v1', $a$(select u.full_name from public.users u where u.id = r.passenger_id) passenger_name,$a$,
   $b$(select u.full_name from public.users u where u.id = r.passenger_id
               and (public.is_admin() or public.admin_can('trips.view', v_zone))) passenger_name,$b$),

  -- Esta lista (con teléfonos) sigue como estaba: la abre «Viajes», no el despacho solo.
  ('admin_available_drivers_v2', $a$array['trips', 'manual_dispatch']$a$, $b$array['trips']$b$),

  -- La lista de a quién asignar (nombres y ubicación): el operador, solo si puede asignar o reasignar eso.
  ('admin_service_drivers_v1', $a$perform public.admin_effective_zone_id(l.zone);$a$,
   $b$perform public.admin_effective_zone_id(l.zone);
  if public.admin_zone_role_now() = 'operator' and not public.admin_zone_op_v1(
       case when l.kind = 'ride' then array['manual_dispatch.create','trips.reassign']
         else array['delivery.assign','delivery.reassign'] end, l.zone) then
    raise exception 'No autorizado';
  end if;$b$),

  -- Asignar un viaje que espera. Escribir la tarifa (precio propuesto por el conductor) es del principal.
  ('admin_service_can_v1', $a$when a in ('accept','ready','refund','refund_done') or (a = 'assign' and r->>'kind' = 'ride') then public.is_admin()$a$,
   $b$when a in ('accept','ready','refund','refund_done') then public.is_admin()
      when a = 'assign' and r->>'kind' = 'ride' then public.is_admin() or (coalesce(r->>'pricing_mode', '') <> 'driver_offer'
        and public.admin_zone_op_v1(array['manual_dispatch.create'], p_zone))$b$),
  ('admin_assign_ride_v2', null,
   $b$if not public.is_admin() then
    -- La ciudad es la del viaje real, y el conductor tiene que estar libre y en esa ciudad.
    perform public.admin_zone_require_v1('manual_dispatch.create',
      (select r.zone_id from public.ride_requests r where r.id = p_ride_request_id), v_channel);
    if p_final_fare is not null or exists(select 1 from public.ride_requests r
         where r.id = p_ride_request_id and r.pricing_mode = 'driver_offer') then
      raise exception 'No autorizado: la tarifa la pone el administrador principal';
    end if;
    if not exists(select 1 from jsonb_array_elements(public.admin_service_drivers_v1(v_channel, p_ride_request_id)) e
         where (e->>'id')::uuid = p_driver_id and not (e->>'busy')::boolean) then
      raise exception 'No autorizado: ese conductor no está disponible';
    end if;
  end if;$b$),
  -- Interna (sin permiso de ejecución para las cuentas): acepta lo que ya validó la anterior.
  ('admin_assign_ride', $a$if not public.is_admin() then$a$,
   $b$if not (public.is_admin() or (p_final_fare is null and public.admin_zone_op_v1(array['manual_dispatch.create'],
      (select r.zone_id from public.ride_requests r where r.id = p_ride_request_id and r.channel = 'production')))) then$b$),

  -- ── Viajes sospechosos, sancionados, sombrillas y avisos ──
  ('admin_trip_integrity_list', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_zone_op_v1(array['integrity.view'], p_zone_id, p_channel))$b$),
  ('admin_trip_integrity_list', $a$'driver_id', f.driver_id,$a$,
   $b$'driver_id', case when public.is_admin() or exists(select 1 from public.driver_profiles p
          where p.id = f.driver_id and p.zone_id = f.zone_id) then f.driver_id end,$b$),
  ('admin_trip_integrity_list', $a$coalesce(nullif(trim(du.full_name), ''), 'Conductor')$a$,
   $b$case when public.is_admin() or exists(select 1 from public.driver_profiles p where p.id = f.driver_id and p.zone_id = f.zone_id)
          then coalesce(nullif(trim(du.full_name), ''), 'Conductor') else 'Persona de otra ciudad' end$b$),
  ('admin_trip_integrity_list', $a$where o.driver_id = f.driver_id and o.review_status = 'open'$a$,
   $b$where o.driver_id = f.driver_id and o.review_status = 'open' and (public.is_admin() or o.zone_id = p_zone_id)$b$),
  ('admin_driver_integrity_list', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_zone_op_v1(array['integrity.view'], p_zone_id, p_channel))$b$),
  ('admin_driver_integrity_list', $a$where f.driver_id = s.driver_id and f.review_status = 'open'$a$,
   $b$where f.driver_id = s.driver_id and f.review_status = 'open' and (public.is_admin() or f.zone_id = p_zone_id)$b$),
  ('admin_trip_integrity_notifications', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_zone_op_v1(array['integrity.view'], p_zone_id, p_channel))$b$),
  ('admin_trip_integrity_trail', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or exists(select 1 from public.trip_integrity_flags x
      where x.id = p_flag_id and public.admin_zone_op_v1(array['integrity.view'], x.zone_id, x.channel)))$b$),
  -- Sancionar toca al conductor: tiene que ser hoy de la misma ciudad.
  ('admin_trip_integrity_review', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or exists(select 1 from public.trip_integrity_flags x
      join public.driver_profiles p on p.id = x.driver_id and p.zone_id = x.zone_id
      where x.id = p_flag_id and public.admin_zone_op_v1(array['integrity.review'], x.zone_id, x.channel)))$b$),
  ('admin_driver_integrity_action', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or exists(select 1 from public.driver_profiles p where p.id = p_driver_id
      and public.admin_user_runtime_environment(p.id) = 'production'
      and public.admin_zone_op_v1(array['integrity.review'], p.zone_id)))$b$),
  ('admin_driver_integrity_action', $a$return jsonb_build_object('ok', true, 'action', p_action, 'suspended_until', v_until);$a$,
   $b$if not public.is_admin() then
    perform public.admin_log_action('operator_integrity_' || p_action, 'user', p_driver_id::text,
      jsonb_build_object('days', p_days, 'note', p_note));
  end if;
  return jsonb_build_object('ok', true, 'action', p_action, 'suspended_until', v_until);$b$),
  ('admin_trip_integrity_review', $a$return jsonb_build_object('ok', true, 'review_status', p_decision,$a$,
   $b$if not public.is_admin() then
    perform public.admin_log_action('operator_integrity_review', 'trip_integrity_flags', p_flag_id::text,
      jsonb_build_object('decision', p_decision, 'note', p_note, 'driver_id', f.driver_id, 'zone_id', f.zone_id));
  end if;
  return jsonb_build_object('ok', true, 'review_status', p_decision,$b$),
  ('admin_moto_comfort_reports_v1', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_zone_op_v1(array['integrity.view'], p_zone_id, p_channel))$b$),
  ('admin_moto_comfort_reports_v1', $a$m.had_umbrella=false),'[]'::jsonb)$a$,
   $b$m.had_umbrella=false and (public.is_admin() or m.zone_id=p_zone_id)),'[]'::jsonb)$b$),
  ('admin_moto_comfort_set_blocked_v1', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or exists(select 1 from public.driver_profiles p where p.id = p_driver_id
      and public.admin_user_runtime_environment(p.id) = 'production'
      and public.admin_zone_op_v1(array['integrity.review'], p.zone_id)))$b$),
  ('admin_moto_umbrella_dismiss_v1', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or exists(select 1 from public.moto_umbrella_reports m
      join public.driver_profiles p on p.id = m.driver_id and p.zone_id = m.zone_id
      where m.id = p_report_id and public.admin_zone_op_v1(array['integrity.review'], m.zone_id, m.channel)))$b$),

  ('admin_moto_comfort_set_blocked_v1', $a$return jsonb_build_object('ok',true,'blocked',coalesce(p_blocked,false));$a$,
   $b$if not public.is_admin() then
    perform public.admin_log_action('operator_moto_comfort_blocked', 'user', p_driver_id::text,
      jsonb_build_object('blocked', coalesce(p_blocked,false), 'zone_id', v_zone));
  end if;
  return jsonb_build_object('ok',true,'blocked',coalesce(p_blocked,false));$b$),
  ('admin_moto_umbrella_dismiss_v1', $a$return jsonb_build_object('ok',true,'suspension_cleared',v_cleared);$a$,
   $b$if not public.is_admin() then
    perform public.admin_log_action('operator_umbrella_dismiss', 'moto_umbrella_reports', p_report_id::text,
      jsonb_build_object('dismissed', coalesce(p_dismissed,true), 'suspension_cleared', v_cleared, 'driver_id', v_rep.driver_id, 'zone_id', v_rep.zone_id));
  end if;
  return jsonb_build_object('ok',true,'suspension_cleared',v_cleared);$b$),

  -- ── Suspendidos por cancelar (ya abierto): sin datos de quien es de otra ciudad ──
  ('admin_wait_suspensions_v1', $a$s.driver_id, d.full_name as driver_name, d.phone as driver_phone,$a$,
   $b$s.driver_id,
             case when public.is_admin() or not exists(select 1 from public.driver_profiles dp where dp.id = s.driver_id and dp.zone_id is distinct from s.zone_id)
               then d.full_name else 'Persona de otra ciudad' end as driver_name,
             case when public.is_admin() or not exists(select 1 from public.driver_profiles dp where dp.id = s.driver_id and dp.zone_id is distinct from s.zone_id)
               then d.phone end as driver_phone,$b$),
  ('admin_wait_suspensions_v1', $a$l.full_name as lifted_by_name$a$,
   $b$case when public.is_admin() or s.lifted_by = auth.uid() then l.full_name end as lifted_by_name$b$),

  -- ── Tutoriales: cada video es de una sola ciudad ──
  ('admin_driver_tutorials_v1', $a$if not public.driver_tutorial_is_super_admin_v1() then raise exception 'Solo el administrador principal gestiona tutoriales'; end if;$a$,
   $b$if not public.driver_tutorial_is_super_admin_v1() then
    p_channel := coalesce(p_channel, 'production');
    p_zone_id := public.admin_zone_any_v1(array['tutorials.view'], p_zone_id, p_channel);
  end if;$b$),
  ('admin_driver_tutorials_v1', $a$from public.service_zones z where z.active), '[]'::jsonb));$a$,
   $b$from public.service_zones z where z.active and (public.driver_tutorial_is_super_admin_v1() or z.id = p_zone_id)), '[]'::jsonb));$b$),
  ('admin_save_driver_tutorial_v1', $a$if not public.driver_tutorial_is_super_admin_v1() then raise exception 'Solo el administrador principal gestiona tutoriales'; end if;$a$,
   $b$if not public.driver_tutorial_is_super_admin_v1() then
    -- Solo su ciudad: ni videos para todas, ni de otra, ni mover uno ajeno.
    if cardinality(v_zones) <> 1 or v_zones[1] is distinct from public.admin_zone_any_v1(array['tutorials.edit'], null, p_channel)
       or (p_id is not null and not exists(select 1 from public.driver_tutorials t
             where t.id = p_id and t.channel = 'production' and t.zone_ids = array[v_zones[1]])) then
      raise exception 'No autorizado';
    end if;
  end if;$b$),
  ('admin_delete_driver_tutorial_v1', $a$if not public.driver_tutorial_is_super_admin_v1() then raise exception 'Solo el administrador principal gestiona tutoriales'; end if;$a$,
   $b$if not (public.driver_tutorial_is_super_admin_v1() or exists(select 1 from public.driver_tutorials t
      where t.id = p_id and cardinality(t.zone_ids) = 1
        and public.admin_zone_op_v1(array['tutorials.edit'], t.zone_ids[1], t.channel))) then
    raise exception 'No autorizado';
  end if;$b$),

  -- ── Redes sociales: el operador solo las de su ciudad (ni generales ni de país) ──
  ('admin_app_social_links_save_v1', null,
   $b$if not public.is_admin() and (v_country is not null or p_zone_id is null
      or not public.admin_zone_op_v1(array['dashboard.edit_social_links'], p_zone_id)) then
    raise exception 'No autorizado';
  end if;$b$)
  ) t(fn, antes, despues) loop
    v_oid := case when position('(' in x.fn) > 0 then ('public.' || x.fn)::regprocedure::oid
      else ('public.' || x.fn)::regproc::oid end;
    v_def := pg_get_functiondef(v_oid);
    x.antes := coalesce(x.antes, no_admin);
    if length(v_def) - length(replace(v_def, x.antes, '')) <> length(x.antes) then
      raise exception 'Texto esperado no encontrado una sola vez en %: %', x.fn, x.antes;
    end if;
    execute replace(v_def, x.antes, x.despues);
  end loop;
end $mig$;

-- Videos y miniaturas: el operador sube, y borra solo lo que subió él y ya no usa ningún tutorial.
create or replace function public.admin_tutorial_operator_v1()
returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists(select 1 from public.admin_users a
    where a.user_id = auth.uid() and public.admin_zone_op_v1(array['tutorials.edit'], a.zone_id))
$$;
create or replace function public.admin_tutorial_path_used_v1(p_name text)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists(select 1 from public.driver_tutorials t where t.video_path = p_name or t.thumbnail_path = p_name)
$$;
revoke all on function public.admin_tutorial_operator_v1() from public, anon;
revoke all on function public.admin_tutorial_path_used_v1(text) from public, anon;
grant execute on function public.admin_tutorial_operator_v1() to authenticated;
grant execute on function public.admin_tutorial_path_used_v1(text) to authenticated;

drop policy if exists driver_tutorials_operator_insert on storage.objects;
create policy driver_tutorials_operator_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'driver-tutorials' and public.admin_tutorial_operator_v1());
drop policy if exists driver_tutorials_operator_delete on storage.objects;
create policy driver_tutorials_operator_delete on storage.objects for delete to authenticated
  using (bucket_id = 'driver-tutorials' and public.admin_tutorial_operator_v1()
    and owner_id = auth.uid()::text and not public.admin_tutorial_path_used_v1(name));

update public.admin_operator_module_capabilities set runtime_ready = true, updated_at = now()
where module_key in ('reports','dynamic_pricing','manual_dispatch','integrity','tutorials','driver_priority');
