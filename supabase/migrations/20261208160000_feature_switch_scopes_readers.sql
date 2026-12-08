-- Las funciones que deciden "quien usa esto" ahora leen el interruptor por alcance
-- (entorno + pais + zona) en vez de la columna global de app_settings ni de la
-- regla fija "solo prueba". Las columnas de app_settings quedan sin uso para estas funciones.
-- Resultado hoy: nada cambia para nadie (las reglas iniciales de 20261208150000 reproducen
-- el comportamiento actual); la diferencia es que ahora se puede encender en produccion
-- por pais o por zona sin otra build.

create or replace function pg_temp.patch_fn(p_sig text, p_old text, p_new text)
returns void language plpgsql as $$
declare v_def text;
begin
  select pg_get_functiondef(p_sig::regprocedure) into v_def;
  if position(p_old in v_def) = 0 then
    raise exception 'No se encontro el texto a cambiar en %: %', p_sig, p_old;
  end if;
  execute replace(v_def, p_old, p_new);
end $$;

create or replace function public.passenger_identity_enabled_for_v1(p_user uuid)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select p_user is not null
    and public.feature_switch_enabled_v1('passenger_identity_verification_enabled', p_user);
$$;

select pg_temp.patch_fn('public.passenger_identity_job_v1(uuid,text)',
  'if not coalesce(s.passenger_identity_verification_enabled, false) then',
  'if not public.feature_switch_enabled_v1(''passenger_identity_verification_enabled'', p_user) then');

create or replace function public.doc_review_access_v1(p_user uuid)
returns text language plpgsql stable security definer set search_path to 'public' as $$
begin
  if p_user is null then return 'not_allowed'; end if;
  if not public.feature_switch_enabled_v1('doc_review_shadow_enabled', p_user) then return 'disabled'; end if;
  return null;
end $$;

select pg_temp.patch_fn('public.doc_review_enforced_v1(uuid)',
  'select coalesce(doc_review_enforce_enabled, false) into v_enf from public.app_settings where id = true;',
  'v_enf := public.feature_switch_enabled_v1(''doc_review_enforce_enabled'', p_user);');

create or replace function public.driver_auto_approval_access_v1(p_driver uuid)
returns text language plpgsql stable security definer set search_path to 'public' as $$
begin
  if p_driver is null then return 'not_allowed'; end if;
  if not public.feature_switch_enabled_v1('auto_approval_shadow_enabled', p_driver) then return 'disabled'; end if;
  if public.doc_review_access_v1(p_driver) is not null then return 'reads_disabled'; end if;
  return null;
end $$;

select pg_temp.patch_fn('public.driver_auto_approval_mode_v1(uuid)',
  'select coalesce(auto_approval_real_enabled, false) into v_real from public.app_settings where id = true;',
  'v_real := public.feature_switch_enabled_v1(''auto_approval_real_enabled'', p_driver);');

create or replace function public.face_pilot_access_v1(p_user uuid)
returns text language plpgsql stable security definer set search_path to 'public' as $$
begin
  if p_user is null then return 'not_allowed'; end if;
  if not public.feature_switch_enabled_v1('luxand_face_pilot_enabled', p_user) then return 'disabled'; end if;
  return null;
end $$;

select pg_temp.patch_fn('public.driver_phone_test_start_v1()',
  'if not coalesce((select driver_phone_test_enabled from public.app_settings where id = true), false) then',
  'if not public.feature_switch_enabled_v1(''driver_phone_test_enabled'', v_uid) then');

select pg_temp.patch_fn('public.guard_extra_moto_trip()',
  'if not coalesce(v_enabled,false) then return new; end if;',
  'v_enabled := public.feature_switch_enabled_v1(''extra_moto_trips_enabled'', new.passenger_id, new.zone_id);
  if not v_enabled then return new; end if;');
select pg_temp.patch_fn('public.guard_extra_moto_trip()',
  'if v_preview_only and new.channel = ''production'' then return new; end if;',
  'null;');

select pg_temp.patch_fn('public.passenger_extra_trip_status_v1(numeric)',
  'v_on := coalesce(v_enabled,false) and not (v_preview_only and v_channel = ''production'');',
  'v_on := public.feature_switch_enabled_v1(''extra_moto_trips_enabled'', v_uid);');

select pg_temp.patch_fn('public.rain_surcharge_amount_v1(numeric,numeric,numeric)',
  'if not found or s.rain_surcharge_enabled is not true then return 0; end if;',
  'if not found or not public.feature_switch_enabled_v1(''rain_surcharge_enabled'', auth.uid(), public.service_zone_id_for_point(p_lat, p_lng)) then return 0; end if;');

select pg_temp.patch_fn('public.whatsapp_requirement_v1(uuid)',
  'if not coalesce(s.whatsapp_verification_enabled, false) then return null; end if;',
  'if not public.feature_switch_enabled_v1(''whatsapp_verification_enabled'', p_user) then return null; end if;');
select pg_temp.patch_fn('public.whatsapp_verification_account_v1()',
  '''enabled'', coalesce(s.whatsapp_verification_enabled, false),',
  '''enabled'', public.feature_switch_enabled_v1(''whatsapp_verification_enabled'', auth.uid()),');

create or replace function public.driver_zone_policy_enabled()
returns boolean language sql stable security definer set search_path to 'public' as $$
  select public.feature_switch_enabled_v1('driver_zone_policy_enabled', auth.uid());
$$;

create or replace function public.coupons_window_open_v1(
  p_zone_id uuid default null, p_at timestamptz default now())
returns boolean language sql stable security definer set search_path to 'public' as $$
  select not public.feature_switch_enabled_v1('coupons_window_enforced', auth.uid(), p_zone_id)
    or extract(hour from (p_at at time zone coalesce(
         (select z.timezone from public.service_zones z where z.id = p_zone_id),
         'America/La_Paz')))::int >= 6;
$$;

select pg_temp.patch_fn('public.sim_move_drivers_v1()',
  'if coalesce((select s.simulated_drivers_move_enabled from public.app_settings s where s.id = true), false) = false then',
  'if not public.feature_switch_enabled_v1(''simulated_drivers_move_enabled'', null, null, ''preview'') then');

select pg_temp.patch_fn('public.apply_benefit_coupon_fixed_price()',
  'coalesce((select s.coupon_sequential_dispatch_enabled from public.app_settings s where s.id = true), false)',
  'public.feature_switch_enabled_v1(''coupon_sequential_dispatch_enabled'', auth.uid())');

select pg_temp.patch_fn('public.available_coupons_v1(text,numeric,numeric,text,numeric,text)',
  'not coalesce((select passenger_available_coupons_enabled from public.app_settings where id = true), false)',
  'not public.feature_switch_enabled_v1(''passenger_available_coupons_enabled'', auth.uid())');

select pg_temp.patch_fn('public.driver_floating_offer_config(text)',
  'coalesce(s.driver_floating_offer_enabled, false)',
  'public.feature_switch_enabled_v1(''driver_floating_offer_enabled'', auth.uid())');

select pg_temp.patch_fn('public.trip_auto_chat_message_v1()',
  'not coalesce((select s.auto_trip_messages_enabled from public.app_settings s where s.id = true), true)',
  'not public.feature_switch_enabled_v1(''auto_trip_messages_enabled'', auth.uid())');
