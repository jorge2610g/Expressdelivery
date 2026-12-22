-- Fondo de la barra «Tu próximo viaje es gratis» del Inicio del pasajero.
-- Se elige en el panel, por zona y entorno: azul (sin fila), Navidad o una imagen propia, con fechas.
create table if not exists public.passenger_free_trip_backgrounds (
  zone_id uuid not null references public.service_zones(id) on delete cascade,
  channel text not null check (channel in ('preview','production')),
  style text not null check (style in ('blue','christmas','image')),
  image_url text check (image_url is null or image_url ~ '^https://'),
  starts_at timestamptz,
  ends_at timestamptz,
  updated_at timestamptz not null default now(),
  updated_by uuid,
  primary key (zone_id, channel),
  check (style <> 'image' or image_url is not null),
  check (starts_at is null or ends_at is null or starts_at < ends_at)
);
alter table public.passenger_free_trip_backgrounds enable row level security;
revoke all on public.passenger_free_trip_backgrounds from public, anon, authenticated;

-- Lo que ve el pasajero: su zona y su entorno los decide el servidor.
create or replace function public.passenger_free_trip_background_v1()
returns jsonb language sql stable security definer set search_path to '' as $$
  select coalesce((
    select jsonb_build_object('style', b.style, 'image_url', b.image_url)
    from public.users u
    join public.passenger_free_trip_backgrounds b
      on b.zone_id = u.last_zone_id
     and b.channel = public.admin_user_runtime_environment(u.id)
    where u.id = auth.uid()
      and (b.starts_at is null or b.starts_at <= now())
      and (b.ends_at is null or b.ends_at > now())
  ), jsonb_build_object('style', 'blue', 'image_url', null));
$$;

-- Mismos permisos que los banners: leer con acceso a la zona, guardar con «marketplace.edit».
create or replace function public.admin_free_trip_background_get_v1(p_zone_id uuid, p_channel text)
returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare
  v_ctx jsonb := public.admin_access_context();
  v_country text;
begin
  if v_ctx->>'allowed' is distinct from 'true' or p_zone_id is null
     or p_channel is null or p_channel not in ('preview','production')
     or not public.admin_environment_allowed(p_channel) then
    raise exception 'No autorizado';
  end if;
  select z.country_code into v_country from public.service_zones z where z.id = p_zone_id;
  if not found then raise exception 'Zona no encontrada'; end if;
  if (v_ctx->>'zone_id' is not null and v_ctx->>'zone_id' <> p_zone_id::text)
     or (v_ctx->>'country_code' is not null and v_ctx->>'country_code' <> v_country) then
    raise exception 'Zona fuera de tus permisos';
  end if;
  return coalesce((
    select jsonb_build_object('style', b.style, 'image_url', b.image_url,
      'starts_at', b.starts_at, 'ends_at', b.ends_at)
    from public.passenger_free_trip_backgrounds b
    where b.zone_id = p_zone_id and b.channel = p_channel
  ), jsonb_build_object('style', 'blue'));
end $$;

create or replace function public.admin_free_trip_background_save_v1(
  p_zone_id uuid, p_channel text, p_style text, p_image_url text default null,
  p_starts_at timestamptz default null, p_ends_at timestamptz default null)
returns jsonb language plpgsql security definer set search_path to '' as $$
declare
  v_ctx jsonb;
  v_image text := nullif(btrim(coalesce(p_image_url, '')), '');
begin
  perform public.admin_require_permission('marketplace.edit', p_zone_id);
  perform public.admin_operator_assert_module('marketplace');
  v_ctx := public.admin_access_context();
  if v_ctx->>'read_only' = 'true' then raise exception 'No autorizado para cambiar el fondo'; end if;
  -- Comprueba entorno, zona y país.
  perform public.admin_free_trip_background_get_v1(p_zone_id, p_channel);
  if p_style is null or p_style not in ('blue','christmas','image') then
    raise exception 'Elige un fondo';
  end if;
  if p_style = 'image' and (v_image is null or v_image !~ '^https://') then
    raise exception 'Sube la imagen del fondo';
  end if;
  if p_starts_at >= p_ends_at then
    raise exception 'La fecha de fin debe ser posterior a la de inicio';
  end if;
  insert into public.passenger_free_trip_backgrounds as b
    (zone_id, channel, style, image_url, starts_at, ends_at, updated_at, updated_by)
  values (p_zone_id, p_channel, p_style, case when p_style = 'image' then v_image end,
    p_starts_at, p_ends_at, now(), auth.uid())
  on conflict (zone_id, channel) do update set
    style = excluded.style, image_url = excluded.image_url, starts_at = excluded.starts_at,
    ends_at = excluded.ends_at, updated_at = now(), updated_by = excluded.updated_by;
  return public.admin_free_trip_background_get_v1(p_zone_id, p_channel);
end $$;

revoke all on function public.passenger_free_trip_background_v1() from public, anon;
revoke all on function public.admin_free_trip_background_get_v1(uuid, text) from public, anon;
revoke all on function public.admin_free_trip_background_save_v1(uuid, text, text, text, timestamptz, timestamptz) from public, anon;
grant execute on function public.passenger_free_trip_background_v1() to authenticated;
grant execute on function public.admin_free_trip_background_get_v1(uuid, text) to authenticated;
grant execute on function public.admin_free_trip_background_save_v1(uuid, text, text, text, timestamptz, timestamptz) to authenticated;

-- Navidad desde ahora hasta el 6 de enero, pedido por el propietario el 2026-12-22.
insert into public.passenger_free_trip_backgrounds (zone_id, channel, style, ends_at)
select z.id, c.channel, 'christmas',
  (timestamp '2027-01-07 00:00') at time zone (case z.country_code when 'CL' then 'America/Santiago' else 'America/La_Paz' end)
from public.service_zones z cross join (values ('preview'), ('production')) c(channel)
where z.active and z.country_code in ('CL','BO')
on conflict (zone_id, channel) do nothing;
