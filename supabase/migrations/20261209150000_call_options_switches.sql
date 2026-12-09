-- Opciones de contacto del viaje (taxi y Envíos): llamada gratis por internet, llamada normal y
-- mensaje por WhatsApp. Cada una tiene su interruptor por alcance (entorno + país + zona):
--   * internet  -> zego_calls_enabled (ya existe, apagado en Producción)
--   * normal    -> call_normal_enabled (nuevo)
--   * WhatsApp  -> call_whatsapp_enabled (nuevo)
-- Orden del propietario (2026-12-09): los dos nuevos nacen ENCENDIDOS también en Producción para no
-- quitar lo que ya funciona (WhatsApp en taxi y llamada normal en Envíos). Se apagan desde el panel.

create or replace function public.feature_switch_scoped_keys_v1()
returns text[]
language sql
immutable
as $function$
  select array[
    'coupon_sequential_dispatch_enabled','coupons_window_enforced',
    'driver_floating_offer_enabled','driver_zone_policy_enabled',
    'passenger_available_coupons_enabled',
    'simulated_drivers_move_enabled','auto_trip_messages_enabled',
    'driver_phone_test_enabled','extra_moto_trips_enabled',
    'motocar_coming_soon_enabled','auto_coming_soon_enabled','driver_in_app_navigation_enabled',
    'whatsapp_verification_enabled','whatsapp_verification_critical_enabled',
    'driver_vector_map_test_enabled','luxand_face_pilot_enabled',
    'doc_review_shadow_enabled','doc_review_enforce_enabled',
    'auto_approval_shadow_enabled','auto_approval_real_enabled',
    'passenger_identity_verification_enabled','rain_surcharge_enabled','rain_simulation_iquique_enabled',
    'didit_id_reader_enabled','zego_calls_enabled',
    'call_normal_enabled','call_whatsapp_enabled'
  ]
$function$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('call_normal_enabled', 'preview', true),
       ('call_normal_enabled', 'production', true),
       ('call_whatsapp_enabled', 'preview', true),
       ('call_whatsapp_enabled', 'production', true)
on conflict do nothing;

-- El número de la otra persona solo se entrega si al menos una de las dos opciones que lo usan
-- (llamada normal o WhatsApp) está encendida para quien pregunta. Resto del cuerpo, igual que antes.
create or replace function public.trip_counterpart_phone(p_trip_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_trip public.trips%rowtype;
  v_other uuid;
  v_name text;
  v_phone text;
  v_allowed boolean;
begin
  if v_uid is null then raise exception 'No autorizado'; end if;
  select * into v_trip from public.trips where id = p_trip_id;
  if not found then raise exception 'Viaje no encontrado'; end if;
  if v_uid = v_trip.passenger_id then
    v_other := v_trip.driver_id;
  elsif v_uid = v_trip.driver_id then
    v_other := v_trip.passenger_id;
  else
    raise exception 'No eres participante de este viaje';
  end if;
  if v_trip.status not in ('driver_assigned','driver_arriving','driver_waiting','in_progress') then
    raise exception 'El viaje no está activo';
  end if;
  v_allowed := public.feature_switch_enabled_v1('call_normal_enabled', v_uid)
            or public.feature_switch_enabled_v1('call_whatsapp_enabled', v_uid);
  select u.full_name, u.phone into v_name, v_phone from public.users u where u.id = v_other;
  return jsonb_build_object(
    'name', coalesce(v_name, ''),
    'phone', case when v_allowed then nullif(trim(coalesce(v_phone, '')), '') else null end
  );
end;
$$;

revoke all on function public.trip_counterpart_phone(uuid) from public, anon;
grant execute on function public.trip_counterpart_phone(uuid) to authenticated;
