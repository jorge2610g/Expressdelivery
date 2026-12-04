-- Interruptor del panel: marcadores compactos del mapa (círculo pequeño con palito
-- que marca el punto exacto, minutos de llegada sobre la moto). Apagado por defecto:
-- el mapa se ve como siempre. Cada cambio queda en el historial de interruptores.
alter table public.app_settings
  add column if not exists compact_map_markers_enabled boolean not null default false;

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
    'compact_map_markers_enabled'
  ]
$$;
