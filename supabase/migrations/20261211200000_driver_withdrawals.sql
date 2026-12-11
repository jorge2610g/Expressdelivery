-- Retiro de saldo del conductor. Orden del propietario (2026-12-11).
--
-- Solo es retirable lo que Express carga al conductor por beneficios dados a pasajeros
-- (cupones y viajes gratis: movimientos con referencia 'benefit:coupon:%'). Las recargas del
-- propio conductor, los bonos/desafíos y los demás ajustes NO se retiran: se gastan en la app.
--
-- Interruptor por alcance (entorno + país + zona): driver_withdrawals_enabled.
-- Nace ENCENDIDO solo en Prueba; en Producción apagado (sin regla = apagado).
--
-- Reglas configurables por zona en el panel: monto mínimo y máximo, cuántos retiros por día,
-- semana y mes, y comisión (sí/no, monto fijo o porcentaje; por ahora 0).

begin;

-- 1. Interruptor por alcance --------------------------------------------------------------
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
    'passenger_identity_verification_enabled','rain_surcharge_enabled','rain_simulation_iquique_enabled',
    'didit_id_reader_enabled','zego_calls_enabled',
    'call_normal_enabled','call_whatsapp_enabled',
    'mixed_wallet_payment_enabled','gift_coupons_bulk_enabled',
    'wallet_balance_check_enabled','wallet_fixed_price_enabled',
    'scheduled_fixed_price_enabled','driver_withdrawals_enabled'
  ]
$function$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('driver_withdrawals_enabled', 'preview', true)
on conflict do nothing;

-- 2. Reglas por zona -----------------------------------------------------------------------
create table if not exists public.wallet_withdrawal_settings (
  channel text not null check (channel in ('preview','production')),
  zone_id uuid not null references public.service_zones(id) on delete cascade,
  min_amount numeric(12,2) not null default 1 check (min_amount > 0),
  max_amount numeric(12,2) check (max_amount is null or max_amount > 0),
  max_per_day integer check (max_per_day is null or max_per_day >= 1),
  max_per_week integer check (max_per_week is null or max_per_week >= 1),
  max_per_month integer check (max_per_month is null or max_per_month >= 1),
  fee_enabled boolean not null default false,
  fee_type text not null default 'fixed' check (fee_type in ('fixed','percent')),
  fee_value numeric(12,2) not null default 0 check (fee_value >= 0),
  updated_by uuid,
  updated_at timestamptz not null default now(),
  primary key (channel, zone_id),
  check (max_amount is null or max_amount >= min_amount),
  check (fee_type <> 'percent' or fee_value <= 100)
);
alter table public.wallet_withdrawal_settings enable row level security;
revoke all on public.wallet_withdrawal_settings from public, anon, authenticated;

alter table public.wallet_withdrawal_requests
  add column if not exists fee_amount numeric(12,2) not null default 0 check (fee_amount >= 0),
  add column if not exists net_amount numeric(12,2);

-- 3. Cálculo del saldo retirable -----------------------------------------------------------
create or replace function public.wallet_withdrawal_fee_v1(p_amount numeric, p_enabled boolean, p_type text, p_value numeric)
returns numeric
language sql
immutable
as $$
  select case
    when not coalesce(p_enabled, false) or coalesce(p_value, 0) <= 0 then 0::numeric
    when p_type = 'percent' then least(round(p_amount * p_value / 100, 2), greatest(p_amount - 0.01, 0))
    else least(p_value, greatest(p_amount - 0.01, 0))
  end
$$;
revoke all on function public.wallet_withdrawal_fee_v1(numeric, boolean, text, numeric) from public, anon, authenticated;

-- retirable = min(saldo disponible, beneficios de pasajeros recibidos - retiros ya pedidos/pagados).
-- Lo que el conductor gasta de su billetera se descuenta primero de lo no retirable.
create or replace function public.driver_withdrawable_v1(p_user uuid, p_country text, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_balance numeric; v_held numeric; v_pending numeric; v_earned numeric; v_withdrawn numeric;
  v_retirable numeric; v_non numeric;
begin
  select coalesce(w.balance, 0) into v_balance from public.wallet_country_accounts w
   where w.user_id = p_user and w.country_code = p_country and w.channel = p_channel;
  v_balance := coalesce(v_balance, 0);
  v_held := public.mixed_wallet_held_total_v1(p_user, p_country, p_channel);
  select coalesce(sum(q.amount), 0) into v_pending from public.wallet_withdrawal_requests q
   where q.user_id = p_user and q.country_code = p_country and q.channel = p_channel and q.status = 'pending';
  select coalesce(sum(q.amount), 0) into v_withdrawn from public.wallet_withdrawal_requests q
   where q.user_id = p_user and q.country_code = p_country and q.channel = p_channel and q.status in ('pending','paid');
  select coalesce(sum(t.amount), 0) into v_earned from public.wallet_transactions t
   where t.user_id = p_user and t.country_code = p_country and t.channel = p_channel
     and t.status = 'completed' and t.reference like 'benefit:coupon:%';
  v_retirable := greatest(0, least(v_balance - v_held - v_pending, v_earned - v_withdrawn));
  v_non := greatest(0, v_balance - v_held - v_pending - v_retirable);
  return jsonb_build_object('balance', v_balance, 'held', v_held, 'pending', v_pending,
    'retirable', v_retirable, 'non_retirable', v_non);
end;
$$;
revoke all on function public.driver_withdrawable_v1(uuid, text, text) from public, anon, authenticated;

-- 4. Estado para la app del conductor --------------------------------------------------------
create or replace function public.driver_withdrawal_status_v1()
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_channel text; v_zone uuid; v_country text; v_currency text; v_tz text;
  b jsonb; st public.wallet_withdrawal_settings%rowtype;
  v_min numeric := 1; v_max numeric; v_pd int; v_pw int; v_pm int;
  v_fee_en boolean := false; v_fee_t text := 'fixed'; v_fee_v numeric := 0;
  v_ud int; v_uw int; v_um int; v_reason text; v_retirable numeric; v_hist jsonb;
begin
  if v_uid is null then return jsonb_build_object('enabled', false); end if;
  v_channel := public.feature_switch_env_v1(v_uid);
  select dp.zone_id into v_zone from public.driver_profiles dp where dp.id = v_uid;
  if v_zone is null then return jsonb_build_object('enabled', false); end if;
  if not public.feature_switch_enabled_v1('driver_withdrawals_enabled', v_uid, v_zone, v_channel) then
    return jsonb_build_object('enabled', false);
  end if;
  select z.country_code, upper(z.currency_code), coalesce(z.timezone, 'America/La_Paz')
    into v_country, v_currency, v_tz from public.service_zones z where z.id = v_zone;
  if v_country is null then return jsonb_build_object('enabled', false); end if;

  select * into st from public.wallet_withdrawal_settings s where s.channel = v_channel and s.zone_id = v_zone;
  if found then
    v_min := st.min_amount; v_max := st.max_amount; v_pd := st.max_per_day; v_pw := st.max_per_week; v_pm := st.max_per_month;
    v_fee_en := st.fee_enabled; v_fee_t := st.fee_type; v_fee_v := st.fee_value;
  end if;

  b := public.driver_withdrawable_v1(v_uid, v_country, v_channel);
  v_retirable := (b->>'retirable')::numeric;

  select count(*) filter (where q.created_at >= date_trunc('day', now() at time zone v_tz) at time zone v_tz),
         count(*) filter (where q.created_at >= date_trunc('week', now() at time zone v_tz) at time zone v_tz),
         count(*) filter (where q.created_at >= date_trunc('month', now() at time zone v_tz) at time zone v_tz)
    into v_ud, v_uw, v_um
    from public.wallet_withdrawal_requests q
   where q.user_id = v_uid and q.channel = v_channel and q.status in ('pending','paid');

  v_reason := case
    when (b->>'pending')::numeric > 0 then 'Ya tienes un retiro pendiente.'
    when v_pd is not null and v_ud >= v_pd then 'Llegaste al límite de retiros de hoy.'
    when v_pw is not null and v_uw >= v_pw then 'Llegaste al límite de retiros de esta semana.'
    when v_pm is not null and v_um >= v_pm then 'Llegaste al límite de retiros de este mes.'
    when v_retirable < v_min then 'Necesitas al menos ' || v_currency || ' ' || trim(to_char(v_min, 'FM999999990.00')) || ' retirables.'
    else null end;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc), '[]'::jsonb) into v_hist
  from (select q.id, q.amount, q.fee_amount, coalesce(q.net_amount, q.amount) as net_amount, q.status,
               q.method, q.created_at, q.resolution_note
          from public.wallet_withdrawal_requests q
         where q.user_id = v_uid and q.channel = v_channel
         order by q.created_at desc limit 10) x;

  return jsonb_build_object(
    'enabled', true, 'currency', v_currency,
    'balance', b->'balance', 'retirable', b->'retirable', 'non_retirable', b->'non_retirable',
    'pending_amount', b->'pending',
    'min_amount', v_min, 'max_amount', v_max,
    'limits', jsonb_build_object('day', v_pd, 'week', v_pw, 'month', v_pm),
    'used', jsonb_build_object('day', v_ud, 'week', v_uw, 'month', v_um),
    'fee_enabled', v_fee_en, 'fee_type', v_fee_t, 'fee_value', v_fee_v,
    'can_request', v_reason is null, 'blocked_reason', v_reason,
    'history', v_hist);
end;
$$;
revoke all on function public.driver_withdrawal_status_v1() from public, anon;
grant execute on function public.driver_withdrawal_status_v1() to authenticated;

-- 5. Pedir un retiro (misma firma que la anterior; ahora con interruptor y reglas) --------------
create or replace function public.request_wallet_withdrawal_v1(p_amount numeric, p_method text default null, p_destination text default null)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_channel text; v_zone uuid; v_country text; v_currency text; v_tz text;
  b jsonb; st public.wallet_withdrawal_settings%rowtype;
  v_min numeric := 1; v_max numeric; v_pd int; v_pw int; v_pm int;
  v_fee_en boolean := false; v_fee_t text := 'fixed'; v_fee_v numeric := 0;
  v_fee numeric; v_id uuid;
  v_method text := lower(trim(coalesce(p_method, '')));
  v_dest text := left(nullif(trim(coalesce(p_destination, '')), ''), 300);
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  select dp.zone_id into v_zone from public.driver_profiles dp where dp.id = v_uid;
  if v_zone is null then raise exception 'Los retiros son solo para conductores'; end if;
  v_channel := public.feature_switch_env_v1(v_uid);
  if not public.feature_switch_enabled_v1('driver_withdrawals_enabled', v_uid, v_zone, v_channel) then
    raise exception 'Los retiros todavía no están disponibles en tu zona';
  end if;
  if p_amount is null or p_amount <= 0 or p_amount > 10000000 then raise exception 'Importe inválido'; end if;
  if v_method not in ('bank','qr','cash') then raise exception 'Elige cómo quieres recibir el dinero'; end if;
  if v_method <> 'cash' and v_dest is null then raise exception 'Indica la cuenta o el QR donde recibirás el dinero'; end if;

  select z.country_code, upper(z.currency_code), coalesce(z.timezone, 'America/La_Paz')
    into v_country, v_currency, v_tz from public.service_zones z where z.id = v_zone;
  if v_country is null then raise exception 'No se pudo determinar tu país'; end if;

  perform pg_advisory_xact_lock(hashtextextended('wallet-withdrawal:' || v_uid::text, 0));

  select * into st from public.wallet_withdrawal_settings s where s.channel = v_channel and s.zone_id = v_zone;
  if found then
    v_min := st.min_amount; v_max := st.max_amount; v_pd := st.max_per_day; v_pw := st.max_per_week; v_pm := st.max_per_month;
    v_fee_en := st.fee_enabled; v_fee_t := st.fee_type; v_fee_v := st.fee_value;
  end if;

  if exists (select 1 from public.wallet_withdrawal_requests q where q.user_id = v_uid and q.status = 'pending' and q.channel = v_channel) then
    raise exception 'Ya tienes un retiro pendiente';
  end if;
  if p_amount < v_min then
    raise exception 'El monto mínimo de retiro es % %', v_currency, trim(to_char(v_min, 'FM999999990.00'));
  end if;
  if v_max is not null and p_amount > v_max then
    raise exception 'El monto máximo por retiro es % %', v_currency, trim(to_char(v_max, 'FM999999990.00'));
  end if;
  if v_pd is not null and (select count(*) from public.wallet_withdrawal_requests q
        where q.user_id = v_uid and q.channel = v_channel and q.status in ('pending','paid')
          and q.created_at >= date_trunc('day', now() at time zone v_tz) at time zone v_tz) >= v_pd then
    raise exception 'Llegaste al límite de retiros de hoy';
  end if;
  if v_pw is not null and (select count(*) from public.wallet_withdrawal_requests q
        where q.user_id = v_uid and q.channel = v_channel and q.status in ('pending','paid')
          and q.created_at >= date_trunc('week', now() at time zone v_tz) at time zone v_tz) >= v_pw then
    raise exception 'Llegaste al límite de retiros de esta semana';
  end if;
  if v_pm is not null and (select count(*) from public.wallet_withdrawal_requests q
        where q.user_id = v_uid and q.channel = v_channel and q.status in ('pending','paid')
          and q.created_at >= date_trunc('month', now() at time zone v_tz) at time zone v_tz) >= v_pm then
    raise exception 'Llegaste al límite de retiros de este mes';
  end if;

  b := public.driver_withdrawable_v1(v_uid, v_country, v_channel);
  if p_amount > (b->>'retirable')::numeric then
    raise exception 'Solo puedes retirar lo recibido por cupones y viajes gratis. Disponible: % %',
      v_currency, trim(to_char((b->>'retirable')::numeric, 'FM999999990.00'));
  end if;

  v_fee := public.wallet_withdrawal_fee_v1(p_amount, v_fee_en, v_fee_t, v_fee_v);
  insert into public.wallet_withdrawal_requests(user_id, channel, country_code, currency, amount, method, destination, fee_amount, net_amount)
  values (v_uid, v_channel, v_country, v_currency, p_amount, v_method, v_dest, v_fee, p_amount - v_fee)
  returning id into v_id;
  return jsonb_build_object('ok', true, 'id', v_id, 'fee_amount', v_fee, 'net_amount', p_amount - v_fee);
end;
$function$;
revoke all on function public.request_wallet_withdrawal_v1(numeric, text, text) from public, anon;
grant execute on function public.request_wallet_withdrawal_v1(numeric, text, text) to authenticated;

-- 6. Panel: la lista de retiros muestra comisión y neto ---------------------------------------
create or replace function public.admin_wallet_withdrawals_v1(p_zone_id uuid, p_status text default 'pending', p_search text default null, p_limit integer default 100)
returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  s jsonb; v_zone uuid; v_channel text; v_country text; v_currency text;
  v_status text := lower(trim(coalesce(p_status,'pending')));
  v_search text := nullif(trim(coalesce(p_search,'')),'');
  r jsonb;
begin
  if v_status not in ('pending','paid','rejected','all') then raise exception 'Estado inválido'; end if;
  s := public.admin_wallet_scope_v1(p_zone_id);
  v_zone := (s->>'zone_id')::uuid; v_channel := s->>'channel';
  v_country := s->>'country_code'; v_currency := s->>'currency_code';
  select jsonb_build_object('currency_code', v_currency, 'rows', coalesce(jsonb_agg(to_jsonb(x)), '[]'::jsonb)) into r
  from (
    select q.id, q.user_id, u.full_name, u.phone, au.email, q.amount, q.currency,
           q.method, q.destination, q.status, q.created_at, q.resolved_at, q.resolution_note,
           q.fee_amount, coalesce(q.net_amount, q.amount) as net_amount,
           coalesce(w.balance,0) as balance
    from public.wallet_withdrawal_requests q
    join public.users u on u.id = q.user_id
    left join auth.users au on au.id = u.id
    left join public.driver_profiles dp on dp.id = u.id
    left join public.wallet_country_accounts w on w.user_id = q.user_id and w.country_code = q.country_code and w.channel = q.channel
    where q.channel = v_channel and q.country_code = v_country
      and (dp.zone_id = v_zone or (dp.id is null and u.last_zone_id = v_zone))
      and (v_status = 'all' or q.status = v_status)
      and (v_search is null or u.full_name ilike '%'||v_search||'%' or coalesce(u.phone,'') ilike '%'||v_search||'%' or coalesce(au.email,'') ilike '%'||v_search||'%')
    order by case when q.status='pending' then 0 else 1 end, q.created_at desc
    limit greatest(1, least(coalesce(p_limit,100),300))
  ) x;
  return r;
end; $function$;

-- 7. Panel: leer y guardar las reglas de la zona ------------------------------------------------
create or replace function public.admin_wallet_withdrawal_settings_v1(p_zone_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  s jsonb; v_zone uuid; v_channel text; st public.wallet_withdrawal_settings%rowtype;
begin
  s := public.admin_wallet_scope_v1(p_zone_id);
  v_zone := (s->>'zone_id')::uuid; v_channel := s->>'channel';
  select * into st from public.wallet_withdrawal_settings x where x.channel = v_channel and x.zone_id = v_zone;
  return jsonb_build_object(
    'zone_id', v_zone, 'currency_code', s->>'currency_code', 'configured', found,
    'min_amount', case when found then st.min_amount else 1 end,
    'max_amount', case when found then st.max_amount else null end,
    'max_per_day', case when found then st.max_per_day else null end,
    'max_per_week', case when found then st.max_per_week else null end,
    'max_per_month', case when found then st.max_per_month else null end,
    'fee_enabled', case when found then st.fee_enabled else false end,
    'fee_type', case when found then st.fee_type else 'fixed' end,
    'fee_value', case when found then st.fee_value else 0 end);
end; $$;
revoke all on function public.admin_wallet_withdrawal_settings_v1(uuid) from public, anon;
grant execute on function public.admin_wallet_withdrawal_settings_v1(uuid) to authenticated;

create or replace function public.admin_set_wallet_withdrawal_settings_v1(
  p_zone_id uuid, p_min_amount numeric, p_max_amount numeric,
  p_max_per_day integer, p_max_per_week integer, p_max_per_month integer,
  p_fee_enabled boolean, p_fee_type text, p_fee_value numeric)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $$
declare
  s jsonb; v_zone uuid; v_channel text;
begin
  s := public.admin_wallet_scope_v1(p_zone_id);
  if s->>'role' <> 'super_admin' then raise exception 'Solo el administrador principal cambia las reglas de retiro'; end if;
  v_zone := (s->>'zone_id')::uuid; v_channel := s->>'channel';
  if p_min_amount is null or p_min_amount <= 0 then raise exception 'El monto mínimo debe ser mayor que cero'; end if;
  if p_max_amount is not null and p_max_amount < p_min_amount then raise exception 'El monto máximo no puede ser menor que el mínimo'; end if;
  if coalesce(p_max_per_day, 1) < 1 or coalesce(p_max_per_week, 1) < 1 or coalesce(p_max_per_month, 1) < 1 then
    raise exception 'Los límites de retiros deben ser 1 o más (o vacío para sin límite)';
  end if;
  if coalesce(p_fee_type, 'fixed') not in ('fixed','percent') then raise exception 'Tipo de comisión inválido'; end if;
  if coalesce(p_fee_value, 0) < 0 or (p_fee_type = 'percent' and coalesce(p_fee_value, 0) > 100) then
    raise exception 'Comisión inválida';
  end if;
  insert into public.wallet_withdrawal_settings(channel, zone_id, min_amount, max_amount, max_per_day, max_per_week, max_per_month,
                                                fee_enabled, fee_type, fee_value, updated_by, updated_at)
  values (v_channel, v_zone, p_min_amount, p_max_amount, p_max_per_day, p_max_per_week, p_max_per_month,
          coalesce(p_fee_enabled, false), coalesce(p_fee_type, 'fixed'), coalesce(p_fee_value, 0), auth.uid(), now())
  on conflict (channel, zone_id) do update set
    min_amount = excluded.min_amount, max_amount = excluded.max_amount,
    max_per_day = excluded.max_per_day, max_per_week = excluded.max_per_week, max_per_month = excluded.max_per_month,
    fee_enabled = excluded.fee_enabled, fee_type = excluded.fee_type, fee_value = excluded.fee_value,
    updated_by = excluded.updated_by, updated_at = excluded.updated_at;
  perform public.admin_log_action('wallet_withdrawal_settings_updated', 'service_zone', v_zone::text,
    jsonb_build_object('min', p_min_amount, 'max', p_max_amount, 'day', p_max_per_day, 'week', p_max_per_week,
                       'month', p_max_per_month, 'fee_enabled', p_fee_enabled, 'fee_type', p_fee_type, 'fee_value', p_fee_value));
  return jsonb_build_object('ok', true);
end; $$;
revoke all on function public.admin_set_wallet_withdrawal_settings_v1(uuid, numeric, numeric, integer, integer, integer, boolean, text, numeric) from public, anon;
grant execute on function public.admin_set_wallet_withdrawal_settings_v1(uuid, numeric, numeric, integer, integer, integer, boolean, text, numeric) to authenticated;

commit;
