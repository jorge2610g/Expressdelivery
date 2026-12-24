-- Fotos de recogida y de entrega de TODO envío (`service_mode = 'parcel'`), de empresa o pedido
-- en la app (propietario, 2026-12-24). No en viajes, fletes ni solicitudes de restaurante.
-- El servidor no las exige (las apps viejas deben terminar) y hace cumplir quién ve cada una:
--   empresa (sus envíos) y administrador con permiso: las dos;
--   pasajero que pidió el envío y destinatario del enlace: solo la de entrega, al terminar.
-- Requiere 20261226100000 (tabla `shipment_photos` y `ride_requests.merchant_shipment`).

-- 1. El conductor.
create or replace function public.driver_shipment_photo_v1(
  p_trip_id uuid, p_stage text, p_path text default null, p_skip_reason text default null)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_trip public.trips%rowtype;
  v_path text := nullif(trim(coalesce(p_path, '')), '');
  v_reason text := nullif(left(trim(coalesce(p_skip_reason, '')), 200), '');
begin
  if auth.uid() is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  if p_stage is null or p_stage not in ('pickup', 'delivery') then raise exception 'Etapa no válida'; end if;
  select * into v_trip from public.trips where id = p_trip_id for update;
  if v_trip.id is null or v_trip.driver_id is distinct from auth.uid()
     or public.admin_user_runtime_environment(auth.uid()) is distinct from v_trip.channel then
    raise exception 'No autorizado';
  end if;
  if not exists (select 1 from public.ride_requests r
                  where r.id = v_trip.ride_request_id and r.channel = v_trip.channel
                    and r.service_mode = 'parcel'
                    and (not coalesce(r.merchant_courier, false) or r.merchant_shipment is not null)) then
    raise exception 'Este viaje no es un envío';
  end if;

  if p_stage = 'pickup' then
    if v_trip.status not in ('driver_assigned', 'driver_arriving', 'driver_waiting') then
      raise exception 'La foto de recogida ya no se puede cambiar';
    end if;
  elsif not (v_trip.status in ('in_progress', 'emergency')
      -- Si la red falló: poco después de terminar, solo cuando no quedó foto.
      or (v_trip.status = 'completed' and v_trip.completed_at > now() - interval '30 minutes'
          and not exists (select 1 from public.shipment_photos sp
            where sp.ride_request_id = v_trip.ride_request_id and sp.delivery_path is not null))) then
    raise exception 'La foto de entrega ya no se puede cambiar';
  end if;

  if v_path is null then
    if v_reason is null then raise exception 'Indica por qué no puedes tomar la foto'; end if;
  -- Tiene que ser de este conductor y de este viaje, y existir en el bucket.
  elsif strpos(v_path, auth.uid()::text || '/shipment-proof/' || p_trip_id::text || '-' || p_stage || '-') <> 1
     or not exists (select 1 from storage.objects o
                     where o.bucket_id = 'parcel-evidence' and o.name = v_path) then
    raise exception 'La foto no es válida';
  end if;

  insert into public.shipment_photos(ride_request_id, channel)
  values (v_trip.ride_request_id, v_trip.channel)
  on conflict (ride_request_id) do nothing;
  -- Un motivo nunca borra una foto ya guardada.
  if p_stage = 'pickup' then
    update public.shipment_photos
       set pickup_path = coalesce(v_path, pickup_path), pickup_at = now(),
           pickup_skip_reason = case when v_path is null then v_reason end
     where ride_request_id = v_trip.ride_request_id and (v_path is not null or pickup_path is null);
  else
    update public.shipment_photos
       set delivery_path = coalesce(v_path, delivery_path), delivery_at = now(),
           delivery_skip_reason = case when v_path is null then v_reason end
     where ride_request_id = v_trip.ride_request_id and (v_path is not null or delivery_path is null);
  end if;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.driver_shipment_photo_v1(uuid, text, text, text) from public, anon;
grant execute on function public.driver_shipment_photo_v1(uuid, text, text, text) to authenticated;

-- 2. El panel: mismo permiso, zona y entorno que ver el servicio en «Pedidos y viajes».
create or replace function public.shipment_photo_admin_ok_internal(p_channel text, p_zone uuid)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce(public.admin_environment_allowed(p_channel), false) and (
    coalesce(public.admin_can('trips.view', p_zone), false)
    or exists (select 1 from public.admin_users a join public.users u on u.id = a.user_id
                where a.user_id = auth.uid() and a.active and u.account_status = 'active'
                  and a.access_role = 'zone_monitor' and a.zone_id = p_zone))
$$;
revoke all on function public.shipment_photo_admin_ok_internal(text, uuid) from public, anon, authenticated;

create or replace function public.admin_shipment_photos_v1(p_channel text, p_ride_request_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_channel text := public.admin_assert_environment(p_channel);
  r public.ride_requests%rowtype;
  sp public.shipment_photos%rowtype;
begin
  select * into r from public.ride_requests x
   where x.id = p_ride_request_id and x.channel = v_channel and x.service_mode = 'parcel';
  if r.id is null or not public.shipment_photo_admin_ok_internal(v_channel, r.zone_id) then
    raise exception 'No autorizado';
  end if;
  -- El repartidor que pide un restaurante también es «parcel», pero no lleva fotos.
  if coalesce(r.merchant_courier, false) and r.merchant_shipment is null then return null; end if;
  select * into sp from public.shipment_photos x where x.ride_request_id = r.id;
  return jsonb_build_object(
    'pickup', jsonb_build_object('path', sp.pickup_path, 'at', sp.pickup_at,
      'skip_reason', sp.pickup_skip_reason),
    'delivery', jsonb_build_object('path', sp.delivery_path, 'at', sp.delivery_at,
      'skip_reason', sp.delivery_skip_reason),
    'driver_name', (select u.full_name from public.trips t join public.users u on u.id = t.driver_id
                     where t.ride_request_id = r.id order by t.created_at desc limit 1));
end $$;
revoke all on function public.admin_shipment_photos_v1(text, uuid) from public, anon;
grant execute on function public.admin_shipment_photos_v1(text, uuid) to authenticated;

-- 3. El pasajero que pidió el envío: solo la de entrega y solo si terminó.
create or replace function public.my_shipment_delivery_photo_v1(p_trip_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_trip public.trips%rowtype; sp public.shipment_photos%rowtype;
begin
  if auth.uid() is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  select * into v_trip from public.trips where id = p_trip_id;
  if v_trip.id is null or v_trip.passenger_id is distinct from auth.uid()
     or public.admin_user_runtime_environment(auth.uid()) is distinct from v_trip.channel then
    raise exception 'No autorizado';
  end if;
  if v_trip.status = 'completed' then
    select * into sp from public.shipment_photos x where x.ride_request_id = v_trip.ride_request_id;
  end if;
  return jsonb_build_object('path', sp.delivery_path,
    'at', case when sp.delivery_path is not null then sp.delivery_at end);
end $$;
revoke all on function public.my_shipment_delivery_photo_v1(uuid) from public, anon;
grant execute on function public.my_shipment_delivery_photo_v1(uuid) to authenticated;

-- 4. Lectura de los archivos en `parcel-evidence` (el conductor ya lee su propia carpeta).
create or replace function public.shipment_photo_readable_v1(p_path text)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select exists (
    select 1 from public.shipment_photos sp
    join public.ride_requests r on r.id = sp.ride_request_id
   where (sp.pickup_path = p_path or sp.delivery_path = p_path)
     and (
       public.shipment_photo_admin_ok_internal(r.channel, r.zone_id)
       or exists (
         select 1 from public.marketplace_courier_requests cr
         join public.marketplace_merchants m on m.id = cr.merchant_id and m.active
         join public.marketplace_merchant_users mu
           on mu.merchant_id = cr.merchant_id and mu.user_id = auth.uid() and mu.active
         join public.account_runtime_bindings b
           on b.user_id = mu.user_id and b.environment = cr.channel
        where cr.ride_request_id = r.id and cr.payer is not null)
       or (sp.delivery_path = p_path and r.passenger_id = auth.uid()
         and public.is_account_active()
         and public.admin_user_runtime_environment(auth.uid()) = r.channel
         and exists (select 1 from public.trips t
                      where t.ride_request_id = r.id and t.status = 'completed'))))
$$;
revoke all on function public.shipment_photo_readable_v1(text) from public, anon;
grant execute on function public.shipment_photo_readable_v1(text) to authenticated;

drop policy if exists parcel_evidence_shipment_read on storage.objects;
create policy parcel_evidence_shipment_read on storage.objects
  for select to authenticated using (
    bucket_id = 'parcel-evidence' and public.shipment_photo_readable_v1(name));

-- 5. Ruta de la foto de entrega (la de recogida no) para quien tiene un enlace vigente.
--    Solo la usa la Edge `shipment-proof`.
create or replace function public.shared_shipment_proof_path_v1(p_token text)
returns text
language sql
stable
security definer
set search_path to ''
as $$
  select sp.delivery_path
    from public.trip_share_links l
    join public.trips t on t.id = l.trip_id and t.status = 'completed'
    join public.shipment_photos sp
      on sp.ride_request_id = t.ride_request_id and sp.channel = t.channel
   where p_token ~ '^[0-9a-fA-F]{64}$'
     and l.token_hash = encode(extensions.digest(lower(p_token), 'sha256'), 'hex')
     and l.revoked_at is null and l.expires_at > now()
   limit 1
$$;
revoke all on function public.shared_shipment_proof_path_v1(text) from public, anon, authenticated;
grant execute on function public.shared_shipment_proof_path_v1(text) to service_role;
