-- «Muy pronto» por servicio y por zona (pedido del propietario, 2026-12-08).
-- Cada servicio de la zona puede mostrarse tachado con «Muy pronto». Se guarda
-- en zone_service_catalog.coming_soon (por zona, apagado por defecto) y se
-- cambia desde Servicios en el panel. Reemplaza a los dos interruptores sueltos
-- «Auto · Muy pronto» y «Motocar · Muy pronto» (que se derivan de esta marca para
-- que las apps ya instaladas sigan mostrando sus tarjetas).

alter table public.zone_service_catalog
  add column if not exists coming_soon boolean not null default false;

-- Motocar como servicio del catálogo. Entra apagado en todos los niveles: el
-- disparador de siembra crea sus filas por zona con enabled=false y
-- passenger_visible=false, así que nadie puede pedirlo ni verlo como activo.
insert into public.service_catalog(
  service_key, name, description, icon_key, vehicle_type, enabled,
  allow_bidding, allow_fixed_price, sort_order, passenger_visible,
  driver_visible, scheduled_enabled
) values (
  'motocar', 'Motocar', 'Viaje en motocar', 'local_taxi', 'motocar', false,
  true, true, 30, false, false, false
) on conflict (service_key) do nothing;

-- Lista de servicios del panel: incluye la marca.
create or replace function public.admin_zone_service_list(p_zone_id uuid)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
begin
  p_zone_id := public.admin_scope_zone(p_zone_id);
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
          'id',s.id,'service_key',s.service_key,'name',s.name,'description',s.description,
          'icon_key',s.icon_key,'vehicle_type',s.vehicle_type,
          'enabled',coalesce(zs.enabled,false),
          'passenger_visible',coalesce(zs.passenger_visible,false),
          'driver_visible',coalesce(zs.driver_visible,false),
          'allow_bidding',coalesce(zs.allow_bidding,s.allow_bidding),
          'allow_fixed_price',coalesce(zs.allow_fixed_price,s.allow_fixed_price),
          'scheduled_enabled',coalesce(zs.scheduled_enabled,s.scheduled_enabled),
          'sort_order',coalesce(zs.sort_order,s.sort_order),
          'price_mode',coalesce(zs.price_mode,'offer'),
          'coming_soon',coalesce(zs.coming_soon,false),
          'zone_id',p_zone_id
        ) order by coalesce(zs.sort_order,s.sort_order),s.name), '[]'::jsonb)
    from public.service_catalog s
    left join public.zone_service_catalog zs on zs.service_key=s.service_key and zs.zone_id=p_zone_id
  );
end; $function$;

-- Cambio de la marca desde el panel (misma guarda que el tipo de precio).
create or replace function public.admin_set_zone_service_coming_soon_v1(
  p_zone_id uuid, p_service_key text, p_coming_soon boolean)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_old boolean;
begin
  perform public.admin_assert_environment('production');
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  p_zone_id := public.admin_scope_zone(p_zone_id);
  select coming_soon into v_old from public.zone_service_catalog
    where zone_id=p_zone_id and service_key=p_service_key for update;
  if not found then raise exception 'El servicio no está configurado en esta zona'; end if;
  update public.zone_service_catalog
    set coming_soon=coalesce(p_coming_soon,false), updated_at=now()
    where zone_id=p_zone_id and service_key=p_service_key;
  perform public.admin_log_action('zone_service_coming_soon','zone_service',
    p_zone_id::text||':'||p_service_key,
    jsonb_build_object('zone_id',p_zone_id,'service_key',p_service_key,
      'from',v_old,'to',coalesce(p_coming_soon,false)));
  return jsonb_build_object('ok',true,'coming_soon',coalesce(p_coming_soon,false));
end; $function$;
revoke all on function public.admin_set_zone_service_coming_soon_v1(uuid,text,boolean) from public, anon;
grant execute on function public.admin_set_zone_service_coming_soon_v1(uuid,text,boolean) to authenticated;

-- Grupo de un servicio, igual que _rideGroupKey de la app.
create or replace function public.service_group_v1(p_key text, p_vehicle text)
returns text
language sql
immutable
as $$
  select case
    when p_key like 'motorcycle%' or p_vehicle = 'motorcycle' then 'moto'
    when p_key like '%motocar%' or p_vehicle in ('motocar','mototaxi') then 'motocar'
    when p_key = 'carga' or p_vehicle in ('cargo','truck') then 'carga'
    else 'auto'
  end
$$;

-- ¿El grupo está «Muy pronto» en la zona? Sí cuando tiene algún servicio
-- marcado y ninguno que se pueda pedir. Compatibilidad con las apps ya
-- instaladas, que leen auto_coming_soon_enabled y motocar_coming_soon_enabled.
create or replace function public.service_group_soon_v1(p_zone uuid, p_group text, p_env text)
returns boolean
language sql
stable security definer
set search_path to 'public'
as $$
  with rows as (
    select zs.coming_soon, zs.enabled, zs.passenger_visible,
           public.service_group_v1(s.service_key, s.vehicle_type) g
    from public.zone_service_catalog zs
    join public.service_catalog s on s.service_key = zs.service_key
    where zs.zone_id = p_zone
      and zs.service_key not like 'parcel%' and zs.service_key <> 'delivery'
      and (not zs.preview_only or p_env = 'preview')
  )
  select coalesce(bool_or(coming_soon) filter (where g = p_group), false)
     and not coalesce(bool_or(enabled and passenger_visible and not coming_soon)
                      filter (where g = p_group), false)
  from rows
$$;

-- Los dos interruptores viejos se derivan de la marca por servicio.
create or replace function public.feature_switch_enabled_v1(
  p_key text, p_user uuid default auth.uid(), p_zone uuid default null::uuid,
  p_env text default null::text)
returns boolean
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare v_env text; v_zone uuid; v_country text; v_val boolean;
begin
  if p_key is null or not (p_key = any(public.feature_switch_scoped_keys_v1())) then return false; end if;
  v_env := coalesce(p_env, public.feature_switch_env_v1(p_user));
  v_zone := coalesce(p_zone, public.feature_switch_zone_v1(p_user));
  if p_key in ('auto_coming_soon_enabled','motocar_coming_soon_enabled') then
    if v_zone is null then return false; end if;
    return public.service_group_soon_v1(
      v_zone, case when p_key like 'auto%' then 'auto' else 'motocar' end, v_env);
  end if;
  select z.country_code into v_country from public.service_zones z where z.id = v_zone;
  if v_zone is not null then
    select s.enabled into v_val from public.feature_switch_scopes s
      where s.switch_key = p_key and s.environment = v_env and s.zone_id = v_zone limit 1;
    if found then return v_val; end if;
  end if;
  if v_country is not null then
    select s.enabled into v_val from public.feature_switch_scopes s
      where s.switch_key = p_key and s.environment = v_env and s.zone_id is null
        and s.country_code = v_country limit 1;
    if found then return v_val; end if;
  end if;
  select s.enabled into v_val from public.feature_switch_scopes s
    where s.switch_key = p_key and s.environment = v_env and s.zone_id is null
      and s.country_code is null limit 1;
  return coalesce(v_val, false);
end $function$;

-- El contexto de zona para el pasajero: los servicios marcados salen de
-- «services» (no se pueden pedir) y van en una lista nueva «coming_soon».
-- Con ningún servicio marcado la respuesta es idéntica a la anterior.
create or replace function public.app_zone_context(p_lat numeric, p_lng numeric, p_for text default 'passenger'::text)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare
  v_zone_id uuid;
  v_zone jsonb;
  v_services jsonb := '[]'::jsonb;
  v_soon jsonb := '[]'::jsonb;
  v_subscription jsonb := null;
begin
  if auth.uid() is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;

  v_zone_id := public.service_zone_id_for_point(p_lat,p_lng);

  if v_zone_id is null then
    return jsonb_build_object(
      'inside_coverage',false,
      'availability_code','service_not_available',
      'availability_message','Express todavía no está disponible en esta zona.',
      'zone',null,
      'services','[]'::jsonb,
      'subscription',null,
      'payment',null
    );
  end if;

  select jsonb_build_object(
    'id',z.id,
    'zone_key',z.zone_key,
    'name',z.name,
    'city',z.city,
    'country',z.country,
    'country_code',z.country_code,
    'currency_code',z.currency_code,
    'center_latitude',z.center_latitude,
    'center_longitude',z.center_longitude,
    'radius_km',z.radius_km,
    'payment_provider',z.payment_provider,
    'payment_enabled',z.payment_enabled
  )
  into v_zone
  from public.service_zones z
  where z.id=v_zone_id;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'service_key',s.service_key,
        'name',s.name,
        'description',s.description,
        'icon_key',s.icon_key,
        'vehicle_type',coalesce(s.vehicle_type,'car'),
        'enabled',zs.enabled,
        'passenger_visible',zs.passenger_visible,
        'driver_visible',zs.driver_visible,
        'allow_bidding',zs.allow_bidding,
        'allow_fixed_price',zs.allow_fixed_price,
        'scheduled_enabled',zs.scheduled_enabled,
        'sort_order',zs.sort_order,
        'fare_rule',public.effective_fare_rule(s.service_key,v_zone_id)
      )
      order by zs.sort_order,s.name
    ),
    '[]'::jsonb
  )
  into v_services
  from (select q.* from public.zone_service_catalog q where not q.preview_only or exists(select 1 from public.account_runtime_bindings rb where rb.user_id=auth.uid() and rb.environment='preview')) zs
  join public.service_catalog s on s.service_key=zs.service_key
  where zs.zone_id=v_zone_id
    and zs.enabled=true
    and not zs.coming_soon
    and case
      when lower(coalesce(p_for,'passenger'))='driver'
        then zs.driver_visible
      else zs.passenger_visible
    end;

  if lower(coalesce(p_for,'passenger')) <> 'driver' then
    select coalesce(
      jsonb_agg(
        jsonb_build_object(
          'service_key',s.service_key,
          'name',s.name,
          'description',s.description,
          'icon_key',s.icon_key,
          'vehicle_type',coalesce(s.vehicle_type,'car'),
          'sort_order',zs.sort_order
        )
        order by zs.sort_order,s.name
      ),
      '[]'::jsonb
    )
    into v_soon
    from (select q.* from public.zone_service_catalog q where not q.preview_only or exists(select 1 from public.account_runtime_bindings rb where rb.user_id=auth.uid() and rb.environment='preview')) zs
    join public.service_catalog s on s.service_key=zs.service_key
    where zs.zone_id=v_zone_id
      and zs.coming_soon;
  end if;

  select jsonb_build_object(
    'enabled',coalesce(zs.enabled,false),
    'enforce_access',coalesce(zs.enforce_access,false),
    'provider',coalesce(gs.provider,'veripagos'),
    'provider_enabled',coalesce(gs.provider_enabled,false),
    'qr_validity',coalesce(gs.qr_validity,'0/00:15')
  )
  into v_subscription
  from public.driver_subscription_zone_settings zs
  left join public.driver_subscription_settings gs on gs.id=true
  where zs.zone_id=v_zone_id;

  return jsonb_build_object(
    'inside_coverage',true,
    'availability_code','available',
    'availability_message',null,
    'zone',v_zone,
    'services',coalesce(v_services,'[]'::jsonb),
    'subscription',v_subscription,
    'payment',jsonb_build_object(
      'provider',v_zone->>'payment_provider',
      'enabled',coalesce((v_zone->>'payment_enabled')::boolean,false),
      'method',case
        when v_zone->>'payment_provider'='veripagos_qr' then 'pagorut'
        when v_zone->>'payment_provider'='mercado_pago' then 'mercado_pago'
        else null
      end,
      'label',case
        when v_zone->>'payment_provider'='veripagos_qr' then 'QR Bolivia'
        when v_zone->>'payment_provider'='mercado_pago' then 'Mercado Pago'
        else null
      end
    )
  ) || case when jsonb_array_length(v_soon) > 0
            then jsonb_build_object('coming_soon', v_soon)
            else '{}'::jsonb end;
end;
$function$;

-- Pantalla de inicio: la tarjeta de Viajes o de Envíos aparece «Muy pronto»
-- cuando todos sus servicios de la zona están marcados. Sin marcas, el
-- resultado es idéntico al anterior (la clave coming_soon solo se añade en
-- los módulos marcados).
create or replace function public.app_zone_context_v2(
  p_lat numeric, p_lng numeric, p_for text default 'passenger'::text,
  p_channel text default 'production'::text)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare
  v_base jsonb;
  v_zone_id uuid;
  v_mode text:='direct';
  v_default text:='ride';
  v_title text:='¿Qué necesitas hoy?';
  v_subtitle text:='Elige un servicio de Express';
  v_order jsonb:='["ride","delivery","market"]'::jsonb;
  v_modules jsonb:='[]'::jsonb;
  v_market_enabled boolean:=false;
begin
  v_base:=public.app_zone_context(p_lat,p_lng,p_for);

  if coalesce((v_base->>'inside_coverage')::boolean,false)=false then
    return v_base||jsonb_build_object(
      'landing',
      jsonb_build_object(
        'mode','direct',
        'default_module','ride',
        'title',v_title,
        'subtitle',v_subtitle,
        'modules','[]'::jsonb
      )
    );
  end if;

  v_zone_id:=nullif(v_base->'zone'->>'id','')::uuid;

  if p_for = 'passenger'
     and not public.moto_comfort_window_open_for_v1(v_zone_id)
     and not exists(select 1 from public.account_runtime_bindings rb
                    where rb.user_id = auth.uid() and rb.environment = 'preview')
     and jsonb_typeof(v_base->'services') = 'array' then
    v_base := jsonb_set(
      v_base, '{services}',
      coalesce((select jsonb_agg(s)
                from jsonb_array_elements(v_base->'services') s
                where s->>'service_key' <> 'motorcycle_comfort'),
               '[]'::jsonb));
  end if;

  select
    z.passenger_landing_mode,
    z.passenger_default_module,
    z.passenger_landing_title,
    z.passenger_landing_subtitle,
    z.passenger_landing_order
  into v_mode,v_default,v_title,v_subtitle,v_order
  from public.service_zones z
  where z.id=v_zone_id;

  select coalesce(production_enabled, false)
  into v_market_enabled
  from public.marketplace_settings
  where id=true;

  with zs as (
    select q.* from public.zone_service_catalog q
    where q.zone_id=v_zone_id
      and (not q.preview_only or exists(select 1 from public.account_runtime_bindings rb where rb.user_id=auth.uid() and rb.environment='preview'))
  ),
  flags as (
    select
      exists(select 1 from zs where zs.service_key not in ('delivery','parcel')
             and zs.service_key not like 'parcel%' and zs.coming_soon) as ride_soon,
      exists(select 1 from zs where zs.service_key not in ('delivery','parcel')
             and zs.enabled and zs.passenger_visible and not zs.coming_soon
             and zs.service_key not like 'parcel%') as ride_selectable,
      exists(select 1 from zs where zs.service_key in ('delivery','parcel')
             and zs.coming_soon) as parcel_soon
  ),
  candidates as (
    select
      'ride'::text as module_key,
      'Viajes'::text as title,
      'Pide un viaje con las categorías disponibles en tu zona.'::text
        as subtitle,
      'local_taxi'::text as icon_key,
      10 as fallback_order,
      (not f.ride_selectable and f.ride_soon) as is_soon
    from flags f
    where exists(
      select 1 from zs
      where zs.service_key not in ('delivery','parcel')
        and zs.enabled
        and zs.passenger_visible
    ) or f.ride_soon

    union all

    select
      'delivery',
      'Envíos',
      'Envía paquetes y entregas con Express.',
      'local_shipping',
      20,
      f.parcel_soon
    from flags f
    where (
      exists(select 1 from zs where zs.service_key='delivery'
             and zs.enabled and zs.passenger_visible)
      and exists(select 1 from zs where zs.service_key='parcel'
                 and zs.enabled and zs.passenger_visible)
    ) or f.parcel_soon

    union all

    select
      'market',
      'Express Delivery',
      'Pide comida, supermercado, farmacia y más.',
      'storefront',
      30,
      false
    where v_market_enabled
      and exists(
        select 1
        from public.marketplace_merchants m
        where m.active=true
          and (m.zone_id is null or m.zone_id=v_zone_id)
          and m.production_visible
      )
  ),
  ordered as (
    select
      c.*,
      coalesce(
        (
          select o.ord::int
          from jsonb_array_elements_text(
            coalesce(v_order,'[]'::jsonb)
          ) with ordinality as o(value,ord)
          where o.value=c.module_key
          limit 1
        ),
        100+c.fallback_order
      ) as sort_order
    from candidates c
    where exists (
      select 1
      from jsonb_array_elements_text(coalesce(v_order,
        '["ride","delivery","market"]'::jsonb)) visible(module_key)
      where visible.module_key=c.module_key
    )
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'module_key',module_key,
        'title',title,
        'subtitle',subtitle,
        'icon_key',icon_key,
        'sort_order',sort_order
      ) || case when is_soon then jsonb_build_object('coming_soon',true)
                else '{}'::jsonb end
      order by sort_order,fallback_order
    ),
    '[]'::jsonb
  )
  into v_modules
  from ordered;

  return v_base||jsonb_build_object(
    'landing',
    jsonb_build_object(
      'mode',coalesce(v_mode,'direct'),
      'default_module',coalesce(v_default,'ride'),
      'title',coalesce(v_title,'¿Qué necesitas hoy?'),
      'subtitle',coalesce(
        v_subtitle,
        'Elige un servicio de Express'
      ),
      'modules',coalesce(v_modules,'[]'::jsonb)
    )
  );
end;
$function$;
