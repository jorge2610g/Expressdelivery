-- En Panamá un envío se llama «mandado»: solo cambia ese aviso para las zonas
-- con country_code 'PA'. El resto de la función es igual que en
-- 20261224060000_servicios_en_vivo y su disparador (trg_zz_service_active) no se toca.
create or replace function public.ride_request_service_active_guard_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_key text; v_order jsonb; v_country text;
begin
  if new.channel is distinct from 'production' or new.zone_id is null
     or coalesce(new.merchant_courier,false)
     or auth.uid() is distinct from new.passenger_id then
    return new;
  end if;
  v_key := case when new.service_mode='parcel' then 'delivery' else 'ride' end;
  select passenger_landing_order, country_code into v_order, v_country from public.service_zones where id=new.zone_id;
  if v_order is not null and not (v_order ? v_key) then
    raise exception '%', case v_key when 'delivery'
      then case when upper(v_country)='PA'
        then 'Los mandados no están disponibles en tu ciudad por ahora.'
        else 'Los envíos no están disponibles en tu ciudad por ahora.' end
      else 'Los viajes no están disponibles en tu ciudad por ahora.' end
      using errcode='P0001';
  end if;
  return new;
end;
$function$;
revoke all on function public.ride_request_service_active_guard_v1() from public, anon, authenticated;
