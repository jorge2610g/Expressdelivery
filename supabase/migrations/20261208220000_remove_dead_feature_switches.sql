-- Quita 11 interruptores que la app ya no lee (el código nuevo dejó esas
-- funciones siempre encendidas): banner arriba del mapa, barra de fidelidad,
-- tarjeta de inicio plegable, carrusel de servicios, medidor de demanda,
-- el mapa sigue a las tarjetas, tarjeta de oferta nueva, tarjeta deslizable,
-- oferta Moto unificada, cupón en viajes de ofertas y marcadores compactos.
-- Pedido por el propietario (2026-12-08). Quedan 23. Las columnas de
-- app_settings y las funciones admin_*_set_v1 se dejan como están.

delete from public.feature_switch_scopes
 where switch_key in (
   'coupon_in_offer_mode_enabled','map_follow_cards_enabled',
   'moto_offer_unified_enabled','passenger_demand_meter_enabled',
   'passenger_home_loyalty_bar_enabled','passenger_home_sheet_collapsible_enabled',
   'passenger_home_top_banner_enabled','passenger_offer_card_v2_enabled',
   'passenger_service_carousel_enabled','passenger_sliding_card_enabled',
   'compact_map_markers_enabled'
 );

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
    'passenger_identity_verification_enabled','rain_surcharge_enabled','rain_simulation_iquique_enabled'
  ]
$function$;

create or replace function public.app_feature_switch_keys_v1()
returns text[]
language sql
immutable
as $function$
  select '{auto_approval_real_enabled,auto_approval_shadow_enabled,auto_coming_soon_enabled,auto_trip_messages_enabled,coupon_sequential_dispatch_enabled,coupons_window_enforced,doc_review_enforce_enabled,doc_review_shadow_enabled,driver_floating_offer_enabled,driver_in_app_navigation_enabled,driver_vector_map_test_enabled,driver_zone_policy_enabled,luxand_face_pilot_enabled,motocar_coming_soon_enabled,passenger_available_coupons_enabled,passenger_identity_verification_enabled,rain_simulation_iquique_enabled,rain_surcharge_enabled,simulated_drivers_move_enabled,whatsapp_verification_critical_enabled,whatsapp_verification_enabled}'::text[]
$function$;
