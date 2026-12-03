-- Interruptor del panel: avisar al pasajero de los cupones que tiene disponibles
-- («Tienes un cupón de 30%, agrégalo») en la ventana de cupón y junto al precio,
-- por si lo quitó por error. Apagado por defecto.
alter table public.app_settings
  add column if not exists passenger_available_coupons_enabled boolean not null default false;

create or replace function public.admin_passenger_available_coupons_set_v1(p_enabled boolean)
returns boolean
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if not public.is_admin() then
    raise exception 'No autorizado';
  end if;
  update public.app_settings
     set passenger_available_coupons_enabled = coalesce(p_enabled, false)
   where id = true;
  return coalesce(p_enabled, false);
end;
$$;
revoke all on function public.admin_passenger_available_coupons_set_v1(boolean) from public, anon;
grant execute on function public.admin_passenger_available_coupons_set_v1(boolean) to authenticated;

-- Cupones que el pasajero puede usar ahora, validados con las mismas reglas que un código
-- escrito a mano. Solo incluye los de aplicación automática (publicados para todos) y los
-- cupones propios del usuario (regalos/premios); un código privado no se muestra a nadie.
create or replace function public.available_coupons_v1(
  p_channel text, p_lat numeric, p_lng numeric, p_category text, p_fare numeric, p_payment_method text
)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_zone uuid;
  r record;
  v jsonb;
  out jsonb := '[]'::jsonb;
begin
  if v_uid is null or not public.is_account_active() then return '[]'::jsonb; end if;
  if not coalesce((select passenger_available_coupons_enabled from public.app_settings where id = true), false) then
    return '[]'::jsonb;
  end if;
  v_zone := public.service_zone_id_for_point(p_lat, p_lng);
  if v_zone is null then return '[]'::jsonb; end if;

  for r in
    select upper(trim(p.config->>'code')) as code, p.config->>'discount_type' as discount_type,
           nullif(p.config->>'value','')::numeric as value, 'program'::text as kind
      from public.benefit_programs p
     where p.channel = p_channel and p.zone_id = v_zone
       and p.program_type = 'coupon' and p.state = 'active'
       and coalesce(p.config->>'auto_apply', 'false') = 'true'
       and coalesce(trim(p.config->>'code'), '') <> ''
       and (p.starts_at is null or p.starts_at <= now())
       and (p.ends_at is null or p.ends_at > now())
    union all
    select upper(c.code), c.discount_type, c.value, 'user'
      from public.benefit_user_coupons c
     where c.user_id = v_uid and c.zone_id = v_zone and c.channel = p_channel
       and c.state = 'available' and c.expires_at > now()
  loop
    begin
      v := public.validate_benefit_coupon(r.code, p_channel, p_lat, p_lng, p_category, p_fare, p_payment_method);
    exception when others then
      continue;
    end;
    if coalesce((v->>'valid')::boolean, false) and coalesce((v->>'discount')::numeric, 0) > 0 then
      out := out || jsonb_build_array(jsonb_build_object(
        'code', r.code, 'kind', r.kind, 'discount_type', r.discount_type, 'value', r.value,
        'discount', (v->>'discount')::numeric, 'name', v->>'name', 'currency', v->>'currency'));
    end if;
  end loop;
  return out;
end;
$$;
revoke all on function public.available_coupons_v1(text, numeric, numeric, text, numeric, text) from public, anon;
grant execute on function public.available_coupons_v1(text, numeric, numeric, text, numeric, text) to authenticated;
