-- Una dirección guardada pertenece a la ciudad donde cae su punto, no a la que se estaba viendo.
-- Antes, agregar una dirección de Trinidad desde Iquique la guardaba en Iquique y mostraba sus locales.
create or replace function public.saved_address_set_zone_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_country text;
begin
  if new.latitude is not null and new.longitude is not null then
    new.zone_id:=public.service_zone_id_for_point(new.latitude,new.longitude);
    select z.country_code into v_country from public.service_zones z where z.id=new.zone_id;
    new.country_code:=coalesce(v_country,new.country_code);
  end if;
  return new;
end;
$function$;
revoke all on function public.saved_address_set_zone_v1() from public, anon, authenticated;

create or replace trigger saved_address_set_zone
before insert or update of latitude,longitude,zone_id on public.saved_addresses
for each row execute function public.saved_address_set_zone_v1();

-- Las ya guardadas: el trigger calcula su ciudad. No cambia calle, nombre ni punto.
update public.saved_addresses set zone_id=zone_id
where latitude is not null and longitude is not null
  and public.service_zone_id_for_point(latitude,longitude) is distinct from zone_id;

create or replace function public.marketplace_add_saved_address_v2(
  p_label text, p_address text, p_lat numeric default null, p_lng numeric default null,
  p_zone_id uuid default null, p_instructions text default null, p_make_default boolean default false)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid:=auth.uid();
  v_zone_id uuid;
  v_country text;
  v_row public.saved_addresses%rowtype;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;

  if nullif(trim(coalesce(p_address,'')),'') is null then
    raise exception 'Dirección requerida';
  end if;

  if p_lat is not null and p_lng is not null then
    -- Manda el punto elegido en el mapa.
    v_zone_id:=public.service_zone_id_for_point(p_lat,p_lng);
    if v_zone_id is null then
      raise exception 'Esta dirección está fuera de nuestra zona de entrega.';
    end if;
  else
    v_zone_id:=p_zone_id;
    if v_zone_id is null then
      select u.last_zone_id into v_zone_id
      from public.users u where u.id=v_uid;
    end if;
  end if;

  select z.country_code into v_country
  from public.service_zones z where z.id=v_zone_id and z.active=true;

  if v_zone_id is null or v_country is null then
    raise exception 'No se pudo determinar la zona de esta dirección';
  end if;

  if coalesce(p_make_default,false) then
    update public.saved_addresses
    set is_default=false,updated_at=now()
    where user_id=v_uid and country_code=v_country;
  end if;

  insert into public.saved_addresses(
    user_id,label,address,latitude,longitude,zone_id,country_code,
    is_default,delivery_instructions
  )
  values(
    v_uid,
    coalesce(nullif(trim(p_label),''),'Dirección'),
    trim(p_address),
    p_lat,p_lng,v_zone_id,v_country,
    coalesce(p_make_default,false),
    nullif(trim(coalesce(p_instructions,'')),'')
  )
  returning * into v_row;

  return to_jsonb(v_row);
end;
$function$;

-- Todas las direcciones del cliente con su ciudad: primero las de la ciudad que se está viendo.
create or replace function public.marketplace_saved_addresses_v2(p_zone_id uuid default null)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid:=auth.uid();
  v_zone_id uuid:=p_zone_id;
  v_result jsonb;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;

  if v_zone_id is null then
    select u.last_zone_id into v_zone_id
    from public.users u where u.id=v_uid;
  end if;

  select coalesce(jsonb_agg(to_jsonb(x)
           order by (x.zone_id is not distinct from v_zone_id) desc,x.is_default desc,x.created_at),
         '[]'::jsonb)
  into v_result
  from (
    select a.id,a.label,a.address,a.latitude,a.longitude,a.zone_id,a.country_code,
           a.is_default,a.delivery_instructions,a.created_at,z.city zone_city
    from public.saved_addresses a
    left join public.service_zones z on z.id=a.zone_id
    where a.user_id=v_uid
  ) x;

  return v_result;
end;
$function$;

-- Última defensa en Producción: no se crea un pedido para entregar en otra ciudad.
create or replace function public.marketplace_order_same_city_guard_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_zone uuid;
begin
  if new.channel is distinct from 'preview'
     and new.dropoff_latitude is not null and new.dropoff_longitude is not null then
    v_zone:=public.service_zone_id_for_point(new.dropoff_latitude,new.dropoff_longitude);
    if v_zone is not null and v_zone is distinct from new.zone_id then
      raise exception 'Tu dirección de entrega está en otra ciudad. Elige una en la ciudad del local.'
        using errcode='P0001';
    end if;
  end if;
  return new;
end;
$function$;
revoke all on function public.marketplace_order_same_city_guard_v1() from public, anon, authenticated;
create or replace trigger a2_marketplace_order_same_city
before insert on public.marketplace_orders
for each row execute function public.marketplace_order_same_city_guard_v1();
