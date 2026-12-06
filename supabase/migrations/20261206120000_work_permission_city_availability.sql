-- Mis servicios autorizados: disponibilidad por ciudad y motivo de rechazo.
-- Taxi (ride) conserva su comportamiento: siempre disponible y aprobado de forma
-- histórica. Paquetería (parcel) y pedidos de restaurantes (market) dependen del
-- servicio `delivery` de la zona, la misma regla que ya usa el despacho en
-- driver_delivery_zone_enabled (en Prueba, la configuración de la zona sale de
-- admin_environment_config; en Producción, de zone_service_catalog).

alter table public.driver_work_permissions
  add column if not exists reject_reason text;

create or replace function public.work_permission_service_enabled(
  p_zone_id uuid, p_service_key text, p_channel text
) returns boolean
language sql stable security definer set search_path=public
as $$
  select case
    when p_service_key='ride' then true
    when p_service_key not in ('parcel','market') or p_zone_id is null
         or p_channel not in ('preview','production') then false
    else exists (
      select 1
      from public.zone_service_catalog zc
      join public.service_catalog cat on cat.service_key='delivery'
      left join public.admin_environment_config a
        on p_channel='preview' and a.environment='preview'
       and a.module='zone_services'
       and a.record_key=zc.zone_id::text || ':delivery'
      where zc.zone_id=p_zone_id and zc.service_key='delivery'
        and cat.enabled and cat.driver_visible
        and case when p_channel='preview'
              then coalesce((a.payload->>'enabled')::boolean,false)
              else zc.enabled end
        and case when p_channel='preview'
              then coalesce((a.payload->>'driver_visible')::boolean,false)
              else zc.driver_visible end
    ) end;
$$;
-- Función interna: solo la usan otras funciones SECURITY DEFINER.
revoke execute on function public.work_permission_service_enabled(uuid,text,text)
  from public, anon, authenticated;

create or replace function public.my_driver_work_permissions(
  p_channel text default 'production'
) returns jsonb
language plpgsql stable security definer set search_path=public as $$
declare v_uid uuid:=auth.uid(); v_zone uuid; v_city text;
        v_channel text:=lower(trim(coalesce(p_channel,'')));
begin
  if v_uid is null or v_channel not in ('preview','production')
     or public.admin_user_runtime_environment(v_uid)<>v_channel then
    raise exception 'Entorno no autorizado';
  end if;
  select zone_id into v_zone from public.driver_profiles where id=v_uid;
  if v_zone is null then return '[]'::jsonb; end if;
  select coalesce(nullif(trim(z.city),''),z.name) into v_city
  from public.service_zones z where z.id=v_zone;
  return (select coalesce(jsonb_agg(jsonb_build_object(
      'service_key',k.service_key,
      'status',coalesce(w.status,case when k.service_key='ride' then 'approved' else 'not_requested' end),
      'channel',v_channel,'zone_id',v_zone,
      'enabled',public.work_permission_service_enabled(v_zone,k.service_key,v_channel),
      'city',v_city,
      'requested_at',w.requested_at,
      'reject_reason',case when w.status='rejected' then w.reject_reason end
    ) order by k.ordinal),'[]'::jsonb)
    from (values ('ride',1),('parcel',2),('market',3)) k(service_key,ordinal)
    left join public.driver_work_permissions w
      on w.driver_id=v_uid and w.zone_id=v_zone
       and w.channel=v_channel and w.service_key=k.service_key);
end;
$$;

create or replace function public.request_driver_work_permission(
  p_service_key text,p_channel text default 'production'
) returns jsonb
language plpgsql security definer set search_path=public as $$
declare
  v_uid uuid:=auth.uid();
  v_channel text:=lower(trim(coalesce(p_channel,'')));
  v_zone uuid;
  v_status text;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'Cuenta no autorizada';
  end if;
  if p_service_key not in ('ride','parcel','market') or v_channel not in ('preview','production')
     or public.admin_user_runtime_environment(v_uid)<>v_channel then
    raise exception 'Servicio o entorno no autorizado';
  end if;
  select zone_id into v_zone from public.driver_profiles where id=v_uid;
  if v_zone is null then raise exception 'Completa el registro de conductor y su zona'; end if;
  if not public.work_permission_service_enabled(v_zone,p_service_key,v_channel) then
    raise exception 'Este servicio no está disponible en tu ciudad';
  end if;
  insert into public.driver_work_permissions(driver_id,channel,service_key,zone_id,status)
  values(v_uid,v_channel,p_service_key,v_zone,'pending')
  on conflict(driver_id,channel,service_key) do update
    set zone_id=excluded.zone_id,
        status=case when driver_work_permissions.status='approved'
                        and driver_work_permissions.zone_id=excluded.zone_id
                    then 'approved' else 'pending' end,
        requested_at=case when driver_work_permissions.status='approved'
                              and driver_work_permissions.zone_id=excluded.zone_id
                          then driver_work_permissions.requested_at else now() end,
        reject_reason=case when driver_work_permissions.status='approved'
                               and driver_work_permissions.zone_id=excluded.zone_id
                           then driver_work_permissions.reject_reason else null end,
        updated_at=now();
  select status into v_status from public.driver_work_permissions
  where driver_id=v_uid and channel=v_channel and service_key=p_service_key;
  return jsonb_build_object('service_key',p_service_key,'status',v_status,'channel',v_channel);
end;
$$;

-- Misma firma y mismos permisos que antes: aprobar exige un servicio habilitado en
-- la ciudad del conductor; el motivo es opcional aquí (la bandeja nueva lo pide).
create or replace function public.admin_set_driver_work_permission(
  p_driver_id uuid, p_service_key text, p_status text, p_channel text
) returns jsonb
language plpgsql security definer set search_path=public as $$
declare v_zone uuid;
begin
  if not (public.admin_can('drivers.work_permissions', public.admin_zone_of_user(p_driver_id))) then raise exception 'Administrador requerido'; end if;
  perform public.admin_assert_target_environment(p_driver_id,p_channel);
  if p_service_key not in ('ride','parcel','market')
     or p_status not in ('approved','pending','rejected') then
    raise exception 'Permiso inválido';
  end if;
  select zone_id into v_zone from public.driver_profiles where id=p_driver_id;
  if v_zone is null then raise exception 'El conductor debe tener una zona'; end if;
  if p_status='approved'
     and not public.work_permission_service_enabled(v_zone,p_service_key,p_channel) then
    raise exception 'Este servicio no está habilitado en la ciudad del conductor';
  end if;
  insert into public.driver_work_permissions(
      driver_id,channel,service_key,zone_id,status,reviewed_at,reviewed_by)
  values(p_driver_id,p_channel,p_service_key,v_zone,p_status,now(),auth.uid())
  on conflict(driver_id,channel,service_key) do update
    set status=excluded.status,zone_id=excluded.zone_id,
        reviewed_at=now(),reviewed_by=auth.uid(),updated_at=now(),
        reject_reason=null;
  return jsonb_build_object('service_key',p_service_key,'status',p_status,
                            'zone_id',v_zone,'channel',p_channel);
end;
$$;

-- Rechazo con motivo desde la bandeja «Solicitudes de servicio».
create or replace function public.admin_reject_driver_work_permission(
  p_driver_id uuid, p_service_key text, p_channel text, p_reason text
) returns jsonb
language plpgsql security definer set search_path=public as $$
declare v_zone uuid; v_reason text:=nullif(left(trim(coalesce(p_reason,'')),300),'');
begin
  if not (public.admin_can('drivers.work_permissions', public.admin_zone_of_user(p_driver_id))) then raise exception 'Administrador requerido'; end if;
  perform public.admin_assert_target_environment(p_driver_id,p_channel);
  if p_service_key not in ('ride','parcel','market') then raise exception 'Permiso inválido'; end if;
  if v_reason is null then raise exception 'Escribe el motivo del rechazo'; end if;
  select zone_id into v_zone from public.driver_profiles where id=p_driver_id;
  if v_zone is null then raise exception 'El conductor debe tener una zona'; end if;
  update public.driver_work_permissions
     set status='rejected',reject_reason=v_reason,reviewed_at=now(),
         reviewed_by=auth.uid(),updated_at=now()
   where driver_id=p_driver_id and channel=p_channel and service_key=p_service_key
     and zone_id=v_zone and status='pending';
  if not found then raise exception 'La solicitud ya no está pendiente'; end if;
  return jsonb_build_object('service_key',p_service_key,'status','rejected',
                            'zone_id',v_zone,'channel',p_channel);
end;
$$;
revoke execute on function public.admin_reject_driver_work_permission(uuid,text,text,text)
  from public, anon;
grant execute on function public.admin_reject_driver_work_permission(uuid,text,text,text)
  to authenticated;

-- Bandeja del panel: las solicitudes de servicio traen ciudad, motivo y solo se
-- listan como pendientes si el servicio está habilitado en esa ciudad.
create or replace function public.admin_driver_requests_v1(
  p_channel text, p_zone_id uuid, p_status text default 'pending'
) returns jsonb
language plpgsql stable security definer set search_path=public as $$
declare v_channel text := public.normalize_runtime_channel(p_channel); v_hist boolean := lower(coalesce(p_status, 'pending')) = 'history';
begin
  p_zone_id := public.admin_driver_requests_scope(p_channel, p_zone_id);
  if p_zone_id is null then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(x.j order by x.at desc) from (
      select r.created_at as at, jsonb_build_object(
        'id', r.id::text, 'request_kind', r.kind, 'driver_id', r.driver_id, 'driver_name', u.full_name, 'driver_phone', u.phone,
        'old_value', r.old_value, 'new_value', r.new_value, 'new_photo_path', r.new_photo_path,
        'status', r.status, 'reject_reason', r.reject_reason, 'created_at', r.created_at, 'reviewed_at', r.reviewed_at,
        'reviewed_by_name', (select ru.full_name from public.users ru where ru.id = r.reviewed_by)) as j
      from public.driver_profile_change_requests r
      join public.users u on u.id = r.driver_id
      join public.driver_profiles dp on dp.id = r.driver_id
      where dp.zone_id = p_zone_id and public.comm_user_in_channel(r.driver_id, v_channel)
        and ((not v_hist and r.status = 'pending') or (v_hist and r.status in ('approved', 'rejected')))
      union all
      select coalesce(w.requested_at, w.updated_at), jsonb_build_object(
        'id', w.driver_id::text || ':' || w.service_key, 'request_kind', 'service', 'driver_id', w.driver_id,
        'driver_name', u.full_name, 'driver_phone', u.phone, 'service_key', w.service_key,
        'city', coalesce(nullif(trim(z.city), ''), z.name),
        'status', w.status, 'reject_reason', w.reject_reason,
        'created_at', coalesce(w.requested_at, w.updated_at), 'reviewed_at', w.reviewed_at,
        'reviewed_by_name', (select ru.full_name from public.users ru where ru.id = w.reviewed_by))
      from public.driver_work_permissions w
      join public.users u on u.id = w.driver_id
      join public.driver_profiles dp on dp.id = w.driver_id
      join public.service_zones z on z.id = dp.zone_id
      where dp.zone_id = p_zone_id and w.channel = v_channel
        and ((not v_hist and w.status = 'pending'
              and public.work_permission_service_enabled(dp.zone_id, w.service_key, v_channel))
             or (v_hist and w.status in ('approved', 'rejected')))
    ) x), '[]'::jsonb);
end $$;
