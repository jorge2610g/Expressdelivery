-- Viajes adicionales: prueba completa en Preview y modo «solo Preview».
-- 1) Interruptor «solo cuentas de Prueba» (encendido por defecto): con la función
--    activada, Producción sigue igual hasta que se apague esta opción en el panel.
-- 2) El precio fijo del viaje adicional se calcula con la tarifa fija del servicio
--    aunque la zona esté en modo «oferta» (no cambia el modo de ninguna zona).
-- 3) Preview usa billetera y reserva igual que Producción; el pago QR se simula.

alter table public.app_settings
  add column if not exists extra_moto_trips_preview_only boolean not null default true;

create or replace function public.guard_extra_moto_trip()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_enabled boolean;
  v_max integer;
  v_preview_only boolean;
  v_active integer;
  v_country text;
  v_available numeric;
  v_short numeric;
  v_quote jsonb;
  v_inc numeric;
  v_fare numeric;
begin
  select coalesce(s.extra_moto_trips_enabled,false), coalesce(s.extra_moto_trips_max,3),
         coalesce(s.extra_moto_trips_preview_only,true)
    into v_enabled, v_max, v_preview_only from public.app_settings s where s.id = true;
  if not coalesce(v_enabled,false) then return new; end if;
  if v_preview_only and new.channel = 'production' then return new; end if;
  if coalesce(new.service_mode,'taxi') = 'parcel' then return new; end if;

  v_active := public.extra_trip_active_count_v1(new.passenger_id, new.channel);
  if v_active = 0 then return new; end if;

  if new.category not in ('motorcycle','motorcycle_comfort') then
    raise exception 'Mientras tienes otro viaje activo solo puedes pedir Moto Express o Moto Plus.';
  end if;
  if v_active >= v_max then
    raise exception 'Ya tienes % viajes activos. El máximo es %.', v_active, v_max;
  end if;
  if new.scheduled_for is not null then
    raise exception 'Los viajes adicionales no se pueden programar.';
  end if;
  if new.benefit_coupon_code is not null or new.benefit_user_coupon_id is not null
     or coalesce(new.benefit_discount_amount,0) > 0 then
    raise exception 'Los cupones no se aplican a los viajes adicionales.';
  end if;

  -- Precio fijo: si la zona está en modo oferta se calcula con la tarifa fija del servicio.
  if coalesce(new.pricing_mode,'') <> 'fixed' then
    if new.pickup_latitude is null or new.pickup_longitude is null
       or coalesce(new.route_distance_km,0) <= 0 then
      raise exception 'Faltan los datos de la ruta para calcular el precio fijo';
    end if;
    v_quote := public.dynamic_pricing_quote_internal(
      new.category, new.route_distance_km, coalesce(new.route_duration_minutes,0),
      new.pickup_latitude, new.pickup_longitude, new.channel,
      new.destination_latitude, new.destination_longitude, 'fixed');
    v_inc := public.fare_rounding_increment(coalesce(v_quote->>'currency', new.currency), new.channel);
    v_fare := public.fare_round_value(
      coalesce((v_quote->>'minimum_allowed_fare')::numeric, (v_quote->>'amount')::numeric), v_inc);
    if v_fare is null or v_fare <= 0 then raise exception 'No se pudo calcular el precio fijo'; end if;
    new.proposed_fare := v_fare;
    new.base_fare := v_fare;
    new.pricing_mode := 'fixed';
    new.dispatch_style := 'sequential';
    new.currency := coalesce(v_quote->>'currency', new.currency);
    new.fare_rounding_increment := v_inc;
  end if;

  new.extra_trip := true;

  select z.country_code into v_country from public.service_zones z where z.id = new.zone_id;
  if v_country is null then raise exception 'No se pudo determinar tu país.'; end if;
  v_available := greatest(public.extra_trip_available_balance_v1(new.passenger_id, v_country, new.channel), 0);
  if v_available < coalesce(new.proposed_fare,0) then
    v_short := round(coalesce(new.proposed_fare,0) - v_available, 2);
    raise exception 'Para pedir otro viaje debes pagar con QR. Te faltan % en tu billetera. [[EXTRA_PREPAY:%]]', v_short, v_short;
  end if;
  new.payment_method := 'wallet';
  return new;
end;
$$;
revoke all on function public.guard_extra_moto_trip() from public, anon, authenticated;

create or replace function public.hold_extra_moto_trip()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if new.extra_trip and new.payment_method = 'wallet' then
    insert into public.extra_trip_holds(ride_request_id, user_id, channel, amount)
    values (new.id, new.passenger_id, new.channel, new.proposed_fare)
    on conflict (ride_request_id) do nothing;
  end if;
  return new;
end;
$$;
revoke all on function public.hold_extra_moto_trip() from public, anon, authenticated;

create or replace function public.passenger_extra_trip_status_v1(p_amount numeric default null)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_channel text;
  v_country text;
  v_enabled boolean;
  v_max integer;
  v_preview_only boolean;
  v_on boolean;
  v_active integer;
  v_available numeric := 0;
begin
  if v_uid is null then raise exception 'Inicia sesión'; end if;
  select coalesce(s.extra_moto_trips_enabled,false), coalesce(s.extra_moto_trips_max,3),
         coalesce(s.extra_moto_trips_preview_only,true)
    into v_enabled, v_max, v_preview_only from public.app_settings s where s.id = true;
  v_channel := coalesce((select b.environment from public.account_runtime_bindings b where b.user_id = v_uid), 'production');
  v_on := coalesce(v_enabled,false) and not (v_preview_only and v_channel = 'production');
  v_active := public.extra_trip_active_count_v1(v_uid, v_channel);
  select z.country_code into v_country
    from public.users u join public.service_zones z on z.id = u.last_zone_id where u.id = v_uid;
  if v_country is not null then
    v_available := public.extra_trip_available_balance_v1(v_uid, v_country, v_channel);
  end if;
  return jsonb_build_object(
    'enabled', v_on,
    'max', v_max,
    'channel', v_channel,
    'simulated_payment', v_channel <> 'production',
    'active_count', v_active,
    'needs_prepay', v_on and v_active >= 1,
    'can_request_more', v_on and v_active < v_max,
    'available_balance', greatest(v_available, 0),
    'shortfall', case when p_amount is null then null
      else greatest(p_amount - greatest(v_available,0), 0) end);
end;
$$;
revoke all on function public.passenger_extra_trip_status_v1(numeric) from public, anon;
grant execute on function public.passenger_extra_trip_status_v1(numeric) to authenticated;

-- Pago QR simulado: solo cuentas de Prueba. Abona dinero de prueba a su billetera de Prueba.
create or replace function public.preview_simulate_extra_trip_prepay_v1(p_amount numeric)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_country text;
  v_enabled boolean;
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  if coalesce((select b.environment from public.account_runtime_bindings b where b.user_id = v_uid), '') <> 'preview' then
    raise exception 'Solo las cuentas de Prueba pueden simular el pago';
  end if;
  select coalesce(s.extra_moto_trips_enabled,false) into v_enabled from public.app_settings s where s.id = true;
  if not coalesce(v_enabled,false) then raise exception 'Los viajes adicionales no están habilitados'; end if;
  if p_amount is null or p_amount < 1 or p_amount > 5000 then
    raise exception 'Monto permitido: entre 1 y 5.000 de la moneda local';
  end if;
  select z.country_code into v_country
    from public.users u join public.service_zones z on z.id = u.last_zone_id where u.id = v_uid;
  if v_country is null then raise exception 'No se pudo determinar tu país.'; end if;
  insert into public.wallet_transactions(user_id, amount, type, status, reference, country_code, channel)
  values (v_uid, round(p_amount,2), 'topup', 'completed',
          'Pago QR simulado (Prueba) para viaje adicional:' || gen_random_uuid()::text, v_country, 'preview');
  return jsonb_build_object('paid', true, 'simulated', true, 'amount', round(p_amount,2));
end;
$$;
revoke all on function public.preview_simulate_extra_trip_prepay_v1(numeric) from public, anon;
grant execute on function public.preview_simulate_extra_trip_prepay_v1(numeric) to authenticated;

-- Panel: el interruptor suma «solo cuentas de Prueba».
drop function if exists public.admin_extra_moto_trips_set_v1(boolean, integer);
create or replace function public.admin_extra_moto_trips_set_v1(
  p_enabled boolean, p_max integer default null, p_preview_only boolean default null)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_prev boolean; v_prev_preview boolean;
begin
  if auth.uid() is null or not public.is_admin()
     or coalesce(public.admin_access_context()->>'role','') <> 'super_admin' then
    raise exception 'Solo el administrador central puede cambiar este interruptor';
  end if;
  if p_max is not null and (p_max < 2 or p_max > 5) then
    raise exception 'El máximo de viajes a la vez debe estar entre 2 y 5';
  end if;
  select extra_moto_trips_enabled, extra_moto_trips_preview_only
    into v_prev, v_prev_preview from public.app_settings where id = true;
  update public.app_settings
     set extra_moto_trips_enabled = coalesce(p_enabled, false),
         extra_moto_trips_max = coalesce(p_max, extra_moto_trips_max),
         extra_moto_trips_preview_only = coalesce(p_preview_only, extra_moto_trips_preview_only)
   where id = true;
  if v_prev is distinct from coalesce(p_enabled,false) then
    insert into public.app_feature_switch_log(switch_key, enabled, previous, changed_by)
    values ('extra_moto_trips_enabled', coalesce(p_enabled,false), v_prev, auth.uid());
  end if;
  if p_preview_only is not null and v_prev_preview is distinct from p_preview_only then
    insert into public.app_feature_switch_log(switch_key, enabled, previous, changed_by)
    values ('extra_moto_trips_preview_only', p_preview_only, v_prev_preview, auth.uid());
  end if;
  return jsonb_build_object('enabled', coalesce(p_enabled,false),
    'max', (select extra_moto_trips_max from public.app_settings where id = true),
    'preview_only', (select extra_moto_trips_preview_only from public.app_settings where id = true));
end;
$$;
revoke all on function public.admin_extra_moto_trips_set_v1(boolean, integer, boolean) from public, anon;
grant execute on function public.admin_extra_moto_trips_set_v1(boolean, integer, boolean) to authenticated;

-- El panel lee también el modo «solo Preview».
do $$
declare v_def text; v_new text;
begin
  select pg_get_functiondef(p.oid) into v_def from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proname = 'admin_extra_moto_trips_v1';
  v_new := replace(v_def,
    E'''max'', coalesce((select extra_moto_trips_max from public.app_settings where id = true), 3),',
    E'''max'', coalesce((select extra_moto_trips_max from public.app_settings where id = true), 3),\n    ''preview_only'', coalesce((select extra_moto_trips_preview_only from public.app_settings where id = true), true),');
  if v_new = v_def then raise exception 'No se encontró el bloque del máximo'; end if;
  execute v_new;
end $$;
