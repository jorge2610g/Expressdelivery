-- Editar el vehículo ya no manda al conductor a revisión ni lo saca de línea.
-- Decisión del propietario (2026-12-21): el vehículo no se puede verificar, así que se aprueba solo.
-- Carné, licencia, foto de perfil y cambio de zona siguen pasando por revisión, sin cambios.
-- Único cambio frente a la versión anterior: no toca approval_status ni online_status, y devuelve el estado real.
-- Un conductor pendiente, rechazado o suspendido conserva su estado.
create or replace function public.update_my_driver_vehicle_for_review(
  p_vehicle_type text,
  p_vehicle_brand text,
  p_vehicle_model text,
  p_vehicle_color text,
  p_vehicle_plate text,
  p_vehicle_year integer,
  p_vehicle_photo_paths text[]
)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_vehicle_id uuid;
  v_path text;
  v_summary text;
  v_approval text;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;
  if nullif(trim(coalesce(p_vehicle_brand,'')),'') is null
     or nullif(trim(coalesce(p_vehicle_model,'')),'') is null
     or nullif(trim(coalesce(p_vehicle_plate,'')),'') is null then
    raise exception 'Completa marca, modelo y placa';
  end if;
  if coalesce(array_length(p_vehicle_photo_paths,1),0)=0 then
    raise exception 'Sube al menos una foto del vehículo';
  end if;
  foreach v_path in array coalesce(p_vehicle_photo_paths,'{}'::text[]) loop
    if not public.driver_owns_onboarding_object(v_path) then
      raise exception 'Foto de vehículo inválida';
    end if;
  end loop;

  select id into v_vehicle_id
  from public.driver_vehicles
  where driver_id=v_uid
  order by is_active desc,updated_at desc
  limit 1;

  update public.driver_vehicles
  set is_active=false,updated_at=now()
  where driver_id=v_uid
    and (v_vehicle_id is null or id<>v_vehicle_id);

  if v_vehicle_id is null then
    insert into public.driver_vehicles(
      driver_id,vehicle_type,brand,model,color,plate,year,is_active,photo_paths
    )
    values(
      v_uid,p_vehicle_type,
      nullif(trim(coalesce(p_vehicle_brand,'')),''),
      nullif(trim(coalesce(p_vehicle_model,'')),''),
      nullif(trim(coalesce(p_vehicle_color,'')),''),
      nullif(trim(coalesce(p_vehicle_plate,'')),''),
      p_vehicle_year,true,coalesce(p_vehicle_photo_paths,'{}'::text[])
    )
    returning id into v_vehicle_id;
  else
    update public.driver_vehicles
    set vehicle_type=p_vehicle_type,
        brand=nullif(trim(coalesce(p_vehicle_brand,'')),''),
        model=nullif(trim(coalesce(p_vehicle_model,'')),''),
        color=nullif(trim(coalesce(p_vehicle_color,'')),''),
        plate=nullif(trim(coalesce(p_vehicle_plate,'')),''),
        year=p_vehicle_year,
        is_active=true,
        photo_paths=coalesce(p_vehicle_photo_paths,'{}'::text[]),
        updated_at=now()
    where id=v_vehicle_id and driver_id=v_uid;
  end if;

  v_summary=trim(concat_ws(' ',
    nullif(trim(coalesce(p_vehicle_brand,'')),''),
    nullif(trim(coalesce(p_vehicle_model,'')),'')
  ));
  if nullif(trim(coalesce(p_vehicle_plate,'')),'') is not null then
    v_summary=trim(v_summary||' · '||trim(p_vehicle_plate));
  end if;

  update public.driver_profiles
  set vehicle_summary=nullif(v_summary,''),
      updated_at=now()
  where id=v_uid
  returning approval_status into v_approval;

  return jsonb_build_object(
    'ok',true,
    'approval_status',v_approval,
    'vehicle_id',v_vehicle_id
  );
end;
$function$;
