-- Llamadas por internet (ZEGO): interruptor por alcance (entorno + pais + zona), apagado por defecto
-- en Produccion y encendido en Prueba (regla del propietario 2026-12-08). Antes lo decidia la columna
-- global app_settings.calls_enabled; esa columna ya no se lee para decidir la ruta ni en zego-call.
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
    'didit_id_reader_enabled','zego_calls_enabled'
  ]
$function$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('zego_calls_enabled', 'preview', true),
       ('zego_calls_enabled', 'production', false)
on conflict do nothing;

create or replace function public.call_route_for_counterpart(p_counterpart_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_me public.user_call_preferences%rowtype;
  v_other public.user_call_preferences%rowtype;
  v_has_trip boolean;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;

  select exists (
    select 1 from public.trips t
    where t.status not in ('completed','cancelled')
      and (
        (t.passenger_id = v_uid and t.driver_id = p_counterpart_id)
        or (t.driver_id = v_uid and t.passenger_id = p_counterpart_id)
      )
  ) into v_has_trip;
  if not v_has_trip then
    raise exception 'No hay un viaje activo con esta persona';
  end if;

  -- Interruptor por alcance de llamadas por internet (ZEGO). Apagado: solo el telefono normal.
  if not public.feature_switch_enabled_v1('zego_calls_enabled', v_uid) then
    return jsonb_build_object('route', 'phone', 'reason', 'internet_calls_disabled');
  end if;

  select * into v_me from public.user_call_preferences where user_id = v_uid;
  select * into v_other from public.user_call_preferences where user_id = p_counterpart_id;

  if coalesce(v_other.app_foreground, false)
     and v_other.app_seen_at > now() - interval '90 seconds' then
    return jsonb_build_object('route', 'internet');
  end if;

  if coalesce(v_me.overlay_enabled, false) and coalesce(v_other.overlay_enabled, false) then
    return jsonb_build_object('route', 'internet', 'background', true);
  end if;

  return jsonb_build_object('route', 'unavailable', 'reason', 'counterpart_away');
end;
$function$;
