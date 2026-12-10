-- Cupones de regalo: el código se CARGA en una sola cuenta (orden del propietario, 2026-12-10).
-- Reemplaza el diseño de 20261210230000 (un programa por código, el primero en usarlo en un viaje
-- se lo quedaba). Ahora:
--   1. El panel genera una tanda: cada código vive en gift_coupon_codes, sin dueño.
--   2. La primera cuenta que escribe el código lo carga (claim_gift_coupon_v1): se crea un cupón
--      personal de esa cuenta (benefit_user_coupons, source_type 'gift') y el código queda ligado.
--      Otra cuenta ya no puede cargarlo. La misma cuenta puede repetir sin efecto.
--   3. Desde ahí funciona como cualquier cupón personal que ya existe: aparece en «cupones
--      disponibles», se reserva al pedir el viaje, vuelve a disponible si el viaje se cancela y
--      se canjea al pagar (Express cubre el descuento y lo acredita al conductor).
-- No se toca el cobro de los viajes. Interruptor por alcance: gift_coupons_bulk_enabled
-- (Prueba encendido; Producción sin regla = apagado). Gobierna generar Y cargar.

begin;

drop function if exists public.admin_gift_coupons_generate_v1(uuid,text,text,integer,text,text,numeric,numeric,timestamptz,text);
drop function if exists public.admin_gift_coupons_list_v1(uuid,text,text,integer);

-- Los cupones de regalo no nacen de un viaje ---------------------------------------------------
alter table public.benefit_user_coupons alter column source_trip_id drop not null;
do $$
declare c text;
begin
  for c in select conname from pg_constraint
    where conrelid = 'public.benefit_user_coupons'::regclass and contype = 'c'
      and pg_get_constraintdef(oid) like '%source_type%'
  loop
    execute format('alter table public.benefit_user_coupons drop constraint %I', c);
  end loop;
end $$;
alter table public.benefit_user_coupons
  add constraint benefit_user_coupons_source_type_check
    check (source_type in ('activation','loyalty','gift')),
  add constraint benefit_user_coupons_trip_required_check
    check (source_type = 'gift' or source_trip_id is not null);

-- Códigos de regalo ----------------------------------------------------------------------------
create table if not exists public.gift_coupon_codes (
  code text primary key check (code ~ '^[A-Z0-9-]{8,24}$'),
  batch_id uuid not null,
  program_id uuid not null references public.benefit_programs(id),
  channel text not null check (channel in ('preview','production')),
  zone_id uuid not null references public.service_zones(id),
  campaign text not null,
  message text not null default '',
  discount_type text not null check (discount_type in ('fixed','percent')),
  value numeric not null check (value > 0),
  max_discount numeric check (max_discount is null or max_discount >= 0),
  ends_at timestamptz not null,
  created_by uuid not null references public.users(id),
  created_at timestamptz not null default now(),
  claimed_by uuid references public.users(id),
  claimed_at timestamptz,
  user_coupon_id uuid references public.benefit_user_coupons(id),
  check ((claimed_by is null) = (claimed_at is null))
);
create index if not exists gift_coupon_codes_scope_idx
  on public.gift_coupon_codes(channel, zone_id, campaign, created_at desc);
alter table public.gift_coupon_codes enable row level security;
revoke all on public.gift_coupon_codes from anon, authenticated;

-- Intentos fallidos de adivinar códigos (freno por cuenta) ----------------------------------------
create table if not exists public.gift_coupon_claim_attempts (
  id bigserial primary key,
  user_id uuid not null,
  created_at timestamptz not null default now()
);
create index if not exists gift_coupon_claim_attempts_idx
  on public.gift_coupon_claim_attempts(user_id, created_at desc);
alter table public.gift_coupon_claim_attempts enable row level security;
revoke all on public.gift_coupon_claim_attempts from anon, authenticated;

-- Generar una tanda (panel) ------------------------------------------------------------------
create or replace function public.admin_gift_coupons_generate_v1(
  p_zone_id uuid,
  p_channel text,
  p_campaign text,
  p_qty integer,
  p_prefix text,
  p_discount_type text,
  p_value numeric,
  p_max_discount numeric,
  p_ends_at timestamptz,
  p_message text default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_context jsonb;
  v_prefix text := upper(regexp_replace(coalesce(p_prefix,'EXP'), '[^A-Za-z0-9]', '', 'g'));
  v_alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_batch uuid := gen_random_uuid();
  v_program uuid := gen_random_uuid();
  v_code text;
  v_made integer := 0;
  v_tries integer := 0;
  v_codes jsonb := '[]'::jsonb;
  v_campaign text := trim(coalesce(p_campaign,''));
  v_bytes bytea;
  v_part text;
  i integer;
begin
  if auth.uid() is null or not public.is_admin()
     or p_channel not in ('preview','production')
     or not public.admin_environment_allowed(p_channel) then
    raise exception 'Acceso a cupones no autorizado';
  end if;
  v_context := public.admin_access_context();
  if coalesce(v_context->>'role','') <> 'super_admin' then
    raise exception 'Solo el superadministrador puede generar cupones';
  end if;
  if v_context->>'zone_id' is not null and (v_context->>'zone_id')::uuid <> p_zone_id then
    raise exception 'Zona administrativa no autorizada';
  end if;
  if not exists (select 1 from public.service_zones z where z.id = p_zone_id and z.active) then
    raise exception 'La zona no existe o está inactiva';
  end if;
  if not public.feature_switch_enabled_v1('gift_coupons_bulk_enabled', auth.uid(), p_zone_id, p_channel) then
    raise exception 'Los cupones de regalo no están activados para esta zona';
  end if;
  if length(v_campaign) < 2 or length(v_campaign) > 60 then
    raise exception 'El nombre de la campaña debe tener entre 2 y 60 caracteres';
  end if;
  if p_qty is null or p_qty < 1 or p_qty > 500 then
    raise exception 'La cantidad debe estar entre 1 y 500';
  end if;
  if length(v_prefix) < 2 or length(v_prefix) > 8 then
    raise exception 'El inicio del código debe tener de 2 a 8 letras o números';
  end if;
  if p_discount_type not in ('percent','fixed') then
    raise exception 'El tipo de descuento debe ser porcentaje o monto fijo';
  end if;
  if coalesce(p_value,0) <= 0 then
    raise exception 'El descuento debe ser mayor que cero';
  end if;
  if p_discount_type = 'percent' and p_value > 100 then
    raise exception 'El porcentaje no puede superar 100';
  end if;
  if coalesce(p_max_discount,0) < 0 then
    raise exception 'El tope por viaje no puede ser negativo';
  end if;
  if p_ends_at is null or p_ends_at <= now() then
    raise exception 'La fecha de vencimiento debe ser futura';
  end if;

  -- Programa contenedor de la tanda (sin código propio: los cupones salen de gift_coupon_codes)
  insert into public.benefit_programs(id, channel, zone_id, program_type, name, description, config, state, starts_at, ends_at, created_by)
  values (v_program, p_channel, p_zone_id, 'coupon',
    left('Regalo · ' || v_campaign, 100), left(coalesce(p_message,''), 1000),
    jsonb_build_object('gift', true, 'gift_batch', v_batch, 'gift_campaign', v_campaign,
      'audience', 'passengers', 'service_mode', 'transport', 'service_type', 'all'),
    'active', null, p_ends_at, auth.uid());

  while v_made < p_qty loop
    v_tries := v_tries + 1;
    if v_tries > p_qty * 20 then
      raise exception 'No se pudieron generar códigos únicos; intenta con otro inicio';
    end if;
    v_bytes := uuid_send(gen_random_uuid());
    v_part := '';
    for i in 0..7 loop
      v_part := v_part || substr(v_alphabet, (get_byte(v_bytes, i) % 32) + 1, 1);
    end loop;
    v_code := v_prefix || '-' || substr(v_part,1,4) || '-' || substr(v_part,5,4);
    if exists (select 1 from public.benefit_programs p where upper(coalesce(p.config->>'code','')) = v_code)
       or exists (select 1 from public.benefit_user_coupons c where c.code = v_code) then
      continue;
    end if;
    begin
      insert into public.gift_coupon_codes(code, batch_id, program_id, channel, zone_id, campaign, message,
        discount_type, value, max_discount, ends_at, created_by)
      values (v_code, v_batch, v_program, p_channel, p_zone_id, v_campaign, left(coalesce(p_message,''), 200),
        p_discount_type, p_value,
        case when p_discount_type = 'percent' and coalesce(p_max_discount,0) > 0 then p_max_discount end,
        p_ends_at, auth.uid());
      v_made := v_made + 1;
      v_codes := v_codes || to_jsonb(v_code);
    exception when unique_violation then
      null;
    end;
  end loop;

  perform public.admin_log_action('gift_coupons_generate', 'benefit_program', v_batch::text,
    jsonb_build_object('channel', p_channel, 'zone_id', p_zone_id, 'campaign', v_campaign,
      'qty', p_qty, 'discount_type', p_discount_type, 'value', p_value));

  return jsonb_build_object('batch', v_batch, 'campaign', v_campaign, 'codes', v_codes);
end
$function$;

-- Lista y estado (panel) ----------------------------------------------------------------------
create or replace function public.admin_gift_coupons_list_v1(
  p_zone_id uuid,
  p_channel text,
  p_campaign text default null,
  p_limit integer default 500
) returns table (
  code text,
  campaign text,
  discount_type text,
  value numeric,
  max_discount numeric,
  ends_at timestamptz,
  created_at timestamptz,
  status text,
  claimed_by uuid,
  claimed_by_name text,
  claimed_at timestamptz,
  used_at timestamptz
)
language plpgsql
stable
security definer
set search_path = public
as $function$
declare v_context jsonb;
begin
  if auth.uid() is null or not public.is_admin()
     or p_channel not in ('preview','production')
     or not public.admin_environment_allowed(p_channel) then
    raise exception 'Acceso a cupones no autorizado';
  end if;
  v_context := public.admin_access_context();
  if v_context->>'zone_id' is not null and (v_context->>'zone_id')::uuid <> p_zone_id then
    raise exception 'Zona administrativa no autorizada';
  end if;
  return query
  select g.code, g.campaign, g.discount_type, g.value, g.max_discount, g.ends_at, g.created_at,
         case
           when c.state = 'redeemed' then 'used'
           when c.state = 'reserved' then 'reserved'
           when g.claimed_by is not null then 'claimed'
           when g.ends_at <= now() then 'expired'
           else 'available'
         end,
         g.claimed_by, u.full_name, g.claimed_at,
         (select t.completed_at from public.trips t where t.id = c.redeemed_trip_id)
  from public.gift_coupon_codes g
  left join public.benefit_user_coupons c on c.id = g.user_coupon_id
  left join public.users u on u.id = g.claimed_by
  where g.channel = p_channel and g.zone_id = p_zone_id
    and (p_campaign is null or g.campaign = p_campaign)
  order by g.created_at desc, g.code
  limit greatest(1, least(coalesce(p_limit,500), 2000));
end
$function$;

-- Cargar un código en la cuenta (pasajero) -----------------------------------------------------
create or replace function public.claim_gift_coupon_v1(p_code text, p_channel text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_uid uuid := auth.uid();
  v_runtime jsonb;
  v_code text := upper(trim(coalesce(p_code,'')));
  v_row public.gift_coupon_codes%rowtype;
  v_cid uuid;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;
  if p_channel not in ('preview','production') then
    raise exception 'Entorno de datos no autorizado';
  end if;
  v_runtime := public.resolve_current_runtime_environment();
  if coalesce((v_runtime->>'allowed')::boolean,false) = false
     or (v_runtime->>'environment') is distinct from p_channel then
    raise exception 'Entorno de datos no autorizado';
  end if;

  -- Un código que no tiene la forma de un regalo es un cupón normal: no es asunto de esta función.
  if v_code !~ '^[A-Z0-9]{2,8}-[A-Z0-9]{4}-[A-Z0-9]{4}$' then
    return jsonb_build_object('ok', false, 'status', 'not_gift');
  end if;

  if (select count(*) from public.gift_coupon_claim_attempts a
        where a.user_id = v_uid and a.created_at > now() - interval '1 hour') >= 10 then
    return jsonb_build_object('ok', false, 'status', 'throttled',
      'message', 'Demasiados intentos. Prueba de nuevo en una hora.');
  end if;

  select * into v_row from public.gift_coupon_codes g
  where g.code = v_code and g.channel = p_channel
  for update;
  if not found then
    -- Puede ser un cupón normal con forma parecida; solo cuenta como intento fallido.
    insert into public.gift_coupon_claim_attempts(user_id) values (v_uid);
    return jsonb_build_object('ok', false, 'status', 'not_gift');
  end if;

  if v_row.claimed_by = v_uid then
    return jsonb_build_object('ok', true, 'status', 'already_yours',
      'message', 'Este cupón ya está en tu cuenta.');
  end if;
  if v_row.claimed_by is not null then
    return jsonb_build_object('ok', false, 'status', 'taken',
      'message', 'Este cupón ya fue cargado en otra cuenta.');
  end if;
  if v_row.ends_at <= now() then
    return jsonb_build_object('ok', false, 'status', 'expired',
      'message', 'Este cupón ya venció.');
  end if;
  if not public.feature_switch_enabled_v1('gift_coupons_bulk_enabled', v_uid, v_row.zone_id, p_channel) then
    return jsonb_build_object('ok', false, 'status', 'disabled',
      'message', 'Los cupones de regalo todavía no están disponibles.');
  end if;

  insert into public.benefit_user_coupons(program_id, user_id, source_trip_id, channel, zone_id, code,
    discount_type, value, max_discount, source_type, expires_at)
  values (v_row.program_id, v_uid, null, v_row.channel, v_row.zone_id, v_row.code,
    v_row.discount_type, v_row.value, v_row.max_discount, 'gift', v_row.ends_at)
  returning id into v_cid;

  update public.gift_coupon_codes
     set claimed_by = v_uid, claimed_at = now(), user_coupon_id = v_cid
   where code = v_row.code;

  return jsonb_build_object('ok', true, 'status', 'claimed',
    'discount_type', v_row.discount_type, 'value', v_row.value, 'max_discount', v_row.max_discount,
    'expires_at', v_row.ends_at,
    'message', 'Cupón de regalo guardado en tu cuenta.');
end
$function$;

revoke all on function public.admin_gift_coupons_generate_v1(uuid,text,text,integer,text,text,numeric,numeric,timestamptz,text) from public, anon;
grant execute on function public.admin_gift_coupons_generate_v1(uuid,text,text,integer,text,text,numeric,numeric,timestamptz,text) to authenticated;
revoke all on function public.admin_gift_coupons_list_v1(uuid,text,text,integer) from public, anon;
grant execute on function public.admin_gift_coupons_list_v1(uuid,text,text,integer) to authenticated;
revoke all on function public.claim_gift_coupon_v1(text,text) from public, anon;
grant execute on function public.claim_gift_coupon_v1(text,text) to authenticated;

commit;
