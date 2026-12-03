-- Horario de uso por cupón y por zona (antes era un interruptor global).
-- Cada cupón guarda en su configuración: window_enabled, window_start_hour,
-- window_end_hour (24 = medianoche). Sin la clave, el cupón funciona las 24 horas.
create or replace function public.coupon_window_settings_v1(p_zone_id uuid, p_code text)
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce(
    (select p.config from public.benefit_programs p
      where p.zone_id = p_zone_id and p.program_type = 'coupon' and p.state = 'active'
        and upper(coalesce(p.config->>'code', '')) = upper(coalesce(p_code, ''))
      limit 1),
    (select bp.config from public.benefit_user_coupons c
      join public.benefit_programs bp on bp.id = c.program_id
      where c.zone_id = p_zone_id and upper(c.code) = upper(coalesce(p_code, ''))
      limit 1),
    '{}'::jsonb);
$$;

create or replace function public.coupon_window_open_for_v1(
  p_zone_id uuid, p_code text, p_at timestamptz default now())
returns boolean
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_cfg jsonb := public.coupon_window_settings_v1(p_zone_id, p_code);
  v_start int; v_end int; v_hour int;
begin
  if coalesce(v_cfg->>'window_enabled', 'false') <> 'true' then return true; end if;
  v_start := coalesce(nullif(v_cfg->>'window_start_hour', '')::int, 6);
  v_end := coalesce(nullif(v_cfg->>'window_end_hour', '')::int, 24);
  v_hour := extract(hour from (p_at at time zone coalesce(
    (select z.timezone from public.service_zones z where z.id = p_zone_id),
    'America/La_Paz')))::int;
  return v_hour >= v_start and v_hour < v_end;
end;
$$;

create or replace function public.coupon_window_message_v1(p_zone_id uuid, p_code text)
returns text
language sql
stable
security definer
set search_path to 'public'
as $$
  select 'Este cupón está disponible de '
    || coalesce(nullif(c->>'window_start_hour', ''), '6') || ':00 a '
    || coalesce(nullif(c->>'window_end_hour', ''), '24') || ':00'
  from (select public.coupon_window_settings_v1(p_zone_id, p_code) as c) t;
$$;

revoke all on function public.coupon_window_settings_v1(uuid, text) from public, anon;
revoke all on function public.coupon_window_open_for_v1(uuid, text, timestamptz) from public, anon;
revoke all on function public.coupon_window_message_v1(uuid, text) from public, anon;
grant execute on function public.coupon_window_open_for_v1(uuid, text, timestamptz) to authenticated;
grant execute on function public.coupon_window_message_v1(uuid, text) to authenticated;

do $mig$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.validate_benefit_coupon(text,text,numeric,numeric,text,numeric,text)'::regprocedure);
  if position('coupon_window_open_for_v1' in v_def) = 0 then
    v_def := replace(v_def,
      'if not public.coupons_window_open_v1(v_zone) then',
      'if not public.coupon_window_open_for_v1(v_zone, v_code) then');
    v_def := replace(v_def,
      '''Los cupones están disponibles de 6:00 a 24:00''',
      'public.coupon_window_message_v1(v_zone, v_code)');
    if position('coupon_window_open_for_v1' in v_def) = 0 then
      raise exception 'No se pudo parchar validate_benefit_coupon';
    end if;
    execute v_def;
  end if;

  v_def := pg_get_functiondef('public.reserve_benefit_coupon_for_request()'::regprocedure);
  if position('coupon_window_open_for_v1' in v_def) = 0 then
    v_def := replace(v_def,
      'if not public.coupons_window_open_v1(new.zone_id) then',
      'if not public.coupon_window_open_for_v1(new.zone_id, new.benefit_coupon_code) then');
    v_def := replace(v_def,
      'raise exception ''Los cupones están disponibles de 6:00 a 24:00'';',
      'raise exception ''%'', public.coupon_window_message_v1(new.zone_id, new.benefit_coupon_code);');
    if position('coupon_window_open_for_v1' in v_def) = 0 then
      raise exception 'No se pudo parchar reserve_benefit_coupon_for_request';
    end if;
    execute v_def;
  end if;
end
$mig$;
