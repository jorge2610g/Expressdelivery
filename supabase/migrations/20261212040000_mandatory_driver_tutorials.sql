-- Videos tutoriales obligatorios para conductores que nunca han completado un servicio.
-- Interruptor por alcance (entorno + país + zona): Producción apagado, Prueba encendido.

alter table public.driver_tutorials add column if not exists required boolean not null default false;

create or replace function public.feature_switch_scoped_keys_v1()
returns text[]
language sql
immutable
as $function$
  select array[
    'coupon_sequential_dispatch_enabled','coupons_window_enforced',
    'driver_floating_offer_enabled','driver_zone_policy_enabled',
    'passenger_available_coupons_enabled',
    'simulated_drivers_move_enabled','auto_trip_messages_enabled',
    'driver_phone_test_enabled','extra_moto_trips_enabled',
    'motocar_coming_soon_enabled','auto_coming_soon_enabled','driver_in_app_navigation_enabled',
    'whatsapp_verification_enabled','whatsapp_verification_critical_enabled',
    'driver_vector_map_test_enabled','luxand_face_pilot_enabled',
    'doc_review_shadow_enabled','doc_review_enforce_enabled',
    'auto_approval_shadow_enabled','auto_approval_real_enabled',
    'passenger_identity_verification_enabled','rain_surcharge_enabled',
    'rain_simulation_iquique_enabled','didit_id_reader_enabled','zego_calls_enabled',
    'call_normal_enabled','call_whatsapp_enabled','mixed_wallet_payment_enabled',
    'gift_coupons_bulk_enabled','wallet_balance_check_enabled','wallet_fixed_price_enabled',
    'scheduled_fixed_price_enabled','driver_withdrawals_enabled',
    'driver_tutorials_required_enabled'
  ]::text[];
$function$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('driver_tutorials_required_enabled','preview',true)
on conflict do nothing;

-- Lista para el conductor: ahora incluye "required".
create or replace function public.driver_tutorials_v1()
returns jsonb
language plpgsql stable security definer set search_path to ''
as $function$
declare v_uid uuid := auth.uid(); v_zone uuid; v_items jsonb;
begin
  if v_uid is null then return jsonb_build_object('items','[]'::jsonb,'new_count',0); end if;
  select dp.zone_id into v_zone from public.driver_profiles dp where dp.id = v_uid;
  if not found then return jsonb_build_object('items','[]'::jsonb,'new_count',0); end if;
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', t.id, 'title', t.title, 'description', t.description, 'steps', to_jsonb(t.steps),
      'category', t.category, 'video_path', t.video_path, 'thumbnail_path', t.thumbnail_path,
      'duration_seconds', t.duration_seconds, 'created_at', t.created_at,
      'progress_seconds', coalesce(v.progress_seconds, 0), 'completed', coalesce(v.completed, false),
      'is_new', v.user_id is null, 'required', t.required
    ) order by t.required desc, t.sort_order, t.created_at desc), '[]'::jsonb)
  into v_items
  from public.driver_tutorials t
  left join public.driver_tutorial_views v on v.tutorial_id = t.id and v.user_id = v_uid
  where t.published and (cardinality(t.zone_ids) = 0 or v_zone = any(t.zone_ids));
  return jsonb_build_object('items', v_items,
    'new_count', (select count(*) from jsonb_array_elements(v_items) e where (e->>'is_new')::boolean));
end; $function$;

-- Compuerta para conectarse: solo si el interruptor aplica, el conductor nunca completó un servicio
-- y le faltan videos obligatorios publicados para su zona.
create or replace function public.driver_tutorial_gate_v1()
returns jsonb
language plpgsql stable security definer set search_path to ''
as $function$
declare v_uid uuid := auth.uid(); v_zone uuid; v_env text; v_pending jsonb;
begin
  if v_uid is null then return jsonb_build_object('blocked', false, 'pending', '[]'::jsonb); end if;
  select dp.zone_id into v_zone from public.driver_profiles dp where dp.id = v_uid;
  if not found then return jsonb_build_object('blocked', false, 'pending', '[]'::jsonb); end if;
  v_env := public.feature_switch_env_v1(v_uid);
  if not public.feature_switch_enabled_v1('driver_tutorials_required_enabled', v_uid, v_zone, v_env) then
    return jsonb_build_object('blocked', false, 'pending', '[]'::jsonb);
  end if;
  if exists (select 1 from public.trips x where x.driver_id = v_uid and x.status = 'completed')
     or exists (select 1 from public.delivery_requests d where d.courier_id = v_uid and d.status = 'delivered')
     or exists (select 1 from public.marketplace_orders m where m.assigned_driver_id = v_uid and m.status = 'delivered') then
    return jsonb_build_object('blocked', false, 'pending', '[]'::jsonb);
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'title', t.title) order by t.sort_order, t.created_at), '[]'::jsonb)
  into v_pending
  from public.driver_tutorials t
  left join public.driver_tutorial_views v on v.tutorial_id = t.id and v.user_id = v_uid
  where t.published and t.required
    and (cardinality(t.zone_ids) = 0 or v_zone = any(t.zone_ids))
    and coalesce(v.completed, false) = false;
  return jsonb_build_object('blocked', jsonb_array_length(v_pending) > 0, 'pending', v_pending);
end; $function$;
revoke all on function public.driver_tutorial_gate_v1() from public, anon;
grant execute on function public.driver_tutorial_gate_v1() to authenticated;

-- Panel: guardar con "obligatorio".
drop function if exists public.admin_save_driver_tutorial_v1(uuid, text, text, text[], text, text, text, integer, uuid[], integer, boolean);
create or replace function public.admin_save_driver_tutorial_v1(
  p_id uuid, p_title text, p_description text, p_steps text[], p_category text, p_video_path text,
  p_thumbnail_path text, p_duration_seconds integer, p_zone_ids uuid[], p_sort_order integer,
  p_published boolean, p_required boolean default false)
returns jsonb
language plpgsql security definer set search_path to ''
as $function$
declare v_id uuid; v_zones uuid[] := coalesce(p_zone_ids, '{}'); v_steps text[];
begin
  if not public.driver_tutorial_is_super_admin_v1() then raise exception 'Solo el administrador principal gestiona tutoriales'; end if;
  if p_title is null or char_length(btrim(p_title)) < 3 then raise exception 'El título debe tener al menos 3 letras'; end if;
  if coalesce(p_category, 'general') not in ('primeros_pasos','viajes','billetera','seguridad','general') then raise exception 'Categoría inválida'; end if;
  if cardinality(v_zones) > 0 and (select count(*) from public.service_zones z where z.id = any(v_zones)) <> cardinality(v_zones) then
    raise exception 'Hay una zona que no existe';
  end if;
  select coalesce(array_agg(btrim(s)) filter (where btrim(s) <> ''), '{}') into v_steps from unnest(coalesce(p_steps, '{}')) s;
  if p_id is null then
    if p_video_path is null or btrim(p_video_path) = '' then raise exception 'Falta el video'; end if;
    insert into public.driver_tutorials(title, description, steps, category, video_path, thumbnail_path, duration_seconds,
                                        zone_ids, sort_order, published, required, created_by)
    values (btrim(p_title), nullif(btrim(coalesce(p_description,'')), ''), v_steps, coalesce(p_category,'general'),
            btrim(p_video_path), nullif(btrim(coalesce(p_thumbnail_path,'')), ''), p_duration_seconds,
            v_zones, coalesce(p_sort_order, 0), coalesce(p_published, true), coalesce(p_required, false), auth.uid())
    returning id into v_id;
  else
    update public.driver_tutorials set
      title = btrim(p_title), description = nullif(btrim(coalesce(p_description,'')), ''), steps = v_steps,
      category = coalesce(p_category,'general'),
      video_path = coalesce(nullif(btrim(coalesce(p_video_path,'')), ''), video_path),
      thumbnail_path = coalesce(nullif(btrim(coalesce(p_thumbnail_path,'')), ''), thumbnail_path),
      duration_seconds = coalesce(p_duration_seconds, duration_seconds),
      zone_ids = v_zones, sort_order = coalesce(p_sort_order, 0), published = coalesce(p_published, true),
      required = coalesce(p_required, false),
      updated_at = now()
    where id = p_id returning id into v_id;
    if v_id is null then raise exception 'Tutorial no encontrado'; end if;
  end if;
  perform public.admin_log_action('driver_tutorial_saved', 'driver_tutorial', v_id::text,
    jsonb_build_object('title', p_title, 'zones', cardinality(v_zones), 'published', coalesce(p_published, true),
                       'required', coalesce(p_required, false)));
  return jsonb_build_object('ok', true, 'id', v_id);
end; $function$;
revoke all on function public.admin_save_driver_tutorial_v1(uuid, text, text, text[], text, text, text, integer, uuid[], integer, boolean, boolean) from public, anon;
grant execute on function public.admin_save_driver_tutorial_v1(uuid, text, text, text[], text, text, text, integer, uuid[], integer, boolean, boolean) to authenticated;

-- Panel: lista con "required".
create or replace function public.admin_driver_tutorials_v1()
returns jsonb
language plpgsql stable security definer set search_path to ''
as $function$
begin
  if not public.driver_tutorial_is_super_admin_v1() then raise exception 'Solo el administrador principal gestiona tutoriales'; end if;
  return jsonb_build_object(
    'tutorials', coalesce((select jsonb_agg(jsonb_build_object(
        'id', t.id, 'title', t.title, 'description', t.description, 'steps', to_jsonb(t.steps),
        'category', t.category, 'video_path', t.video_path, 'thumbnail_path', t.thumbnail_path,
        'duration_seconds', t.duration_seconds, 'zone_ids', to_jsonb(t.zone_ids), 'sort_order', t.sort_order,
        'published', t.published, 'required', t.required, 'created_at', t.created_at,
        'views', (select count(*) from public.driver_tutorial_views v where v.tutorial_id = t.id),
        'completed', (select count(*) from public.driver_tutorial_views v where v.tutorial_id = t.id and v.completed)
      ) order by t.sort_order, t.created_at desc) from public.driver_tutorials t), '[]'::jsonb),
    'zones', coalesce((select jsonb_agg(jsonb_build_object('id', z.id, 'name', z.name, 'city', z.city, 'country_code', z.country_code)
        order by z.country_code, z.name) from public.service_zones z where z.active), '[]'::jsonb));
end; $function$;
