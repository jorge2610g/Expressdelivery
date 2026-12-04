-- Interruptor del panel: tarjeta «Motocar · Muy pronto» (tachada, sin poder pedirla) en el
-- selector de servicios del pasajero. Encendido (por defecto): se muestra el aviso.
-- Apagado: el aviso desaparece y Motocar solo aparece cuando la zona tenga el servicio activo.
alter table public.app_settings
  add column if not exists motocar_coming_soon_enabled boolean not null default true;

create or replace function public.app_feature_switch_keys_v1()
returns text[]
language sql
immutable
as $$
  select array[
    'coupon_in_offer_mode_enabled','coupon_sequential_dispatch_enabled','coupons_window_enforced',
    'driver_floating_offer_enabled','driver_zone_policy_enabled','map_follow_cards_enabled',
    'moto_offer_unified_enabled','passenger_available_coupons_enabled','passenger_demand_meter_enabled',
    'passenger_home_loyalty_bar_enabled','passenger_home_sheet_collapsible_enabled',
    'passenger_home_top_banner_enabled','passenger_offer_card_v2_enabled',
    'passenger_service_carousel_enabled','passenger_sliding_card_enabled',
    'simulated_drivers_move_enabled','auto_trip_messages_enabled',
    'motocar_coming_soon_enabled'
  ]
$$;
