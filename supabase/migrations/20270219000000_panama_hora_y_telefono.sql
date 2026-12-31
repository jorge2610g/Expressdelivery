-- Panamá (PA, +507, America/Panama): las funciones que decidían la hora o el país
-- solo conocían Bolivia y Chile. Para BO, CL y PE no cambia nada.

-- Una ciudad de Panamá nace con su hora (el panel no la pide; el valor por defecto es La Paz).
create or replace function public.set_service_zone_country_code()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if new.country_code is null or trim(new.country_code)='' then
    new.country_code:=case lower(trim(coalesce(new.country,'')))
      when 'bolivia' then 'BO'
      when 'chile' then 'CL'
      when 'panamá' then 'PA'
      when 'panama' then 'PA'
      else null
    end;
  else
    new.country_code:=upper(trim(new.country_code));
  end if;
  if new.country_code='PA' and coalesce(new.timezone,'America/La_Paz')='America/La_Paz' then
    new.timezone:='America/Panama';
  end if;
  return new;
end;
$function$;

create or replace function public.notification_schedule_default_timezone(p_zone_id uuid)
returns text
language sql
stable security definer
set search_path to 'public'
as $function$
  select case upper(coalesce(z.country_code, ''))
           when 'CL' then 'America/Santiago'
           when 'BO' then 'America/La_Paz'
           when 'PA' then 'America/Panama'
           else case lower(coalesce(z.country, ''))
                  when 'chile' then 'America/Santiago'
                  else 'America/La_Paz'
                end
         end
  from public.service_zones z
  where z.id = p_zone_id
$function$;

create or replace function public.driver_doc_expiration_end(p_date date, p_country text)
returns timestamp with time zone
language sql
immutable
set search_path to 'public'
as $function$
  select ((p_date + 1)::timestamp at time zone
    case upper(coalesce(p_country,''))
      when 'CL' then 'America/Santiago'
      when 'BO' then 'America/La_Paz'
      when 'PE' then 'America/Lima'
      when 'PA' then 'America/Panama'
      else 'UTC' end);
$function$;

create or replace function public.driver_document_expiry_sweep()
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_offline integer:=0;
  v_notices integer:=0;
begin
  v_offline:=public.expire_online_drivers();

  with candidates as (
    select d.id document_id,d.driver_id,r.label,d.expires_at,
      coalesce(b.environment,'production') environment,
      (
        (d.expires_at at time zone
          case upper(coalesce(p.country_code,''))
            when 'CL' then 'America/Santiago'
            when 'BO' then 'America/La_Paz'
            when 'PE' then 'America/Lima'
            when 'PA' then 'America/Panama'
            else 'UTC' end)::date
        -
        (now() at time zone
          case upper(coalesce(p.country_code,''))
            when 'CL' then 'America/Santiago'
            when 'BO' then 'America/La_Paz'
            when 'PE' then 'America/Lima'
            when 'PA' then 'America/Panama'
            else 'UTC' end)::date
        - 1
      )::integer days_left
    from public.driver_documents d
    join public.driver_document_requirements r on r.id=d.requirement_id
    join public.driver_profiles p on p.id=d.driver_id
    left join public.account_runtime_bindings b on b.user_id=d.driver_id
    join public.driver_expiration_channel_settings setting
      on setting.channel=coalesce(b.environment,'production')
      and setting.enabled=true
    where r.active and r.required
      and d.expires_at is not null
      and d.expires_at<=now()+interval '32 days'
      and (r.country_code is null
           or upper(r.country_code)=upper(coalesce(p.country_code,'')))
      and (r.zone_id is null or r.zone_id=p.zone_id)
  ), milestones as (
    select c.* from candidates c
    where c.days_left in (30,14,7,3,1,0,-1)
      and not exists(
        select 1 from public.notifications n
        where n.user_id=c.driver_id
          and n.type='driver_document_expiry'
          and n.metadata->>'document_id'=c.document_id::text
          and n.metadata->>'milestone_days'=c.days_left::text
      )
  )
  insert into public.notifications(user_id,title,body,type,channel,metadata)
  select m.driver_id,
    case when m.days_left<0 then 'Documento vencido'
         when m.days_left=0 then 'Tu documento vence hoy'
         else 'Tu documento se vencerá pronto' end,
    m.label||': '||case
      when m.days_left<0 then
        'ya está vencido. No podrás aceptar nuevos viajes hasta renovarlo y obtener aprobación.'
      when m.days_left=0 then
        'vence hoy. Actualízalo para continuar trabajando.'
      else
        'faltan '||m.days_left||' días para su vencimiento.'
    end,
    'driver_document_expiry',
    m.environment,
    jsonb_build_object(
      'document_id',m.document_id,
      'milestone_days',m.days_left,
      'expires_at',m.expires_at)
  from milestones m;
  get diagnostics v_notices=row_count;
  return jsonb_build_object('drivers_offline',v_offline,
                            'notices_sent',v_notices);
end;
$function$;

create or replace function public.my_driver_signup_state_v1()
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_zone uuid; v_phone text; v_country text; v_allowed boolean;
begin
  if v_uid is null then raise exception 'Autenticación requerida'; end if;
  if exists (select 1 from public.driver_admin_invites i where i.user_id = v_uid)
     or exists (select 1 from public.driver_profiles d where d.id = v_uid
                  and (d.approval_status <> 'pending' or public.driver_registration_allowed_v1(v_uid, d.zone_id))) then
    return jsonb_build_object('allowed', true);
  end if;
  select u.last_zone_id, coalesce(u.phone, '') into v_zone, v_phone from public.users u where u.id = v_uid;
  if v_zone is not null then
    v_allowed := public.driver_registration_allowed_v1(v_uid, v_zone);
  else
    -- Sin ciudad conocida: todas las del país de su teléfono (o todas) tienen que estar abiertas.
    v_country := case when v_phone like '+56%' then 'CL' when v_phone like '+591%' then 'BO'
                      when v_phone like '+507%' then 'PA' end;
    select bool_and(public.driver_registration_allowed_v1(v_uid, z.id)) into v_allowed
      from public.service_zones z
     where z.active and (v_country is null or upper(z.country_code) = v_country);
  end if;
  return jsonb_build_object('allowed', coalesce(v_allowed, false));
end;
$function$;

-- Crear cualquier ciudad nueva fallaba: el índice único (zone_key, code) pasó a ser parcial
-- con los planes de socios y este ON CONFLICT ya no lo encontraba. Además, los montos de
-- Trinidad son bolivianos: en otra moneda los planes nacen apagados hasta ponerles precio.
create or replace function public.seed_zone_subscription_plans()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  insert into public.driver_subscription_plans(
    code,name,amount,days,currency_code,benefits,active,sort_order,zone_key
  )
  select
    p.code,p.name,p.amount,p.days,new.currency_code,p.benefits,
    p.active and new.currency_code=p.currency_code,p.sort_order,new.zone_key
  from public.driver_subscription_plans p
  where p.zone_key='trinidad' and p.partner_id is null
  on conflict(zone_key,code) where partner_id is null do nothing;
  return new;
end;
$function$;
