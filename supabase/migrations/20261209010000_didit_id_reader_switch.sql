-- Lector de carnets con Didit (ID Verification API). Interruptor por alcance, apagado por defecto
-- en Produccion y encendido en Prueba (regla del propietario 2026-12-08). Si esta apagado, o si Didit
-- falla, el lector de siempre (Gemini) sigue leyendo el carnet.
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
    'didit_id_reader_enabled'
  ]
$function$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('didit_id_reader_enabled', 'preview', true),
       ('didit_id_reader_enabled', 'production', false)
on conflict do nothing;
