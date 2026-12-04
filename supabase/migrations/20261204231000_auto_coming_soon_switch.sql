-- Interruptor del panel: tarjeta «Auto · Muy pronto» (tachada, sin poder elegirla) en el selector
-- de servicios del pasajero. Apagado por defecto: los autos siguen disponibles como siempre.
alter table public.app_settings
  add column if not exists auto_coming_soon_enabled boolean not null default false;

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
    'motocar_coming_soon_enabled','auto_coming_soon_enabled'
  ]
$$;
