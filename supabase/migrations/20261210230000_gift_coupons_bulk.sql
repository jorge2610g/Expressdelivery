-- Cupones de regalo en tanda (TikTok / impresos). Orden del propietario (2026-12-10).
--
-- Cada cupón de regalo es un programa de beneficio tipo «coupon» con un código propio y
-- max_total_uses = 1 y uses_per_user = 1: sirve UNA vez, para UNA persona. El canje, la
-- reserva, la liberación si se cancela el viaje y la acreditación al conductor (Express cubre
-- el descuento) usan el motor de cupones que ya existe (validate_benefit_coupon,
-- reserve_benefit_coupon_for_request, settle_trip_benefits_for_payment). Aquí NO se toca el
-- cobro de los viajes: solo se añade la generación en tanda y la lista de estado para el panel.
--
-- Interruptor por alcance (entorno + país + zona): gift_coupons_bulk_enabled.
-- Gobierna la generación en el panel (el servidor lo exige). Prueba encendido; Producción sin
-- regla = apagado.

begin;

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
    'mixed_wallet_payment_enabled','gift_coupons_bulk_enabled'
  ]
$function$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('gift_coupons_bulk_enabled', 'preview', true)
on conflict do nothing;

-- Generar una tanda ---------------------------------------------------------------------------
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
    raise exception 'Los cupones de regalo en tanda no están activados para esta zona';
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

  while v_made < p_qty loop
    v_tries := v_tries + 1;
    if v_tries > p_qty * 20 then
      raise exception 'No se pudieron generar códigos únicos; intenta con otro inicio';
    end if;
    -- 8 caracteres aleatorios criptográficos (uuid v4 viene del generador seguro)
    v_bytes := uuid_send(gen_random_uuid());
    v_part := '';
    for i in 0..7 loop
      v_part := v_part || substr(v_alphabet, (get_byte(v_bytes, i) % 32) + 1, 1);
    end loop;
    v_code := v_prefix || '-' || substr(v_part,1,4) || '-' || substr(v_part,5,4);
    begin
      insert into public.benefit_programs(
        id, channel, zone_id, program_type, name, description, config, state, starts_at, ends_at, created_by)
      values (
        gen_random_uuid(), p_channel, p_zone_id, 'coupon',
        left('Regalo · ' || v_campaign || ' · ' || v_code, 100),
        left(coalesce(p_message,''), 1000),
        jsonb_strip_nulls(jsonb_build_object(
          'code', v_code,
          'discount_type', p_discount_type,
          'value', p_value,
          'max_discount', case when p_discount_type = 'percent' and coalesce(p_max_discount,0) > 0 then p_max_discount end,
          'audience', 'passengers',
          'service_mode', 'transport',
          'service_type', 'all',
          'max_total_uses', 1,
          'uses_per_user', 1,
          'gift', true,
          'gift_batch', v_batch,
          'gift_campaign', v_campaign)),
        'active', null, p_ends_at, auth.uid());
      v_made := v_made + 1;
      v_codes := v_codes || to_jsonb(v_code);
    exception when unique_violation then
      null; -- código repetido: se intenta con otro
    end;
  end loop;

  perform public.admin_log_action('gift_coupons_generate', 'benefit_program', v_batch::text,
    jsonb_build_object('channel', p_channel, 'zone_id', p_zone_id, 'campaign', v_campaign,
      'qty', p_qty, 'discount_type', p_discount_type, 'value', p_value));

  return jsonb_build_object('batch', v_batch, 'campaign', v_campaign, 'codes', v_codes);
end
$function$;

-- Lista y estado de los cupones de regalo -------------------------------------------------------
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
  used_by uuid,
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
  select p.config->>'code',
         p.config->>'gift_campaign',
         p.config->>'discount_type',
         nullif(p.config->>'value','')::numeric,
         nullif(p.config->>'max_discount','')::numeric,
         p.ends_at,
         p.created_at,
         case
           when r.state = 'redeemed' then 'used'
           when r.state = 'reserved' then 'reserved'
           when p.ends_at is not null and p.ends_at <= now() then 'expired'
           else 'available'
         end,
         r.user_id,
         r.created_at
  from public.benefit_programs p
  left join lateral (
    select x.state, x.user_id, x.created_at
    from public.benefit_coupon_reservations x
    where x.program_id = p.id and x.channel = p.channel and x.state in ('reserved','redeemed')
    order by x.created_at desc
    limit 1
  ) r on true
  where p.channel = p_channel and p.zone_id = p_zone_id
    and p.program_type = 'coupon'
    and coalesce((p.config->>'gift')::boolean, false)
    and (p_campaign is null or p.config->>'gift_campaign' = p_campaign)
  order by p.created_at desc, p.config->>'code'
  limit greatest(1, least(coalesce(p_limit,500), 2000));
end
$function$;

revoke all on function public.admin_gift_coupons_generate_v1(uuid,text,text,integer,text,text,numeric,numeric,timestamptz,text) from public, anon;
grant execute on function public.admin_gift_coupons_generate_v1(uuid,text,text,integer,text,text,numeric,numeric,timestamptz,text) to authenticated;
revoke all on function public.admin_gift_coupons_list_v1(uuid,text,text,integer) from public, anon;
grant execute on function public.admin_gift_coupons_list_v1(uuid,text,text,integer) to authenticated;

commit;
