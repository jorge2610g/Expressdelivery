-- Piloto de verificación facial (Luxand). Función grande, pedida por el propietario.
-- * Interruptor del panel: app_settings.luxand_face_pilot_enabled, APAGADO por defecto.
-- * Solo cuentas de Prueba (account_runtime_bindings.environment = 'preview').
-- * No reemplaza ni apaga la revisión manual ni a Didit: nada lee la «decisión sugerida».
-- * No se guardan fotos: solo puntuaciones y las respuestas crudas de Luxand sin imágenes.
-- * El secreto LUXAND_API_TOKEN vive solo en los secretos de Edge Functions de Supabase.
alter table public.app_settings
  add column if not exists luxand_face_pilot_enabled boolean not null default false,
  add column if not exists luxand_pilot_monthly_call_cap integer not null default 90,
  add column if not exists luxand_pilot_liveness_min numeric not null default 0.5,
  -- Provisional: el ejemplo de Luxand usa 0.8; se parte de 0.85 para pasar y 0.6 como revisión.
  add column if not exists luxand_pilot_similarity_pass numeric not null default 0.85,
  add column if not exists luxand_pilot_similarity_review numeric not null default 0.6,
  add column if not exists luxand_pilot_thresholds_version text not null default 'v1',
  add column if not exists luxand_pilot_max_per_user_day integer not null default 5,
  add column if not exists luxand_pilot_min_gap_seconds integer not null default 10;

create table if not exists public.face_pilot_results (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  finished_at timestamptz,
  status text not null default 'pending' check (status in ('pending', 'done', 'error')),
  liveness_live boolean,
  liveness_score numeric,
  liveness_text text,
  similarity_score numeric,
  similarity_match boolean,
  decision text check (decision in ('pass', 'manual_review', 'fail')),
  thresholds_version text,
  luxand_raw jsonb,
  calls_reserved integer not null default 2,
  calls_spent integer not null default 0,
  error text
);
create index if not exists face_pilot_results_user_idx
  on public.face_pilot_results(user_id, created_at desc);
create index if not exists face_pilot_results_created_idx
  on public.face_pilot_results(created_at desc);
alter table public.face_pilot_results enable row level security;
revoke all on public.face_pilot_results from public, anon, authenticated;
grant all on public.face_pilot_results to service_role;

-- ¿Puede esta cuenta usar el piloto? Devuelve null si sí, o el código del motivo.
create or replace function public.face_pilot_access_v1(p_user uuid)
returns text
language plpgsql stable security definer set search_path to 'public' as $$
declare v_on boolean; v_env text;
begin
  if p_user is null then return 'not_allowed'; end if;
  select coalesce(luxand_face_pilot_enabled, false) into v_on
    from public.app_settings where id = true;
  if not coalesce(v_on, false) then return 'disabled'; end if;
  select environment into v_env from public.account_runtime_bindings where user_id = p_user;
  if v_env is distinct from 'preview' then return 'not_allowed'; end if;
  return null;
end $$;
revoke all on function public.face_pilot_access_v1(uuid) from public, anon, authenticated;
grant execute on function public.face_pilot_access_v1(uuid) to service_role;

-- Reserva atómica de un intento (2 llamadas: vida + similitud). Aplica interruptor,
-- cuenta de Prueba, tope mensual, tope diario por usuario y separación entre intentos.
create or replace function public.face_pilot_reserve_v1(p_user uuid)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare
  s record; v_err text; v_month_start timestamptz; v_used integer; v_day integer;
  v_last timestamptz; v_id uuid;
begin
  v_err := public.face_pilot_access_v1(p_user);
  if v_err is not null then return jsonb_build_object('ok', false, 'error', v_err); end if;

  perform pg_advisory_xact_lock(hashtext('face_pilot_reserve'));
  select * into s from public.app_settings where id = true;

  v_month_start := date_trunc('month', now());
  select coalesce(sum(case when status = 'pending' then calls_reserved else calls_spent end), 0)
    into v_used from public.face_pilot_results where created_at >= v_month_start;
  if v_used + 2 > coalesce(s.luxand_pilot_monthly_call_cap, 90) then
    return jsonb_build_object('ok', false, 'error', 'monthly_cap', 'used', v_used);
  end if;

  select count(*), max(created_at) into v_day, v_last
    from public.face_pilot_results
    where user_id = p_user and created_at >= now() - interval '24 hours';
  if v_day >= coalesce(s.luxand_pilot_max_per_user_day, 5) then
    return jsonb_build_object('ok', false, 'error', 'daily_limit');
  end if;
  if v_last is not null
     and now() - v_last < make_interval(secs => coalesce(s.luxand_pilot_min_gap_seconds, 10)) then
    return jsonb_build_object('ok', false, 'error', 'too_soon');
  end if;

  insert into public.face_pilot_results(user_id, thresholds_version)
  values (p_user, s.luxand_pilot_thresholds_version)
  returning id into v_id;
  return jsonb_build_object('ok', true, 'id', v_id,
    'liveness_min', s.luxand_pilot_liveness_min,
    'similarity_pass', s.luxand_pilot_similarity_pass,
    'similarity_review', s.luxand_pilot_similarity_review,
    'thresholds_version', s.luxand_pilot_thresholds_version);
end $$;
revoke all on function public.face_pilot_reserve_v1(uuid) from public, anon, authenticated;
grant execute on function public.face_pilot_reserve_v1(uuid) to service_role;

-- Panel: resultados del piloto y gasto del mes (sin imágenes).
create or replace function public.admin_face_pilot_results_v1(p_limit integer default 50)
returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare v_context jsonb; s record; v_used integer;
begin
  if auth.uid() is null or not public.is_admin() then raise exception 'No autorizado'; end if;
  v_context := public.admin_access_context();
  if coalesce(v_context->>'role', '') not in ('super_admin', 'zone_monitor') then
    raise exception 'Requiere rol administrativo central';
  end if;
  select * into s from public.app_settings where id = true;
  select coalesce(sum(case when status = 'pending' then calls_reserved else calls_spent end), 0)
    into v_used from public.face_pilot_results where created_at >= date_trunc('month', now());
  return jsonb_build_object(
    'enabled', coalesce(s.luxand_face_pilot_enabled, false),
    'monthly_cap', s.luxand_pilot_monthly_call_cap,
    'calls_this_month', v_used,
    'results', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
        select r.id, r.created_at, r.status, r.liveness_live, r.liveness_score,
               r.liveness_text, r.similarity_score, r.similarity_match, r.decision,
               r.thresholds_version, r.calls_spent, r.error, r.luxand_raw,
               coalesce(nullif(trim(u.full_name), ''), 'Cuenta de Prueba') as who
        from public.face_pilot_results r left join public.users u on u.id = r.user_id
        order by r.created_at desc
        limit greatest(1, least(coalesce(p_limit, 50), 200))) x), '[]'::jsonb));
end $$;
revoke all on function public.admin_face_pilot_results_v1(integer) from public, anon;
grant execute on function public.admin_face_pilot_results_v1(integer) to authenticated;

-- Panel: lista de interruptores (se conserva la vigente y se agrega 1).
create or replace function public.app_feature_switch_keys_v1()
returns text[]
language sql
immutable
as $$
  select array[
    'coupon_in_offer_mode_enabled','coupon_sequential_dispatch_enabled','coupons_window_enforced',
    'driver_floating_offer_enabled','driver_zone_policy_enabled','map_follow_cards_enabled',
    'moto_offer_unified_enabled','passenger_available_coupons_enabled','passenger_demand_meter_enabled',
    'passenger_home_loyalty_bar_enabled','passenger_home_sheet_collapsible_enabled',
    'passenger_home_top_banner_enabled','passenger_offer_card_v2_enabled',
    'passenger_service_carousel_enabled','passenger_sliding_card_enabled',
    'simulated_drivers_move_enabled','auto_trip_messages_enabled',
    'motocar_coming_soon_enabled','auto_coming_soon_enabled',
    'driver_in_app_navigation_enabled',
    'whatsapp_verification_enabled','whatsapp_verification_critical_enabled',
    'driver_vector_map_test_enabled',
    'luxand_face_pilot_enabled'
  ]
$$;
