-- El pasajero puede escribir el código de regalo sin guiones (EXPD6A9AEGD en vez de EXP-D6A9-AEGD),
-- en minúsculas o con espacios. Solo se reformatea si el código con guiones existe como regalo;
-- si no, se sigue tratando como cupón normal (sin contar un intento fallido).
create or replace function public.claim_gift_coupon_v1(p_code text, p_channel text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_runtime jsonb;
  v_code text := upper(trim(coalesce(p_code,'')));
  v_plain text;
  v_candidate text;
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

  if v_code !~ '^[A-Z0-9]{2,8}-[A-Z0-9]{4}-[A-Z0-9]{4}$' then
    v_plain := regexp_replace(v_code, '[^A-Z0-9]', '', 'g');
    if length(v_plain) between 10 and 16 then
      v_candidate := left(v_plain, length(v_plain) - 8) || '-' ||
                     substr(v_plain, length(v_plain) - 7, 4) || '-' || right(v_plain, 4);
      if exists (select 1 from public.gift_coupon_codes g
                  where g.code = v_candidate and g.channel = p_channel) then
        v_code := v_candidate;
      end if;
    end if;
  end if;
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
