-- Market: QR Veripagos REAL de prueba para cuentas de Prueba en Iquique (2026-12-20).
-- Veripagos solo cobra en bolivianos y Iquique opera en CLP. Para probar el cobro real
-- con los pedidos del Market, el pedido sigue en CLP (total y moneda intactos) pero el QR
-- se genera por un monto fijo de prueba: 1 Bs (`provider_data.real_test_amount_bob`).
-- Interruptor por alcance `marketplace_veripagos_real_test_enabled`: encendido solo para
-- entorno Prueba, país CL, zona Iquique (c3fb9bfd-22b9-49e3-94fc-3b9f98fe5e89).
-- Producción: sin regla = apagado.
--
-- Definiciones vigentes copiadas y ajustadas:
--  * feature_switch_scoped_keys_v1: 20261220040000_inicio_barra_servicios.sql (+1 clave).
--  * marketplace_prepare_global_qr_order: 20261025170714_preview_marketplace_qr_simulator.sql
--    (+ rama de prueba real; la rama de Bolivia queda idéntica).
--  * service_marketplace_global_qr_claim: 20261025170714_preview_marketplace_qr_simulator.sql
--    (+ acepta moneda no BOB solo si channel='preview' y preview_real_qr).
--  * service_marketplace_global_qr_save y _finish (20261025124900) no comprueban moneda,
--    ya aceptan estos pedidos y no se redefinen.

begin;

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
    'marketplace_veripagos_real_test_enabled'
  ]::text[];
$function$;

insert into public.feature_switch_scopes(switch_key, environment, country_code, zone_id, enabled)
select 'marketplace_veripagos_real_test_enabled','preview','CL',z.id,true
from public.service_zones z
where z.id='c3fb9bfd-22b9-49e3-94fc-3b9f98fe5e89'
on conflict do nothing;

create or replace function public.marketplace_prepare_global_qr_order()
returns trigger
language plpgsql
set search_path=public
as $$
declare
  v_country text;
begin
  perform pg_advisory_xact_lock(hashtextextended(
    new.customer_id::text||':'||coalesce(new.channel,''), 190625));

  update public.marketplace_orders
  set payment_status='expired',status='cancelled',updated_at=now()
  where customer_id=new.customer_id
    and channel=new.channel
    and payment_method='global_qr'
    and payment_status='qr_pending'
    and payment_expires_at is not null
    and payment_expires_at<=now();

  if exists (
    select 1 from public.marketplace_orders o
    where o.customer_id=new.customer_id
      and o.channel=new.channel
      and o.payment_method='global_qr'
      and o.payment_status='qr_pending'
  ) then
    raise exception 'Tienes un QR Global pendiente. Cancélalo o espera que venza antes de hacer otro pedido.';
  end if;

  select country_code into v_country
  from public.service_zones where id=new.zone_id;

  if new.payment_method='transfer'
     and upper(coalesce(v_country,''))='BO'
     and new.channel in ('production','preview') then
    new.payment_method:='global_qr';
    new.status:='awaiting_payment';
    new.payment_status:='qr_pending';
    new.collector:='express';
    new.payment_expires_at:=now()+interval '30 minutes';
    if new.channel='preview' then
      new.provider_data:=coalesce(new.provider_data,'{}'::jsonb)
        ||jsonb_build_object('preview_test_qr',true);
    end if;
  elsif new.payment_method='transfer'
     and new.channel='preview'
     and upper(coalesce(v_country,''))<>'BO'
     and exists (
       select 1 from public.account_runtime_bindings b
       where b.user_id=new.customer_id and b.environment='preview')
     and public.feature_switch_enabled_v1(
       'marketplace_veripagos_real_test_enabled',
       new.customer_id,new.zone_id,'preview') then
    -- Prueba real: cobro de verdad con Veripagos por un monto fijo en Bs.
    -- La moneda y el total del pedido no se tocan.
    new.payment_method:='global_qr';
    new.status:='awaiting_payment';
    new.payment_status:='qr_pending';
    new.collector:='express';
    new.payment_expires_at:=now()+interval '30 minutes';
    new.provider_data:=coalesce(new.provider_data,'{}'::jsonb)
      ||jsonb_build_object('preview_real_qr',true,'real_test_amount_bob',1);
  end if;

  return new;
end;
$$;

revoke all on function public.marketplace_prepare_global_qr_order() from public, anon, authenticated;

create or replace function public.service_marketplace_global_qr_claim(
  p_order_id uuid,
  p_expires_at timestamptz
)
returns jsonb
language plpgsql
security definer
set search_path=public
as $$
declare
  v_order public.marketplace_orders%rowtype;
  v_role text:=current_setting('request.jwt.claim.role',true);
begin
  if coalesce(v_role,'')<>'service_role' then
    raise exception 'Solo disponible para el servicio de pagos';
  end if;
  select * into v_order from public.marketplace_orders
  where id=p_order_id for update;
  if not found or v_order.payment_method<>'global_qr'
     or v_order.channel not in ('production','preview')
     or (v_order.currency_code<>'BOB'
         and not (v_order.channel='preview'
                  and v_order.provider_data->>'preview_real_qr'='true')) then
    raise exception 'Pedido QR no válido';
  end if;
  if v_order.payment_status='paid' then
    return jsonb_build_object('state','paid','order',to_jsonb(v_order));
  end if;
  if v_order.payment_status<>'qr_pending' or v_order.status<>'awaiting_payment' then
    raise exception 'El pago QR ya no está pendiente';
  end if;
  if v_order.payment_expires_at<=now() then
    update public.marketplace_orders set payment_status='expired',status='cancelled',
      updated_at=now() where id=v_order.id returning * into v_order;
    return jsonb_build_object('state','expired','order',to_jsonb(v_order));
  end if;
  if v_order.provider_reference is not null
     and nullif(v_order.online_checkout_url,'') is not null then
    return jsonb_build_object('state','ready','order',to_jsonb(v_order));
  end if;
  if nullif(v_order.provider_data->>'global_qr_generation_started_at','') is not null then
    return jsonb_build_object('state','generating','order',to_jsonb(v_order));
  end if;
  update public.marketplace_orders
  set payment_expires_at=least(coalesce(payment_expires_at,p_expires_at),p_expires_at),
      provider_data=coalesce(provider_data,'{}'::jsonb)||jsonb_build_object(
        'global_qr_generation_started_at',now()),updated_at=now()
  where id=v_order.id returning * into v_order;
  return jsonb_build_object('state','claimed','order',to_jsonb(v_order));
end;
$$;

revoke all on function public.service_marketplace_global_qr_claim(uuid,timestamptz)
  from public,anon,authenticated;
grant execute on function public.service_marketplace_global_qr_claim(uuid,timestamptz)
  to service_role;

commit;
