-- WhatsApp pilot only. Never change the shared zone price_mode. All existing
-- app rides keep their current pricing and dispatch rules.
begin;

alter table public.ride_requests
  add column whatsapp_preview_confirmed_fare numeric;

create function public.quote_whatsapp_preview_fixed_v1(
  p_km numeric, p_minutes numeric,
  p_lat numeric, p_lng numeric, p_dest_lat numeric, p_dest_lng numeric
) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_zone uuid;
  v_quote jsonb;
  v_increment numeric;
  v_amount numeric;
begin
  if auth.uid() is null or not coalesce(public.is_active_audit_user(auth.uid()), false)
     or not exists (
       select 1 from public.account_runtime_bindings
       where user_id = auth.uid() and environment = 'preview'
     ) then
    raise exception 'La tarifa de WhatsApp requiere un pasajero de Prueba';
  end if;
  if p_km is null or p_km <= 0 or p_km > 100
     or p_minutes is null or p_minutes <= 0 or p_minutes > 360
     or p_lat is null or p_lng is null or p_dest_lat is null or p_dest_lng is null then
    raise exception 'Ruta no válida para la prueba';
  end if;
  select z.id into v_zone
    from public.service_zones z
    join public.zone_service_catalog s on s.zone_id = z.id
   where z.zone_key = 'iquique' and z.country_code = 'CL'
     and z.currency_code = 'CLP' and z.active
     and s.service_key = 'motorcycle' and s.enabled
     and s.passenger_visible and s.allow_fixed_price
     and z.id = public.service_zone_id_for_point(p_lat, p_lng)
     and z.id = public.service_zone_id_for_point(p_dest_lat, p_dest_lng);
  if v_zone is null then raise exception 'No hay precio fijo disponible para estos puntos de Iquique'; end if;
  v_quote := public.dynamic_pricing_quote_internal(
    'motorcycle', p_km, p_minutes, p_lat, p_lng, 'preview',
    p_dest_lat, p_dest_lng, 'fixed');
  if v_quote->>'currency' is distinct from 'CLP'
     or (v_quote->>'zone_id')::uuid is distinct from v_zone then
    raise exception 'No se pudo validar la tarifa fija de Iquique';
  end if;
  v_increment := public.fare_rounding_increment('CLP', 'preview');
  v_amount := public.fare_round_value(
    coalesce((v_quote->>'minimum_allowed_fare')::numeric, (v_quote->>'amount')::numeric),
    v_increment);
  if v_amount is null or v_amount <= 0 or v_amount > 1000000 then
    raise exception 'No hay una tarifa fija válida';
  end if;
  return jsonb_build_object('amount', v_amount, 'currency', 'CLP', 'price_mode', 'fixed');
end;
$$;
revoke all on function public.quote_whatsapp_preview_fixed_v1(numeric,numeric,numeric,numeric,numeric,numeric) from public, anon;
grant execute on function public.quote_whatsapp_preview_fixed_v1(numeric,numeric,numeric,numeric,numeric,numeric) to authenticated;

-- Preserve the existing fixed dispatch trigger and its normal algorithm.
-- Override whether to use it only for an explicitly marked, validated pilot.
-- Stop the whole migration if the baseline implementation has changed.
do $migration$
declare
  v_original text;
  v_updated text;
  v_old text := '  v_mode := coalesce(v_mode, ''offer'');';
  v_new text := $body$
  v_mode := coalesce(v_mode, 'offer');
  if new.whatsapp_preview_confirmed_fare is not null then
    if new.channel is distinct from 'preview'
       or new.passenger_id is distinct from auth.uid()
       or new.category is distinct from 'motorcycle'
       or new.service_mode is distinct from 'taxi'
       or new.status is distinct from 'searching'
       or new.payment_method is distinct from 'cash'
       or new.pricing_mode is distinct from 'fixed'
       or new.currency is distinct from 'CLP'
       or coalesce(new.wallet_apply_requested, false)
       or coalesce(new.extra_trip, false)
       or new.benefit_coupon_code is not null then
      raise exception 'Solicitud WhatsApp fuera del piloto de precio fijo';
    end if;
    v_quote := public.quote_whatsapp_preview_fixed_v1(
      new.route_distance_km, new.route_duration_minutes,
      new.pickup_latitude, new.pickup_longitude,
      new.destination_latitude, new.destination_longitude);
    if new.whatsapp_preview_confirmed_fare is distinct from (v_quote->>'amount')::numeric then
      raise exception 'La tarifa fija cambió. Revísala antes de confirmar.';
    end if;
    v_mode := 'fixed';
  end if;
$body$;
begin
  select pg_get_functiondef('public.apply_service_fixed_price()'::regprocedure) into v_original;
  if (length(v_original) - length(replace(v_original, v_old, ''))) <> length(v_old)
     or strpos(v_original, 'new.dispatch_style := ''sequential''') = 0 then
    raise exception 'El disparador de precio fijo cambió; revisar el piloto';
  end if;
  v_updated := replace(v_original, v_old, v_new);
  execute v_updated;
end;
$migration$;

create function public.guard_whatsapp_preview_fixed_v1()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'UPDATE' then
    if new.whatsapp_preview_confirmed_fare is distinct from old.whatsapp_preview_confirmed_fare then
      raise exception 'No se puede cambiar el origen de un viaje de WhatsApp';
    end if;
  end if;
  if new.whatsapp_preview_confirmed_fare is not null and (
      new.channel is distinct from 'preview'
      or new.service_mode is distinct from 'taxi'
      or coalesce(new.merchant_courier, false)
      or new.scheduled_for is not null
      or new.pricing_mode is distinct from 'fixed'
      or new.dispatch_style is distinct from 'sequential'
      or new.currency is distinct from 'CLP'
      or new.category is distinct from 'motorcycle'
      or new.proposed_fare is distinct from new.whatsapp_preview_confirmed_fare
  ) then
    raise exception 'No se guardó el viaje: cambió el precio fijo confirmado';
  end if;
  return new;
end;
$$;
revoke all on function public.guard_whatsapp_preview_fixed_v1() from public, anon, authenticated;
create trigger zzzzzzzz_guard_whatsapp_preview_fixed
  before insert or update on public.ride_requests
  for each row execute function public.guard_whatsapp_preview_fixed_v1();

commit;
