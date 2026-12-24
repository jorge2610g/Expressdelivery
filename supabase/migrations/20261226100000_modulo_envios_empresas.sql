-- Módulo de envíos para empresas (propietario, 2026-12-24: «pasa el módulo de envíos a la app»).
-- Solo para comercios «companies». Reutiliza Envíos (moto, precio fijo, uno a uno) y
-- `marketplace_courier_requests`; no hay otro motor de asignación ni interruptor nuevo.
--
-- Dinero (C = envío, V = valor del paquete): C es la ganancia del repartidor; V nunca entra en
-- la tarifa. Las apps viejas solo leen `merchant_service_type` y `merchant_order_amount`:
--   paga la empresa, sin V   -> deliver_only           (le cobra C a la empresa al recoger)
--   paga el destinatario     -> collect, pedido 0      (cobra C al entregar)
--   paga la empresa, con V   -> collect, pedido V - C  (entrega V - C al recoger, cobra V)
--   paga el destinatario + V -> collect, pedido V      (paga V al recoger, cobra V + C)
-- Por eso, si paga la empresa, V no puede ser menor que C.
--
-- Funciones que reemplaza (partiendo de su última definición):
--   marketplace_merchant_cancel_courier  (20261124020000): canal y «empresa».
--   marketplace_courier_live_v1          (20261217130000): canal y punto de recogida del envío.
--   trip_share_private.get_shared_trip_impl (20261224110000): seguimiento de envíos.

-- 1. Columnas y tablas.
-- Datos del envío que lee el conductor (app nueva y notificación). Null = no es de una empresa.
alter table public.ride_requests
  add column if not exists merchant_shipment jsonb;
grant select (merchant_shipment) on public.ride_requests to authenticated;

alter table public.marketplace_courier_requests
  add column if not exists code_number integer,
  add column if not exists payer text check (payer is null or payer in ('company', 'recipient')),
  add column if not exists package_value numeric check (package_value is null or package_value > 0),
  add column if not exists description text,
  add column if not exists size text check (size is null or size in ('small', 'medium', 'large')),
  add column if not exists dest_reference text,
  add column if not exists dest_latitude numeric,
  add column if not exists dest_longitude numeric,
  add column if not exists origin_title text,
  add column if not exists origin_address text,
  add column if not exists origin_latitude numeric,
  add column if not exists origin_longitude numeric,
  add column if not exists origin_contact text,
  add column if not exists origin_phone text,
  add column if not exists distance_km numeric,
  add column if not exists duration_min numeric,
  add column if not exists client_id uuid;
create unique index if not exists marketplace_courier_requests_code_idx
  on public.marketplace_courier_requests(merchant_id, code_number) where code_number is not null;
create unique index if not exists marketplace_courier_requests_client_idx
  on public.marketplace_courier_requests(merchant_id, channel, client_id) where client_id is not null;
-- Fotos de cualquier envío (de empresa o pedido en la app). Las RPC están en 20261226110000.
create table if not exists public.shipment_photos (
  ride_request_id uuid primary key references public.ride_requests(id) on delete cascade,
  channel text not null,
  pickup_path text,
  pickup_at timestamptz,
  pickup_skip_reason text,
  delivery_path text,
  delivery_at timestamptz,
  delivery_skip_reason text
);
alter table public.shipment_photos enable row level security;
revoke all on table public.shipment_photos from public, anon, authenticated;
create index if not exists shipment_photos_pickup_idx
  on public.shipment_photos(pickup_path) where pickup_path is not null;
create index if not exists shipment_photos_delivery_idx
  on public.shipment_photos(delivery_path) where delivery_path is not null;

create table if not exists public.marketplace_shipment_counters (
  merchant_id uuid primary key references public.marketplace_merchants(id) on delete cascade,
  last_number integer not null default 1000
);
alter table public.marketplace_shipment_counters enable row level security;
revoke all on table public.marketplace_shipment_counters from public, anon, authenticated;

create table if not exists public.marketplace_shipment_addresses (
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references public.marketplace_merchants(id) on delete cascade,
  channel text not null check (channel in ('preview', 'production')),
  title text not null,
  address text not null,
  latitude numeric not null,
  longitude numeric not null,
  contact text,
  phone text,
  is_default boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists marketplace_shipment_addresses_merchant_idx
  on public.marketplace_shipment_addresses(merchant_id, channel, created_at);
create unique index if not exists marketplace_shipment_addresses_default_idx
  on public.marketplace_shipment_addresses(merchant_id, channel) where is_default;
alter table public.marketplace_shipment_addresses enable row level security;
revoke all on table public.marketplace_shipment_addresses from public, anon, authenticated;

-- 2. Ayudas internas (sin acceso desde la API).
create or replace function public.marketplace_shipment_merchant_internal(
  p_merchant_id uuid, p_channel text)
returns public.marketplace_merchants
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare m public.marketplace_merchants%rowtype;
begin
  perform public.marketplace_portal_role(p_merchant_id, p_channel);
  select * into m from public.marketplace_merchants where id = p_merchant_id and active;
  if m.id is null then raise exception 'Empresa no disponible'; end if;
  if m.category_key is distinct from 'companies' then
    raise exception 'Envíos solo está disponible para empresas';
  end if;
  return m;
end $$;
revoke all on function public.marketplace_shipment_merchant_internal(uuid, text)
  from public, anon, authenticated;

-- Punto de recogida: dirección guardada, otra escrita, la predeterminada o la de la empresa.
create or replace function public.marketplace_shipment_origin_internal(
  p_merchant_id uuid, p_channel text, p_origin_id uuid, p_origin jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  m public.marketplace_merchants%rowtype;
  a public.marketplace_shipment_addresses%rowtype;
  v_custom boolean := p_origin is not null and jsonb_typeof(p_origin) = 'object';
  v_title text; v_address text; v_lat numeric; v_lng numeric; v_contact text; v_phone text;
  v_zone uuid;
begin
  select * into m from public.marketplace_merchants where id = p_merchant_id;
  if p_origin_id is not null then
    select * into a from public.marketplace_shipment_addresses
     where id = p_origin_id and merchant_id = p_merchant_id and channel = p_channel;
    if a.id is null then raise exception 'La dirección de recogida ya no existe'; end if;
  elsif not v_custom then
    select * into a from public.marketplace_shipment_addresses
     where merchant_id = p_merchant_id and channel = p_channel and is_default;
  end if;
  if a.id is not null then
    v_title := a.title; v_address := a.address; v_lat := a.latitude; v_lng := a.longitude;
    v_contact := a.contact; v_phone := a.phone;
  elsif v_custom then
    v_title := 'Otra dirección';
    v_address := left(trim(coalesce(p_origin->>'address', '')), 300);
    v_lat := (p_origin->>'lat')::numeric; v_lng := (p_origin->>'lng')::numeric;
    v_contact := left(trim(coalesce(p_origin->>'contact', '')), 80);
    v_phone := trim(coalesce(p_origin->>'phone', ''));
    if length(v_address) < 3 or v_lat is null or v_lng is null
       or v_lat not between -90 and 90 or v_lng not between -180 and 180 then
      raise exception 'Elige la dirección de recogida en el mapa';
    end if;
    if length(v_contact) < 2 then raise exception 'Escribe quién entrega el paquete'; end if;
    if v_phone !~ '^\+?[0-9 ()-]{6,20}$' then
      raise exception 'Teléfono de quien entrega no válido';
    end if;
  else
    if m.latitude is null or m.longitude is null then
      raise exception 'Tu empresa no tiene una ubicación guardada. Márcala en «Perfil» o agrega una dirección de recogida.';
    end if;
    v_title := m.name; v_address := coalesce(nullif(trim(m.address), ''), m.name);
    v_lat := m.latitude; v_lng := m.longitude;
  end if;
  v_zone := public.service_zone_id_for_point(m.latitude, m.longitude);
  if v_zone is null then
    raise exception 'Tu empresa está fuera de una zona de servicio de Express.';
  end if;
  if public.service_zone_id_for_point(v_lat, v_lng) is distinct from v_zone then
    raise exception 'La recogida debe estar en la misma zona de servicio de tu empresa.';
  end if;
  return jsonb_build_object('title', v_title, 'address', v_address, 'lat', v_lat, 'lng', v_lng,
    'contact', nullif(trim(coalesce(v_contact, '')), ''),
    'phone', nullif(trim(coalesce(v_phone, '')), ''), 'zone_id', v_zone);
end $$;
revoke all on function public.marketplace_shipment_origin_internal(uuid, text, uuid, jsonb)
  from public, anon, authenticated;

-- Igual que `marketplace_courier_fee_internal`, pero desde el punto de recogida del envío.
create or replace function public.marketplace_shipment_fee_internal(
  p_merchant_id uuid, p_channel text, p_origin jsonb, p_dest_lat numeric, p_dest_lng numeric,
  p_distance_km numeric, p_duration_min numeric)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  m public.marketplace_merchants%rowtype; v_zone uuid; v_currency text;
  v_quote jsonb; v_increment numeric; v_fare numeric; v_service text;
  v_lat numeric := (p_origin->>'lat')::numeric; v_lng numeric := (p_origin->>'lng')::numeric;
begin
  select * into m from public.marketplace_merchants where id = p_merchant_id;
  v_zone := (p_origin->>'zone_id')::uuid;
  select z.currency_code into v_currency from public.service_zones z where z.id = v_zone;
  if p_dest_lat is null or p_dest_lng is null
     or p_dest_lat not between -90 and 90 or p_dest_lng not between -180 and 180 then
    raise exception 'Ubicación de entrega no válida';
  end if;
  if coalesce(p_distance_km, 0) <= 0 or p_distance_km > 80
     or p_distance_km < public.geo_distance_km(v_lat, v_lng, p_dest_lat, p_dest_lng) * 0.9 then
    raise exception 'Ruta no válida';
  end if;
  if m.courier_pricing = 'flat' and coalesce(m.courier_flat_fare, 0) > 0 then
    v_increment := public.fare_rounding_increment(v_currency, p_channel);
    return jsonb_build_object('fee', public.fare_round_value(m.courier_flat_fare, v_increment),
                              'currency', v_currency, 'pricing', 'flat');
  end if;
  v_service := case when exists (
      select 1 from public.fare_rules f
       where f.scope_type = 'zone_service' and f.zone_id = v_zone and f.active
         and f.service_key = 'parcel_moto')
    then 'parcel_moto' else 'parcel' end;
  v_quote := public.dynamic_pricing_quote_internal(v_service, p_distance_km, coalesce(p_duration_min, 0),
    v_lat, v_lng, p_channel, p_dest_lat, p_dest_lng, 'fixed');
  v_increment := public.fare_rounding_increment(coalesce(v_quote->>'currency', v_currency), p_channel);
  v_fare := public.fare_round_value(
    coalesce((v_quote->>'minimum_allowed_fare')::numeric, (v_quote->>'amount')::numeric), v_increment);
  if v_fare is null or v_fare <= 0 then raise exception 'No se pudo calcular el precio'; end if;
  return jsonb_build_object('fee', v_fare, 'currency', coalesce(v_quote->>'currency', v_currency),
                            'pricing', 'zone');
end $$;
revoke all on function public.marketplace_shipment_fee_internal(uuid, text, jsonb, numeric, numeric, numeric, numeric)
  from public, anon, authenticated;

create or replace function public.marketplace_shipment_stage_internal(
  p_ride_status text, p_reason text, p_expires timestamptz, p_trip_status text)
returns text
language sql
stable
set search_path to 'public'
as $$
  select case
    when p_trip_status = 'completed' then 'completed'
    when p_ride_status = 'cancelled' then
      case when p_reason = 'Tiempo de búsqueda vencido' then 'expired' else 'cancelled' end
    when p_ride_status = 'expired' then 'expired'
    when p_ride_status in ('searching', 'offers_received') then
      case when p_expires is not null and p_expires <= now() then 'expired' else 'searching' end
    when p_ride_status is null or p_trip_status = 'cancelled' then 'cancelled'
    when p_trip_status = 'driver_waiting' then 'driver_waiting'
    when p_trip_status in ('in_progress', 'emergency') then 'in_progress'
    when p_trip_status is not null then 'accepted'
    else 'searching' end
$$;
revoke all on function public.marketplace_shipment_stage_internal(text, text, timestamptz, text)
  from public, anon, authenticated;

-- Los envíos de una empresa con su etapa, ya en la forma «fila» que usa el portal.
create or replace function public.marketplace_shipment_rows_internal(
  p_merchant_id uuid, p_channel text)
returns table(id uuid, created_at timestamptz, stage text, fee numeric, payer text,
              completed_at timestamptz, search_text text, data jsonb)
language sql
stable
security definer
set search_path to 'public'
as $$
  select cr.id, cr.created_at, s.stage, cr.delivery_fee, cr.payer, t.completed_at,
    lower(concat_ws(' ', cr.customer_name, cr.customer_phone,
      regexp_replace(cr.customer_phone, '\D', '', 'g'), 'EN-' || cr.code_number)),
    jsonb_build_object(
      'id', cr.id, 'code', 'EN-' || cr.code_number, 'ride_request_id', cr.ride_request_id,
      'created_at', cr.created_at, 'status', r.status, 'trip_status', t.status, 'stage', s.stage,
      'recipient_name', cr.customer_name, 'recipient_phone', cr.customer_phone,
      'dest_address', cr.destination_address, 'dest_reference', cr.dest_reference,
      'description', cr.description, 'size', cr.size, 'notes', cr.notes, 'payer', cr.payer,
      'package_value', cr.package_value, 'fee', cr.delivery_fee, 'currency', cr.currency,
      'distance_km', cr.distance_km, 'ready_minutes', cr.prep_minutes,
      'origin_title', cr.origin_title,
      'driver_name', (select nullif(trim(u.full_name), '') from public.users u where u.id = t.driver_id),
      'expires_at', r.expires_at,
      'delivered_at', case when s.stage = 'completed' then t.completed_at end)
  from public.marketplace_courier_requests cr
  left join public.ride_requests r on r.id = cr.ride_request_id
  left join lateral (
    select x.status, x.driver_id, x.completed_at from public.trips x
     where x.ride_request_id = cr.ride_request_id order by x.created_at desc limit 1) t on true
  cross join lateral (
    select public.marketplace_shipment_stage_internal(
      r.status, r.cancellation_reason, r.expires_at, t.status) as stage) s
  where cr.merchant_id = p_merchant_id and cr.channel = p_channel and cr.payer is not null
$$;
revoke all on function public.marketplace_shipment_rows_internal(uuid, text)
  from public, anon, authenticated;

-- 3. RPC del portal.
create or replace function public.merchant_shipment_quote_v1(
  p_merchant_id uuid, p_channel text, p_origin_id uuid, p_origin jsonb,
  p_dest_lat numeric, p_dest_lng numeric, p_distance_km numeric, p_duration_min numeric)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare m public.marketplace_merchants%rowtype; v_origin jsonb;
begin
  m := public.marketplace_shipment_merchant_internal(p_merchant_id, p_channel);
  if m.courier_mode not in ('courier', 'both') then
    raise exception 'Envíos no está habilitado para tu empresa';
  end if;
  v_origin := public.marketplace_shipment_origin_internal(p_merchant_id, p_channel, p_origin_id, p_origin);
  return public.marketplace_shipment_fee_internal(
    p_merchant_id, p_channel, v_origin, p_dest_lat, p_dest_lng, p_distance_km, p_duration_min);
end $$;

create or replace function public.merchant_shipment_create_v1(
  p_merchant_id uuid, p_channel text, p jsonb)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  m public.marketplace_merchants%rowtype;
  v_old public.marketplace_courier_requests%rowtype;
  v_ride public.ride_requests%rowtype;
  v_origin jsonb; v_fee jsonb; v_amount numeric; v_currency text; v_cur text;
  v_client uuid; v_name text; v_phone text; v_address text; v_reference text; v_desc text;
  v_size text; v_size_label text; v_notes text; v_payer text; v_value numeric; v_ready integer;
  v_lat numeric; v_lng numeric; v_km numeric; v_min numeric;
  v_contact text; v_sender_phone text; v_collect numeric; v_type text; v_order numeric;
  v_active integer; v_number integer; v_id uuid; v_details text;
begin
  m := public.marketplace_shipment_merchant_internal(p_merchant_id, p_channel);
  v_client := nullif(p->>'client_id', '')::uuid;
  if v_client is null then raise exception 'Falta el identificador del envío'; end if;

  -- El contador se bloquea antes de mirar: dos envíos a la vez no repiten código ni
  -- pasan el máximo, y el mismo `client_id` solo crea uno.
  insert into public.marketplace_shipment_counters(merchant_id) values (p_merchant_id)
  on conflict (merchant_id) do update
    set last_number = public.marketplace_shipment_counters.last_number;
  select * into v_old from public.marketplace_courier_requests cr
   where cr.merchant_id = p_merchant_id and cr.channel = p_channel and cr.client_id = v_client;
  if v_old.id is not null then
    return jsonb_build_object('ok', true, 'id', v_old.id, 'ride_request_id', v_old.ride_request_id,
      'code', 'EN-' || v_old.code_number, 'fee', v_old.delivery_fee, 'currency', v_old.currency);
  end if;

  if m.courier_mode not in ('courier', 'both') then
    raise exception 'Envíos no está habilitado para tu empresa';
  end if;
  v_name := left(trim(coalesce(p->>'recipient_name', '')), 80);
  v_phone := trim(coalesce(p->>'recipient_phone', ''));
  v_address := left(trim(coalesce(p->>'dest_address', '')), 300);
  v_reference := nullif(left(trim(coalesce(p->>'dest_reference', '')), 200), '');
  v_desc := left(trim(coalesce(p->>'description', '')), 200);
  v_size := p->>'size';
  v_notes := nullif(left(trim(coalesce(p->>'notes', '')), 400), '');
  v_payer := p->>'payer';
  v_value := nullif(p->>'package_value', '')::numeric;
  v_ready := nullif(p->>'ready_minutes', '')::integer;
  v_lat := (p->>'dest_lat')::numeric; v_lng := (p->>'dest_lng')::numeric;
  v_km := (p->>'distance_km')::numeric; v_min := (p->>'duration_min')::numeric;

  if length(v_name) < 2 then raise exception 'Escribe el nombre del destinatario'; end if;
  if v_phone !~ '^\+?[0-9 ()-]{6,20}$' then raise exception 'Teléfono del destinatario no válido'; end if;
  if length(v_address) < 3 or v_lat is null or v_lng is null then
    raise exception 'Elige la dirección de entrega en el mapa';
  end if;
  if length(v_desc) < 2 then raise exception 'Escribe qué paquete vas a enviar'; end if;
  if v_size is null or v_size not in ('small', 'medium', 'large') then
    raise exception 'Elige el tamaño del paquete';
  end if;
  if v_payer is null or v_payer not in ('company', 'recipient') then
    raise exception 'Elige quién paga el envío';
  end if;
  if v_value is not null and v_value <= 0 then
    raise exception 'El valor del paquete debe ser mayor que cero';
  end if;
  if v_ready is null or v_ready not between 0 and 120 then
    raise exception 'Indica cuándo está listo el paquete (0 a 120 minutos)';
  end if;

  select count(*) into v_active
    from public.marketplace_courier_requests cr
    join public.ride_requests r on r.id = cr.ride_request_id
    left join lateral (
      select x.status from public.trips x where x.ride_request_id = r.id
       order by x.created_at desc limit 1) t on true
   where cr.merchant_id = p_merchant_id and cr.channel = p_channel
     and public.marketplace_shipment_stage_internal(r.status, r.cancellation_reason, r.expires_at, t.status)
         in ('searching', 'accepted', 'driver_waiting', 'in_progress');
  if v_active >= 10 then
    raise exception 'Tu empresa ya tiene 10 envíos en curso. Espera a que se completen.';
  end if;

  v_origin := public.marketplace_shipment_origin_internal(p_merchant_id, p_channel,
    nullif(p->>'origin_id', '')::uuid, p->'origin');
  v_contact := left(coalesce(v_origin->>'contact', m.name), 80);
  v_sender_phone := coalesce(v_origin->>'phone',
    (select nullif(trim(u.phone), '') from public.users u where u.id = auth.uid()));
  if v_sender_phone is null then
    raise exception 'Agrega en «Direcciones de recogida» el teléfono de quien entrega el paquete';
  end if;

  v_fee := public.marketplace_shipment_fee_internal(
    p_merchant_id, p_channel, v_origin, v_lat, v_lng, v_km, v_min);
  v_amount := (v_fee ->> 'fee')::numeric;
  v_currency := v_fee ->> 'currency';
  v_cur := public.express_push_currency_label(v_currency);
  if v_payer = 'company' and v_value is not null and v_value < v_amount then
    raise exception 'El valor del paquete no puede ser menor que el envío (%)',
      v_cur || trim(to_char(v_amount, 'FM999999990.00'));
  end if;

  -- Lo que cobra al destinatario y, para las apps viejas, el «pedido» equivalente.
  v_collect := coalesce(v_value, 0) + case when v_payer = 'recipient' then v_amount else 0 end;
  v_type := case when v_collect > 0 then 'collect' else 'deliver_only' end;
  v_order := case when v_collect > 0 then v_collect - v_amount end;

  update public.marketplace_shipment_counters set last_number = last_number + 1
   where merchant_id = p_merchant_id returning last_number into v_number;

  v_size_label := case v_size when 'small' then 'Sobre' when 'medium' then 'Pequeño' else 'Mediano' end;
  v_details := 'ENVÍO DE EMPRESA EN-' || v_number
    || E'\nAl recoger: ' || concat_ws(' y ',
         case when v_payer = 'company'
           then 'la empresa te paga el envío ' || v_cur || trim(to_char(v_amount, 'FM999999990.00')) end,
         case when v_value is not null
           then 'tú le pagas a la empresa el paquete ' || v_cur || trim(to_char(v_value, 'FM999999990.00')) end,
         case when v_payer = 'recipient' and v_value is null then 'no hay pagos' end)
    || E'\nAl entregar: ' || case when v_collect > 0
         then 'cobra al destinatario ' || v_cur || trim(to_char(v_collect, 'FM999999990.00'))
         else 'no cobres nada al destinatario' end
    || E'\nTu ganancia: ' || v_cur || trim(to_char(v_amount, 'FM999999990.00'))
    || E'\nQué es: ' || v_desc || ' (' || v_size_label || ')'
    || coalesce(E'\nReferencia: ' || v_reference, '')
    || E'\nEnvía: ' || m.name
    || E'\nDestinatario: ' || v_name
    || E'\nEl paquete estará listo en ' || v_ready || ' min'
    || coalesce(E'\nNota: ' || v_notes, '');

  perform set_config('app.runtime_channel', p_channel, true);
  insert into public.ride_requests(
    passenger_id, channel, category, service_mode, parcel_kind,
    parcel_sender_name, parcel_sender_phone, parcel_recipient_name, parcel_recipient_phone, parcel_details,
    pickup_address, pickup_latitude, pickup_longitude,
    destination_address, destination_latitude, destination_longitude,
    route_distance_km, route_duration_minutes,
    proposed_fare, base_fare, currency, payment_method, status,
    pricing_mode, dispatch_style, expires_at, merchant_courier,
    merchant_service_type, merchant_order_amount, merchant_change_for, merchant_shipment)
  values (
    auth.uid(), p_channel, 'economy', 'parcel', 'moto',
    v_contact, v_sender_phone, v_name, v_phone, v_details,
    v_origin->>'address', (v_origin->>'lat')::numeric, (v_origin->>'lng')::numeric,
    v_address, v_lat, v_lng,
    v_km, greatest(round(coalesce(v_min, 0))::int, 1),
    v_amount, v_amount, v_currency, 'cash', 'searching',
    'fixed', 'sequential', now() + interval '4 minutes', true,
    v_type, v_order, null,
    jsonb_build_object('code', 'EN-' || v_number, 'payer', v_payer, 'package_value', v_value,
      'description', v_desc, 'size', v_size, 'reference', v_reference, 'notes', v_notes,
      'ready_minutes', v_ready))
  returning * into v_ride;

  insert into public.marketplace_courier_requests(
    merchant_id, ride_request_id, created_by, channel, service_type, customer_name, customer_phone,
    destination_address, collect_amount, customer_payment, prep_minutes, notes, delivery_fee, currency,
    code_number, payer, package_value, description, size, dest_reference, dest_latitude, dest_longitude,
    origin_title, origin_address, origin_latitude, origin_longitude, origin_contact, origin_phone,
    distance_km, duration_min, client_id)
  values (p_merchant_id, v_ride.id, auth.uid(), p_channel, v_type, v_name, v_phone,
    v_address, v_order, 'cash', v_ready, v_notes, v_amount, v_currency,
    v_number, v_payer, v_value, v_desc, v_size, v_reference, v_lat, v_lng,
    v_origin->>'title', v_origin->>'address', (v_origin->>'lat')::numeric, (v_origin->>'lng')::numeric,
    v_contact, v_sender_phone, v_km, v_min, v_client)
  returning id into v_id;

  return jsonb_build_object('ok', true, 'id', v_id, 'ride_request_id', v_ride.id,
    'code', 'EN-' || v_number, 'fee', v_amount, 'currency', v_currency);
end $$;

create or replace function public.merchant_shipments_v1(
  p_merchant_id uuid, p_channel text, p_status text default null, p_search text default null,
  p_from date default null, p_to date default null, p_limit integer default 30,
  p_before timestamptz default null)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  m public.marketplace_merchants%rowtype; v_tz text;
  v_limit integer := least(greatest(coalesce(p_limit, 30), 1), 200);
  v_search text := nullif(lower(trim(coalesce(p_search, ''))), '');
  v_result jsonb;
begin
  m := public.marketplace_shipment_merchant_internal(p_merchant_id, p_channel);
  select z.timezone into v_tz from public.service_zones z
   where z.id = public.service_zone_id_for_point(m.latitude, m.longitude);
  v_tz := coalesce(v_tz, 'America/La_Paz');
  with f as (
    select x.data, x.created_at,
           row_number() over (order by x.created_at desc, x.id) as n
      from public.marketplace_shipment_rows_internal(p_merchant_id, p_channel) x
     where (p_status is null
            or (p_status = 'active' and x.stage in ('searching', 'accepted', 'driver_waiting', 'in_progress'))
            or x.stage = p_status)
       and (v_search is null or strpos(x.search_text, v_search) > 0)
       and (p_from is null or (x.created_at at time zone v_tz)::date >= p_from)
       and (p_to is null or (x.created_at at time zone v_tz)::date <= p_to)
       and (p_before is null or x.created_at < p_before)
     order by x.created_at desc, x.id
     limit v_limit + 1)
  select jsonb_build_object(
    'items', coalesce(jsonb_agg(f.data order by f.n) filter (where f.n <= v_limit), '[]'::jsonb),
    'has_more', count(*) > v_limit)
  into v_result from f;
  return v_result;
end $$;

create or replace function public.merchant_shipment_detail_v1(
  p_merchant_id uuid, p_channel text, p_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  cr public.marketplace_courier_requests%rowtype;
  r public.ride_requests%rowtype;
  t public.trips%rowtype;
  v_row jsonb; v_stage text; v_active boolean; v_driver jsonb; v_events jsonb;
  sp public.shipment_photos%rowtype;
begin
  perform public.marketplace_shipment_merchant_internal(p_merchant_id, p_channel);
  select * into cr from public.marketplace_courier_requests x
   where x.id = p_id and x.merchant_id = p_merchant_id and x.channel = p_channel and x.payer is not null;
  if cr.id is null then raise exception 'Envío no encontrado'; end if;
  select x.data, x.stage into v_row, v_stage
    from public.marketplace_shipment_rows_internal(p_merchant_id, p_channel) x where x.id = cr.id;
  select * into r from public.ride_requests where id = cr.ride_request_id;
  select * into t from public.trips x where x.ride_request_id = cr.ride_request_id
   order by x.created_at desc limit 1;
  v_active := t.id is not null and v_stage in ('accepted', 'driver_waiting', 'in_progress');

  if t.id is not null and v_stage not in ('searching', 'expired') then
    select jsonb_build_object(
        'name', nullif(trim(u.full_name), ''),
        'rating', d.rating,
        'vehicle_type', v.vehicle_type,
        'vehicle', nullif(concat_ws(' ', v.color, v.brand, v.model), ''),
        'plate', v.plate,
        'phone', case when v_active and (
             public.feature_switch_enabled_v1('call_normal_enabled', auth.uid())
             or public.feature_switch_enabled_v1('call_whatsapp_enabled', auth.uid()))
           then nullif(trim(u.phone), '') end)
      into v_driver
      from public.users u
      left join public.driver_profiles d on d.id = u.id
      left join lateral (
        select dv.vehicle_type, dv.color, dv.brand, dv.model, dv.plate from public.driver_vehicles dv
         where dv.driver_id = u.id and dv.is_active
         order by dv.created_at desc limit 1) v on true
     where u.id = t.driver_id;
  end if;

  select coalesce(jsonb_agg(jsonb_build_object('key', e.key, 'at', e.at) order by e.n), '[]'::jsonb)
    into v_events
    from (values
      (1, 'requested', cr.created_at),
      (2, 'assigned', case when v_driver is not null then t.created_at end),
      (3, 'arrived_pickup', case when v_driver is not null then
         (select min(h.created_at) from public.trip_status_history h
           where h.trip_id = t.id and h.status = 'driver_waiting') end),
      (4, 'picked_up', case when v_driver is not null then
         (select min(h.created_at) from public.trip_status_history h
           where h.trip_id = t.id and h.status = 'in_progress') end),
      (5, 'delivered', case when v_stage = 'completed' then t.completed_at end),
      (6, 'cancelled', case when v_stage in ('cancelled', 'expired')
         then coalesce(r.updated_at, r.expires_at) end)
    ) e(n, key, at)
   where e.at is not null;

  select * into sp from public.shipment_photos x where x.ride_request_id = cr.ride_request_id;
  return v_row || jsonb_build_object(
    'origin', jsonb_build_object('title', cr.origin_title, 'address', cr.origin_address,
      'lat', cr.origin_latitude, 'lng', cr.origin_longitude,
      'contact', cr.origin_contact, 'phone', cr.origin_phone),
    'dest', jsonb_build_object('address', cr.destination_address,
      'lat', cr.dest_latitude, 'lng', cr.dest_longitude, 'reference', cr.dest_reference),
    'events', v_events,
    'driver', v_driver,
    'photos', jsonb_build_object(
      'pickup', jsonb_build_object('path', sp.pickup_path, 'at', sp.pickup_at,
        'skip_reason', sp.pickup_skip_reason),
      'delivery', jsonb_build_object('path', sp.delivery_path, 'at', sp.delivery_at,
        'skip_reason', sp.delivery_skip_reason)),
    'cancel_reason', case when v_stage in ('cancelled', 'expired') then
       coalesce(r.cancellation_reason, to_jsonb(t)->>'cancellation_reason') end,
    'can_cancel', coalesce(r.status in ('searching', 'offers_received'), false),
    'can_share', v_active and exists (select 1 from public.app_settings s
       where s.id = true and coalesce(s.share_trip_enabled, true)),
    'can_chat', v_active and t.passenger_id = auth.uid(),
    'trip_id', t.id);
end $$;

create or replace function public.marketplace_shipment_address_list_internal(
  p_merchant_id uuid, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', a.id, 'title', a.title, 'address', a.address, 'lat', a.latitude, 'lng', a.longitude,
      'contact', a.contact, 'phone', a.phone, 'is_default', a.is_default)
      order by a.is_default desc, a.created_at), '[]'::jsonb)
    into v from public.marketplace_shipment_addresses a
   where a.merchant_id = p_merchant_id and a.channel = p_channel;
  -- Sin guardadas la lista va vacía: al cotizar y crear se usa la ubicación de la empresa.
  return jsonb_build_object('items', v);
end $$;
revoke all on function public.marketplace_shipment_address_list_internal(uuid, text)
  from public, anon, authenticated;

create or replace function public.merchant_shipment_addresses_v1(p_merchant_id uuid, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
begin
  perform public.marketplace_shipment_merchant_internal(p_merchant_id, p_channel);
  return public.marketplace_shipment_address_list_internal(p_merchant_id, p_channel);
end $$;

create or replace function public.merchant_shipment_address_save_v1(
  p_merchant_id uuid, p_channel text, p jsonb)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  m public.marketplace_merchants%rowtype;
  v_id uuid; v_title text; v_address text; v_lat numeric; v_lng numeric;
  v_contact text; v_phone text; v_default boolean; v_count integer;
begin
  m := public.marketplace_shipment_merchant_internal(p_merchant_id, p_channel);
  -- Un guardado a la vez por empresa: así nunca quedan dos predeterminadas.
  perform pg_advisory_xact_lock(hashtextextended('shipment_address:' || p_merchant_id || p_channel, 0));
  v_id := nullif(p->>'id', '')::uuid;
  v_title := left(trim(coalesce(p->>'title', '')), 60);
  v_address := left(trim(coalesce(p->>'address', '')), 300);
  v_lat := (p->>'lat')::numeric; v_lng := (p->>'lng')::numeric;
  v_contact := nullif(left(trim(coalesce(p->>'contact', '')), 80), '');
  v_phone := nullif(trim(coalesce(p->>'phone', '')), '');
  if length(v_title) < 2 then raise exception 'Escribe el nombre de la dirección'; end if;
  if length(v_address) < 3 or v_lat is null or v_lng is null
     or v_lat not between -90 and 90 or v_lng not between -180 and 180 then
    raise exception 'Elige la dirección en el mapa';
  end if;
  if v_phone is not null and v_phone !~ '^\+?[0-9 ()-]{6,20}$' then
    raise exception 'Teléfono de quien entrega no válido';
  end if;
  if public.service_zone_id_for_point(v_lat, v_lng) is distinct from
     public.service_zone_id_for_point(m.latitude, m.longitude)
     or public.service_zone_id_for_point(v_lat, v_lng) is null then
    raise exception 'La recogida debe estar en la misma zona de servicio de tu empresa.';
  end if;
  if v_id is not null then
    select a.is_default into v_default from public.marketplace_shipment_addresses a
     where a.id = v_id and a.merchant_id = p_merchant_id and a.channel = p_channel;
    if not found then raise exception 'La dirección ya no existe'; end if;
  end if;
  select count(*) into v_count from public.marketplace_shipment_addresses a
   where a.merchant_id = p_merchant_id and a.channel = p_channel;
  if v_id is null and v_count >= 30 then raise exception 'Tu empresa ya tiene 30 direcciones guardadas'; end if;
  -- La primera es la principal; la principal solo deja de serlo al elegir otra.
  v_default := coalesce((p->>'is_default')::boolean, false) or coalesce(v_default, false) or v_count = 0;
  if v_default then
    update public.marketplace_shipment_addresses set is_default = false
     where merchant_id = p_merchant_id and channel = p_channel and is_default;
  end if;
  if v_id is null then
    insert into public.marketplace_shipment_addresses(
      merchant_id, channel, title, address, latitude, longitude, contact, phone, is_default)
    values (p_merchant_id, p_channel, v_title, v_address, v_lat, v_lng, v_contact, v_phone, v_default);
  else
    update public.marketplace_shipment_addresses
       set title = v_title, address = v_address, latitude = v_lat, longitude = v_lng,
           contact = v_contact, phone = v_phone, is_default = v_default
     where id = v_id;
  end if;
  return public.marketplace_shipment_address_list_internal(p_merchant_id, p_channel);
end $$;

create or replace function public.merchant_shipment_address_delete_v1(
  p_merchant_id uuid, p_channel text, p_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_default boolean;
begin
  perform public.marketplace_shipment_merchant_internal(p_merchant_id, p_channel);
  perform pg_advisory_xact_lock(hashtextextended('shipment_address:' || p_merchant_id || p_channel, 0));
  delete from public.marketplace_shipment_addresses
   where id = p_id and merchant_id = p_merchant_id and channel = p_channel
  returning is_default into v_default;
  if not found then raise exception 'La dirección ya no existe'; end if;
  if v_default then
    update public.marketplace_shipment_addresses set is_default = true
     where id = (select a.id from public.marketplace_shipment_addresses a
                  where a.merchant_id = p_merchant_id and a.channel = p_channel
                  order by a.created_at limit 1);
  end if;
  return public.marketplace_shipment_address_list_internal(p_merchant_id, p_channel);
end $$;

create or replace function public.merchant_shipment_report_v1(
  p_merchant_id uuid, p_channel text, p_from date default null, p_to date default null)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  m public.marketplace_merchants%rowtype; v_zone uuid; v_tz text; v_currency text;
  v_from date; v_to date; v_totals jsonb; v_series jsonb;
begin
  m := public.marketplace_shipment_merchant_internal(p_merchant_id, p_channel);
  v_zone := public.service_zone_id_for_point(m.latitude, m.longitude);
  select z.timezone, z.currency_code into v_tz, v_currency from public.service_zones z where z.id = v_zone;
  v_tz := coalesce(v_tz, 'America/La_Paz');
  v_to := coalesce(p_to, (now() at time zone v_tz)::date);
  v_from := coalesce(p_from, v_to - 29);
  if v_from > v_to or v_to - v_from > 366 then raise exception 'Periodo no válido (máximo un año)'; end if;

  select jsonb_build_object(
      'shipments', count(*),
      'delivered', count(*) filter (where x.stage = 'completed'),
      'cancelled', count(*) filter (where x.stage = 'cancelled'),
      'no_driver', count(*) filter (where x.stage = 'expired'),
      'spend', coalesce(sum(x.fee) filter (where x.stage = 'completed' and x.payer = 'company'), 0),
      'avg_delivery_minutes', round((avg(extract(epoch from (x.completed_at - x.created_at)) / 60)
         filter (where x.stage = 'completed'))::numeric),
      'completed_pct', coalesce(round(100.0 * count(*) filter (where x.stage = 'completed')
         / nullif(count(*) filter (where x.stage in ('completed', 'cancelled', 'expired')), 0)), 0))
    into v_totals
    from public.marketplace_shipment_rows_internal(p_merchant_id, p_channel) x
   where (x.created_at at time zone v_tz)::date between v_from and v_to;

  select jsonb_agg(jsonb_build_object('day', to_char(d.day, 'YYYY-MM-DD'),
           'shipments', coalesce(c.n, 0)) order by d.day)
    into v_series
    from (select v_from + i as day from generate_series(0, v_to - v_from) i) d
    left join (
      select (x.created_at at time zone v_tz)::date as day, count(*) as n
        from public.marketplace_shipment_rows_internal(p_merchant_id, p_channel) x
       group by 1) c on c.day = d.day;

  return jsonb_build_object('currency', v_currency, 'totals', v_totals, 'series', v_series);
end $$;

do $$
declare v_fn text;
begin
  foreach v_fn in array array[
    'public.merchant_shipment_quote_v1(uuid,text,uuid,jsonb,numeric,numeric,numeric,numeric)',
    'public.merchant_shipment_create_v1(uuid,text,jsonb)',
    'public.merchant_shipments_v1(uuid,text,text,text,date,date,integer,timestamptz)',
    'public.merchant_shipment_detail_v1(uuid,text,uuid)',
    'public.merchant_shipment_addresses_v1(uuid,text)',
    'public.merchant_shipment_address_save_v1(uuid,text,jsonb)',
    'public.merchant_shipment_address_delete_v1(uuid,text,uuid)',
    'public.merchant_shipment_report_v1(uuid,text,date,date)'
  ] loop
    execute format('revoke all on function %s from public, anon', v_fn);
    execute format('grant execute on function %s to authenticated', v_fn);
  end loop;
end $$;

-- 4. Cancelar y mapa en vivo: ahora también exigen el canal de la solicitud.
create or replace function public.marketplace_merchant_cancel_courier(
  p_merchant_id uuid, p_channel text, p_request_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_ride uuid; v_status text;
begin
  perform public.marketplace_portal_role(p_merchant_id, p_channel);
  select cr.ride_request_id into v_ride from public.marketplace_courier_requests cr
   where cr.id = p_request_id and cr.merchant_id = p_merchant_id and cr.channel = p_channel;
  if v_ride is null then raise exception 'Solicitud no encontrada'; end if;
  select status into v_status from public.ride_requests where id = v_ride for update;
  if v_status not in ('searching', 'offers_received') then
    raise exception 'Esta solicitud ya tiene un repartidor o terminó. Contacta a soporte si necesitas cancelarla.';
  end if;
  update public.ride_requests
     set status = 'cancelled', updated_at = now(),
         cancellation_reason = case when exists (
             select 1 from public.marketplace_merchants m
              where m.id = p_merchant_id and m.category_key = 'companies')
           then 'Cancelado por la empresa' else 'Cancelado por el restaurante' end
   where id = v_ride;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.marketplace_merchant_cancel_courier(uuid, text, uuid) from public, anon;
grant execute on function public.marketplace_merchant_cancel_courier(uuid, text, uuid) to authenticated;

create or replace function public.marketplace_courier_live_v1(
  p_merchant_id uuid, p_ride_request_id uuid, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_trip public.trips%rowtype;
  v_ride public.ride_requests%rowtype;
  v_m public.marketplace_merchants%rowtype;
  v_drv public.driver_profiles%rowtype;
  v_u public.users%rowtype;
begin
  if not public.marketplace_courier_live_enabled_v1(p_merchant_id, p_channel) then
    return jsonb_build_object('feature_enabled', false, 'active', false);
  end if;
  if not exists (select 1 from public.marketplace_courier_requests cr
                  where cr.merchant_id = p_merchant_id and cr.ride_request_id = p_ride_request_id
                    and cr.channel = p_channel) then
    raise exception 'No autorizado';
  end if;
  select * into v_trip from public.trips t
   where t.ride_request_id = p_ride_request_id order by t.created_at desc limit 1;
  if not found or v_trip.status in ('completed', 'cancelled') or v_trip.driver_id is null then
    return jsonb_build_object('feature_enabled', true, 'active', false,
                              'trip_status', v_trip.status);
  end if;
  select * into v_ride from public.ride_requests where id = p_ride_request_id;
  select * into v_m from public.marketplace_merchants where id = p_merchant_id;
  select * into v_drv from public.driver_profiles where id = v_trip.driver_id;
  select * into v_u from public.users where id = v_trip.driver_id;
  return jsonb_build_object(
    'feature_enabled', true, 'active', true,
    'trip_id', v_trip.id, 'trip_status', v_trip.status,
    'can_chat', (v_trip.passenger_id = auth.uid()),
    'driver_name', nullif(trim(v_u.full_name), ''),
    'driver_rating', v_drv.rating,
    'vehicle_type', (select dv.vehicle_type from public.driver_vehicles dv
                      where dv.driver_id = v_trip.driver_id and dv.is_active
                      order by dv.created_at desc limit 1),
    'driver_latitude', v_drv.latitude, 'driver_longitude', v_drv.longitude,
    'driver_heading', v_drv.heading_degrees, 'driver_updated_at', v_drv.location_updated_at,
    -- En un envío de empresa se recoge en el punto elegido, no en el local.
    'store_latitude', case when v_ride.merchant_shipment is not null then v_ride.pickup_latitude
                           else coalesce(v_m.latitude, v_ride.pickup_latitude) end,
    'store_longitude', case when v_ride.merchant_shipment is not null then v_ride.pickup_longitude
                            else coalesce(v_m.longitude, v_ride.pickup_longitude) end,
    'destination_latitude', v_ride.destination_latitude,
    'destination_longitude', v_ride.destination_longitude);
end $$;
revoke all on function public.marketplace_courier_live_v1(uuid, uuid, text) from public, anon;
grant execute on function public.marketplace_courier_live_v1(uuid, uuid, text) to authenticated;

-- 5. Seguimiento público. Viajes y pedidos, igual que antes; un envío de empresa devuelve lo que
--    necesita quien recibe (sin teléfonos ni el desglose del dinero).
create or replace function trip_share_private.get_shared_trip_impl(
  p_token text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_hash text;
  v_row record;
  v_is_active boolean;
  v_courier jsonb := '{}'::jsonb;
  v_merchant text;
  v_proof boolean;
  v_recipient text;
  v_fee numeric;
  v_currency text;
  v_collect numeric;
begin
  if p_token is null or p_token !~ '^[0-9a-fA-F]{64}$' then
    return jsonb_build_object(
      'ok', false,
      'active', false,
      'reason', 'invalid'
    );
  end if;

  v_hash := encode(
    extensions.digest(lower(p_token), 'sha256'),
    'hex'
  );

  select
    l.expires_at,
    t.status,
    t.completed_at,
    t.ride_request_id,
    r.merchant_courier,
    r.merchant_shipment,
    r.service_mode,
    r.parcel_sender_name,
    r.pickup_address,
    r.pickup_latitude,
    r.pickup_longitude,
    r.destination_address,
    r.destination_latitude,
    r.destination_longitude,
    coalesce(nullif(trim(du.full_name), ''), 'Conductor Express') as driver_name,
    dp.latitude as driver_latitude,
    dp.longitude as driver_longitude,
    dp.location_updated_at,
    dv.brand as vehicle_brand,
    dv.model as vehicle_model,
    dv.color as vehicle_color,
    dv.plate as vehicle_plate
  into v_row
  from public.trip_share_links l
  join public.trips t on t.id = l.trip_id
  join public.ride_requests r on r.id = t.ride_request_id
  join public.driver_profiles dp on dp.id = t.driver_id
  join public.users du on du.id = t.driver_id
  left join lateral (
    select
      v.brand,
      v.model,
      v.color,
      v.plate
    from public.driver_vehicles v
    where v.driver_id = t.driver_id
      and v.is_active = true
    order by v.updated_at desc, v.created_at desc
    limit 1
  ) dv on true
  where l.token_hash = v_hash
    and l.revoked_at is null
  limit 1;

  if not found then
    return jsonb_build_object(
      'ok', false,
      'active', false,
      'reason', 'invalid'
    );
  end if;

  if v_row.expires_at <= now() then
    return jsonb_build_object(
      'ok', true,
      'active', false,
      'reason', 'expired'
    );
  end if;

  v_is_active := v_row.status in (
    'driver_assigned',
    'driver_arriving',
    'driver_waiting',
    'in_progress',
    'emergency'
  );

  if v_row.merchant_shipment is not null then
    select m.name, exists (select 1 from public.shipment_photos sp
             where sp.ride_request_id = v_row.ride_request_id and sp.delivery_path is not null), cr.customer_name, cr.delivery_fee, cr.currency,
           coalesce(cr.package_value, 0) + case when cr.payer = 'recipient' then cr.delivery_fee else 0 end
      into v_merchant, v_proof, v_recipient, v_fee, v_currency, v_collect
      from public.marketplace_courier_requests cr
      join public.marketplace_merchants m on m.id = cr.merchant_id
     where cr.ride_request_id = v_row.ride_request_id
     limit 1;
    return jsonb_strip_nulls(jsonb_build_object(
      'ok', true,
      'active', v_is_active,
      'reason', case when not v_is_active then 'ended' end,
      'status', v_row.status,
      'kind', 'courier',
      'shipment', true,
      'merchant_name', v_merchant,
      'recipient_name', v_recipient,
      'collect_amount', case when v_collect > 0 then v_collect end,
      'currency', v_currency,
      -- Solo nombre e inicial del repartidor.
      'driver_name', split_part(v_row.driver_name, ' ', 1) || coalesce(
         ' ' || nullif(left(split_part(v_row.driver_name, ' ', 2), 1), '') || '.', ''),
      'vehicle', jsonb_strip_nulls(jsonb_build_object(
        'brand', v_row.vehicle_brand, 'model', v_row.vehicle_model,
        'color', v_row.vehicle_color, 'plate', v_row.vehicle_plate)),
      'driver_location', case when v_is_active then jsonb_strip_nulls(jsonb_build_object(
        'latitude', v_row.driver_latitude, 'longitude', v_row.driver_longitude,
        'updated_at', v_row.location_updated_at)) end,
      'pickup', jsonb_strip_nulls(jsonb_build_object(
        'latitude', v_row.pickup_latitude, 'longitude', v_row.pickup_longitude)),
      'destination', jsonb_strip_nulls(jsonb_build_object(
        'address', v_row.destination_address,
        'latitude', v_row.destination_latitude, 'longitude', v_row.destination_longitude)),
      'delivered_at', case when v_row.status = 'completed' then v_row.completed_at end,
      'has_proof', v_row.status = 'completed' and v_proof
    ));
  end if;

  -- Repartidor pedido por un comercio: la página habla del pedido, no de un viaje.
  if v_row.merchant_courier then
    v_courier := jsonb_build_object(
      'kind', 'courier', 'merchant_name', v_row.parcel_sender_name);
  end if;

  if not v_is_active then
    return jsonb_build_object(
      'ok', true,
      'active', false,
      'reason', 'ended',
      'status', v_row.status
    ) || v_courier
    -- Envío pedido en la app: quien lo recibe ve la foto de entrega al terminar.
    || case when v_row.service_mode = 'parcel' and not coalesce(v_row.merchant_courier, false)
          and v_row.status = 'completed' and exists (select 1 from public.shipment_photos sp
            where sp.ride_request_id = v_row.ride_request_id and sp.delivery_path is not null)
        then jsonb_build_object('has_proof', true, 'delivered_at', v_row.completed_at)
        else '{}'::jsonb end;
  end if;

  return jsonb_build_object(
    'ok', true,
    'active', true,
    'status', v_row.status,
    'driver_name', v_row.driver_name,
    'vehicle', jsonb_strip_nulls(
      jsonb_build_object(
        'brand', v_row.vehicle_brand,
        'model', v_row.vehicle_model,
        'color', v_row.vehicle_color,
        'plate', v_row.vehicle_plate
      )
    ),
    'driver_location', jsonb_strip_nulls(
      jsonb_build_object(
        'latitude', v_row.driver_latitude,
        'longitude', v_row.driver_longitude,
        'updated_at', v_row.location_updated_at
      )
    ),
    'pickup', jsonb_strip_nulls(
      jsonb_build_object(
        'address', v_row.pickup_address,
        'latitude', v_row.pickup_latitude,
        'longitude', v_row.pickup_longitude
      )
    ),
    'destination', jsonb_strip_nulls(
      jsonb_build_object(
        'address', v_row.destination_address,
        'latitude', v_row.destination_latitude,
        'longitude', v_row.destination_longitude
      )
    )
  ) || v_courier;
end;
$$;
