-- Vuelta atrás de 20261226070000_adicionales_por_zona. No borra las tablas: los adicionales ya
-- pagados son historial de dinero y las reservas quedan sin pagarse.
drop trigger if exists zzzz_driver_zone_extra on public.trips;
drop function if exists public.driver_zone_extra_on_trip_v1();
drop function if exists public.admin_zone_extras_save_v1(uuid,text,jsonb);
drop function if exists public.admin_zone_extras_get_v1(uuid,text);
drop function if exists public.my_driver_zone_extras_v1(text);
drop function if exists public.my_driver_zone_extras_for_requests_v1(text,uuid[]);
drop function if exists public.my_driver_zone_extra_trip_v1(uuid);
drop function if exists public.my_driver_zone_extras_earned_v1(text,timestamptz,timestamptz);
drop function if exists public.driver_zone_extra_channel_v1(text);
drop function if exists public.driver_zone_extra_slots_json_v1(uuid,text);
drop function if exists public.driver_zone_extra_quote_v1(uuid,uuid,boolean);
drop function if exists public.driver_zone_extra_cell_v1(double precision,double precision,double precision,double precision);
delete from public.feature_switch_scopes where switch_key = 'driver_zone_extras_enabled';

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
    'passenger_service_bar_enabled',
    'marketplace_veripagos_real_test_enabled',
    'socure_docv_enabled',
    'service_arrival_radius_enabled'
  ]::text[];
$function$;

-- Saldo retirable como estaba antes.
create or replace function public.driver_withdrawable_v1(p_user uuid, p_country text, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_balance numeric; v_held numeric; v_pending numeric; v_earned numeric; v_withdrawn numeric;
  v_retirable numeric; v_non numeric;
begin
  select coalesce(w.balance, 0) into v_balance from public.wallet_country_accounts w
   where w.user_id = p_user and w.country_code = p_country and w.channel = p_channel;
  v_balance := coalesce(v_balance, 0);
  v_held := public.mixed_wallet_held_total_v1(p_user, p_country, p_channel);
  select coalesce(sum(q.amount), 0) into v_pending from public.wallet_withdrawal_requests q
   where q.user_id = p_user and q.country_code = p_country and q.channel = p_channel and q.status = 'pending';
  select coalesce(sum(q.amount), 0) into v_withdrawn from public.wallet_withdrawal_requests q
   where q.user_id = p_user and q.country_code = p_country and q.channel = p_channel and q.status in ('pending','paid');
  select coalesce(sum(t.amount), 0) into v_earned from public.wallet_transactions t
   where t.user_id = p_user and t.country_code = p_country and t.channel = p_channel
     and t.status = 'completed' and t.reference like 'benefit:coupon:%';
  v_retirable := greatest(0, least(v_balance - v_held - v_pending, v_earned - v_withdrawn));
  v_non := greatest(0, v_balance - v_held - v_pending - v_retirable);
  return jsonb_build_object('balance', v_balance, 'held', v_held, 'pending', v_pending,
    'retirable', v_retirable, 'non_retirable', v_non);
end;
$$;
drop function if exists public.driver_zone_extra_unspent_v1(uuid,text,text);
