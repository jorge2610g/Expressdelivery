-- Formas de pedir, fase A (propietario, 27-12-2026). Maqueta: flujo-pasajero/ESPECIFICACION.md §4.31.
--  * «Tú eliges tu precio» admite menos que lo sugerido, con un paso de la moneda como mínimo.
--  * «Tarifa propuesta por el conductor»: pricing_mode 'driver_offer'. La solicitud no tiene precio
--    (proposed_fare nulo) hasta que el pasajero acepta una oferta. No se guarda un precio inventado.
--  * Interruptor por alcance ride_request_modes_enabled: Prueba encendido, Producción apagado.
--    Apagado, cada función responde lo mismo que antes.
-- La fase B (sin destino, 'agreed') se suma en otra migración: amplía la restricción y la guarda.

-- Cambia solo el fragmento indicado de una función y se detiene si no aparece una sola vez.
create or replace function pg_temp.patch_fn(p_fn text, p_old text, p_new text)
returns void language plpgsql as $patch$
declare v_def text := pg_get_functiondef(('public.' || p_fn)::regprocedure);
begin
  if length(v_def) - length(replace(v_def, p_old, '')) <> length(p_old) then
    raise exception 'No se encontró una sola vez el fragmento esperado en %', p_fn;
  end if;
  execute replace(v_def, p_old, p_new);
end $patch$;

-- 1. Interruptor --------------------------------------------------------------------------------

select pg_temp.patch_fn('feature_switch_scoped_keys_v1()',
  $a$'driver_work_modes_enabled'$a$, $b$'driver_work_modes_enabled',
    'ride_request_modes_enabled'$b$);

insert into public.feature_switch_scopes(switch_key, environment, country_code, zone_id, enabled)
select 'ride_request_modes_enabled', x.env, null, null, x.on_
  from (values ('preview', true), ('production', false)) x(env, on_)
 where not exists (select 1 from public.feature_switch_scopes s
                    where s.switch_key = 'ride_request_modes_enabled' and s.environment = x.env
                      and s.country_code is null and s.zone_id is null);

create or replace function public.ride_request_modes_on_v1(p_user uuid, p_zone_id uuid, p_channel text)
returns boolean language sql stable security definer set search_path to 'public' as $function$
  select public.feature_switch_enabled_v1('ride_request_modes_enabled', p_user, p_zone_id, p_channel)
$function$;
revoke all on function public.ride_request_modes_on_v1(uuid, uuid, text) from public, anon, authenticated;

-- 2. Solicitud sin precio ------------------------------------------------------------------------

alter table public.ride_requests alter column proposed_fare drop not null;

-- La restricción viva solo admite 'fixed' y 'offer' (se creó fuera de las migraciones del repositorio).
alter table public.ride_requests drop constraint if exists ride_requests_pricing_mode_check;
alter table public.ride_requests add constraint ride_requests_pricing_mode_check
  check (pricing_mode = any (array['fixed'::text, 'offer'::text, 'driver_offer'::text]));

-- Sin precio solo mientras se busca (o si nunca se llegó a aceptar una oferta).
alter table public.ride_requests drop constraint if exists ride_requests_precio_check;
alter table public.ride_requests add constraint ride_requests_precio_check check (
  proposed_fare is not null
  or (coalesce(pricing_mode, '') = 'driver_offer'
      and status in ('searching', 'offers_received', 'cancelled', 'expired')));

-- Corre antes de los triggers de precio (orden alfabético), para revisar lo que mandó la app.
create or replace function public.ride_request_modes_guard_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_zone uuid;
begin
  if tg_op = 'UPDATE' then
    if coalesce(new.pricing_mode, '') <> 'driver_offer' and coalesce(old.pricing_mode, '') <> 'driver_offer' then
      return new;
    end if;
    if new.pricing_mode is distinct from old.pricing_mode then
      raise exception 'No se puede cambiar la forma de pedir de una solicitud';
    end if;
    if new.status in ('searching', 'offers_received') then
      if old.status not in ('searching', 'offers_received') then
        new.proposed_fare := null;  -- vuelve a buscar: el precio lo pone el próximo conductor
      elsif new.proposed_fare is not null then
        raise exception 'El precio de este viaje lo pone el conductor';
      end if;
    elsif new.status = 'driver_selected' and coalesce(new.proposed_fare, 0) <= 0 then
      raise exception 'Este viaje todavía no tiene precio: el conductor debe enviar su oferta.';
    end if;
    return new;
  end if;

  -- La copia cancelada que hace soporte al liberar un viaje conserva el precio que se aceptó.
  if coalesce(new.pricing_mode, '') <> 'driver_offer' or new.status = 'cancelled' then
    return new;
  end if;
  v_zone := coalesce(new.zone_id,
    public.service_zone_id_for_point(new.pickup_latitude::numeric, new.pickup_longitude::numeric));
  if not public.ride_request_modes_on_v1(new.passenger_id, v_zone, new.channel) then
    raise exception 'Esta forma de pedir no está disponible';
  end if;
  if new.status is distinct from 'searching' or new.proposed_fare is not null then
    raise exception 'El precio de este viaje lo pone el conductor';
  end if;
  if coalesce(new.service_mode, 'taxi') = 'parcel' or coalesce(new.merchant_courier, false)
     or new.destination_latitude is null or new.destination_longitude is null then
    raise exception 'Esta forma de pedir es solo para viajes con destino';
  end if;
  if new.benefit_coupon_code is not null or new.benefit_user_coupon_id is not null
     or coalesce(new.benefit_discount_amount, 0) > 0
     or coalesce(new.payment_method, '') = 'wallet' or coalesce(new.wallet_apply_requested, false)
     or coalesce(new.wallet_apply_amount, 0) > 0 then
    raise exception 'Este viaje no usa cupón ni billetera';
  end if;
  if new.whatsapp_preview_confirmed_fare is not null
     or exists (select 1 from public.zone_service_catalog zs
                 where zs.zone_id = v_zone and zs.service_key = new.category and zs.price_mode = 'fixed')
     or (new.scheduled_for is not null and public.feature_switch_enabled_v1(
           'scheduled_fixed_price_enabled', new.passenger_id, v_zone, new.channel)) then
    raise exception 'Este viaje es solo con precio fijo';
  end if;
  new.dispatch_style := 'bidding';
  return new;
end;
$function$;
revoke all on function public.ride_request_modes_guard_v1() from public, anon, authenticated;

drop trigger if exists a3_ride_request_modes_guard on public.ride_requests;
create trigger a3_ride_request_modes_guard before insert or update on public.ride_requests
  for each row execute function public.ride_request_modes_guard_v1();

-- 3. Funciones de precio ------------------------------------------------------------------------

-- La modalidad de la zona no convierte este viaje en ofertado ni en fijo.
select pg_temp.patch_fn('apply_service_fixed_price()',
  'if new.merchant_courier then',
  'if new.merchant_courier or coalesce(new.pricing_mode, '''') = ''driver_offer'' then');

-- Viaje adicional: es solo de precio fijo.
select pg_temp.patch_fn('guard_extra_moto_trip()',
  'if v_active = 0 then return new; end if;',
  'if v_active = 0 then return new; end if;
  if coalesce(new.pricing_mode, '''') = ''driver_offer'' then
    if new.status = ''cancelled'' then return new; end if;
    raise exception ''Mientras tienes otro viaje activo solo puedes pedir con precio fijo.'';
  end if;');

-- El recargo por lluvia no inventa un precio.
select pg_temp.patch_fn('apply_rain_surcharge()',
  'if new.service_mode = ''parcel'' or coalesce(new.merchant_courier, false) then return new; end if;',
  'if new.service_mode = ''parcel'' or coalesce(new.merchant_courier, false) then return new; end if;
  if coalesce(new.pricing_mode, '''') = ''driver_offer'' then return new; end if;');

-- Mínimo recomendado: no aplica sin precio; con el interruptor deja ofrecer menos (desde un paso).
select pg_temp.patch_fn('enforce_ride_recommended_fare_floor()',
  'new.fare_rounding_increment:=v_increment;',
  'new.fare_rounding_increment:=v_increment;
  if coalesce(new.pricing_mode,'''')=''driver_offer'' then new.currency:=v_currency; return new; end if;');
select pg_temp.patch_fn('enforce_ride_recommended_fare_floor()',
  'if new.proposed_fare is null or new.proposed_fare<v_floor then',
  'if new.proposed_fare<v_floor and new.proposed_fare>=(case when v_currency=''CLP'' then 100 else 0.50 end)
     and public.ride_request_modes_on_v1(new.passenger_id,new.zone_id,new.channel) then
    null;  -- ofrece menos que lo sugerido
  elsif new.proposed_fare is null or new.proposed_fare<v_floor then');

-- 4. Al aceptar una oferta, ese monto queda como precio del viaje ----------------------------------

select pg_temp.patch_fn('select_ride_offer(uuid)',
  'v_amount := trim(to_char(v_fare, ''FM999999990.00''));',
  'v_amount := trim(to_char(v_fare, ''FM999999990.00''));
  update public.ride_requests set proposed_fare = v_fare, status = ''driver_selected''
   where id = v_ride_id and pricing_mode = ''driver_offer'';');

-- Asignación a mano: sin precio aceptado no se asigna, salvo que el administrador escriba la tarifa.
select pg_temp.patch_fn('admin_assign_ride(uuid,uuid,numeric)',
  $a$  if v_passenger_id is null then
    raise exception 'Solicitud no disponible';
  end if;
$a$, $b$  if v_passenger_id is null then
    raise exception 'Solicitud no disponible';
  end if;

  if v_fare is null then
    raise exception 'Este viaje todavía no tiene precio: el conductor debe enviar su oferta.';
  end if;

  update public.ride_requests set proposed_fare = v_fare, status = 'driver_selected'
   where id = p_ride_request_id and pricing_mode = 'driver_offer';
$b$);
