-- Pagar un viaje con la Billetera Express exige saldo (orden del propietario, 2026-12-11).
--
-- Hasta ahora el pedido con payment_method='wallet' se aceptaba sin mirar el saldo: si no alcanzaba,
-- el cobro final quedaba «pendiente» (settle_wallet_payment) y el conductor trabajaba sin cobrar.
--
-- Interruptor por alcance (entorno + país + zona): wallet_balance_check_enabled.
-- Nace ENCENDIDO solo en Prueba; en Producción apagado (sin regla = apagado) hasta orden del propietario.
--
-- Funcionamiento (todo en el servidor):
--  * Al pedir el viaje con billetera, saldo disponible = saldo - reservas de viajes adicionales
--    - reservas del pago mixto - lo ya comprometido en otros viajes pagados con billetera que siguen
--    abiertos - pagos con billetera pendientes. Si no alcanza para la tarifa, el pedido se rechaza.
--  * No aplica a viajes adicionales (tienen su propia reserva), a viajes con cupón (los cupones exigen
--    efectivo o QR para la diferencia) ni cuando el interruptor está apagado.
--  * La app consulta passenger_wallet_balance_v1 para mostrar el saldo y apagar la opción si no alcanza.

begin;

-- 1. Interruptor por alcance --------------------------------------------------------------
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
    'call_normal_enabled','call_whatsapp_enabled',
    'mixed_wallet_payment_enabled','gift_coupons_bulk_enabled',
    'wallet_balance_check_enabled'
  ]
$function$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('wallet_balance_check_enabled', 'preview', true)
on conflict do nothing;

-- 2. Lo ya comprometido con billetera en otros viajes ----------------------------------------
create or replace function public.wallet_committed_rides_v1(p_user uuid, p_channel text)
returns numeric
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce((
    select sum(greatest(coalesce(r.proposed_fare, 0), 0))
      from public.ride_requests r
     where r.passenger_id = p_user
       and r.channel = p_channel
       and r.payment_method = 'wallet'
       and coalesce(r.extra_trip, false) = false
       and (
         (r.status = 'searching' and (r.expires_at is null or r.expires_at > now()))
         or (r.status = 'driver_selected' and not exists (
               select 1 from public.trips t
                where t.ride_request_id = r.id and t.status in ('completed', 'cancelled')))
       )
  ), 0) + coalesce((
    select sum(greatest(coalesce(p.amount, 0), 0))
      from public.payment_transactions p
     where p.payer_id = p_user and p.method = 'wallet' and p.status = 'pending'
       and public.normalize_runtime_channel(p.channel) = p_channel
  ), 0)
$$;
revoke all on function public.wallet_committed_rides_v1(uuid, text) from public, anon, authenticated;

-- 3. Saldo libre para pagar un viaje con billetera ------------------------------------------
create or replace function public.wallet_free_balance_v1(p_user uuid, p_country text, p_channel text)
returns numeric
language sql
stable
security definer
set search_path to 'public'
as $$
  select public.extra_trip_available_balance_v1(p_user, p_country, p_channel)
       - public.wallet_committed_rides_v1(p_user, p_channel)
$$;
revoke all on function public.wallet_free_balance_v1(uuid, text, text) from public, anon, authenticated;

-- 4. Estado para la app ------------------------------------------------------------------------
create or replace function public.passenger_wallet_balance_v1(p_fare numeric default null)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_channel text;
  v_zone uuid;
  v_country text;
  v_currency text;
  v_available numeric;
begin
  if v_uid is null then return jsonb_build_object('enabled', false); end if;
  v_channel := public.feature_switch_env_v1(v_uid);
  v_zone := public.feature_switch_zone_v1(v_uid);
  if v_zone is null
     or not public.feature_switch_enabled_v1('wallet_balance_check_enabled', v_uid, v_zone, v_channel) then
    return jsonb_build_object('enabled', false);
  end if;
  select z.country_code, z.currency_code into v_country, v_currency
    from public.service_zones z where z.id = v_zone;
  if v_country is null then return jsonb_build_object('enabled', false); end if;
  v_available := greatest(public.wallet_free_balance_v1(v_uid, v_country, v_channel), 0);
  return jsonb_build_object(
    'enabled', true,
    'available', v_available,
    'currency', v_currency,
    'sufficient', case when p_fare is null then v_available > 0
                       else v_available >= greatest(p_fare, 0) end
  );
end;
$$;
revoke all on function public.passenger_wallet_balance_v1(numeric) from public, anon;
grant execute on function public.passenger_wallet_balance_v1(numeric) to authenticated;

-- 5. Al pedir el viaje: el servidor valida el saldo ------------------------------------------
create or replace function public.wallet_balance_guard()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_country text;
  v_available numeric;
  v_fare numeric;
begin
  if coalesce(new.payment_method, '') <> 'wallet' or coalesce(new.extra_trip, false) then
    return new;
  end if;
  if new.benefit_coupon_code is not null or new.benefit_user_coupon_id is not null
     or new.benefit_coupon_program_id is not null then
    return new;
  end if;
  if not public.feature_switch_enabled_v1('wallet_balance_check_enabled', new.passenger_id, new.zone_id, new.channel) then
    return new;
  end if;
  select z.country_code into v_country from public.service_zones z where z.id = new.zone_id;
  if v_country is null then return new; end if;

  v_fare := greatest(coalesce(new.proposed_fare, 0), 0);
  v_available := public.wallet_free_balance_v1(new.passenger_id, v_country, new.channel);
  if v_available < v_fare then
    raise exception 'Saldo insuficiente en tu Billetera Express. Recárgala o elige efectivo o QR del conductor.'
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;
revoke all on function public.wallet_balance_guard() from public, anon, authenticated;
drop trigger if exists zzzzzzz_wallet_balance_guard on public.ride_requests;
create trigger zzzzzzz_wallet_balance_guard before insert on public.ride_requests
  for each row execute function public.wallet_balance_guard();

commit;
