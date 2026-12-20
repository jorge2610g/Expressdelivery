-- Nuevo inicio del pasajero con barra de servicios (2026-12-20).
-- Interruptor por alcance `passenger_service_bar_enabled` (Prueba encendido,
-- Producción apagado). Apagado = el inicio de siempre (Inicio/Historial/Pagos/Perfil).
-- Encendido = barra flotante Viajes · Restaurante · Envíos · Supermercado.
-- La lista de claves copia la vigente de 20261219200000 y añade dos:
-- `marketplace_pickup_release_enabled` (la crea la migración 20261220030000, se
-- incluye aquí para que esta, que se aplica después, no la borre) y
-- `passenger_service_bar_enabled`. La app la recibe resuelta en
-- `app_runtime_config()` (settings) vía `feature_switches_for_me_v1`.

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
    'passenger_identity_verification_enabled','rain_surcharge_enabled',
    'rain_simulation_iquique_enabled','didit_id_reader_enabled','zego_calls_enabled',
    'call_normal_enabled','call_whatsapp_enabled','mixed_wallet_payment_enabled',
    'gift_coupons_bulk_enabled','wallet_balance_check_enabled','wallet_fixed_price_enabled',
    'scheduled_fixed_price_enabled','driver_withdrawals_enabled',
    'driver_tutorials_required_enabled',
    'marketplace_merchant_payments_enabled',
    'marketplace_courier_live_map_enabled',
    'marketplace_fixed_dispatch_enabled',
    'marketplace_pickup_release_enabled',
    'passenger_service_bar_enabled'
  ]::text[];
$function$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('passenger_service_bar_enabled','preview',true)
on conflict do nothing;
