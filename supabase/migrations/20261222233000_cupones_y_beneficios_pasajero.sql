-- Pantalla «Cupones y beneficios» del pasajero: su viaje gratis, los cupones que esa
-- persona puede usar de verdad y los que ya usó, con nombre.
create or replace function public.passenger_benefits_v1(p_channel text default 'production')
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare
  v_uid uuid := auth.uid();
  v_runtime jsonb;
  v_zone uuid;
  v_currency text;
  v_free jsonb;
  v_free_id uuid;
  v_has_trips boolean;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;
  v_runtime := public.resolve_current_runtime_environment();
  if p_channel is null or p_channel not in ('preview', 'production')
     or coalesce((v_runtime->>'allowed')::boolean, false) = false
     or (v_runtime->>'environment') is distinct from p_channel then
    raise exception 'Entorno de datos no autorizado';
  end if;
  select z.id, z.currency_code into v_zone, v_currency
  from public.users u join public.service_zones z on z.id = u.last_zone_id and z.active
  where u.id = v_uid;
  if v_zone is null then
    return jsonb_build_object('free_trip', null, 'coupons', '[]'::jsonb, 'history', '[]'::jsonb);
  end if;

  v_free := public.benefit_loyalty_progress_v1(p_channel)->0;
  if v_free is not null then
    select c.id into v_free_id from public.benefit_user_coupons c
    where c.program_id = (v_free->>'program_id')::uuid and c.user_id = v_uid
      and c.zone_id = v_zone and c.channel = p_channel
      and c.state = 'available' and c.expires_at > now()
    order by c.expires_at limit 1;
    v_free := v_free || jsonb_build_object(
      'coupon_available', v_free_id is not null,
      'code', (select c.code from public.benefit_user_coupons c where c.id = v_free_id),
      'expires_at', (select c.expires_at from public.benefit_user_coupons c where c.id = v_free_id),
      'service_type', (select p.config->>'service_type' from public.benefit_programs p
                       where p.id = (v_free->>'program_id')::uuid));
  end if;

  v_has_trips := exists (select 1 from public.trips t
    where t.passenger_id = v_uid and t.channel = p_channel
      and t.status = 'completed' and t.payment_status = 'paid');

  return jsonb_build_object(
    'currency', v_currency,
    'free_trip', v_free,
    'coupons', coalesce((
      select jsonb_agg(q.item order by q.ends nulls last) from (
        -- Los suyos, menos el viaje gratis que ya sale en su tarjeta.
        select c.expires_at ends, jsonb_build_object(
          'code', c.code,
          'name', case when c.source_type = 'loyalty' then 'Viaje gratis' else p.name end,
          'discount_type', c.discount_type, 'value', c.value, 'max_discount', c.max_discount,
          'expires_at', c.expires_at, 'service_type', p.config->>'service_type') item
        from public.benefit_user_coupons c
        join public.benefit_programs p on p.id = c.program_id
        where c.user_id = v_uid and c.zone_id = v_zone and c.channel = p_channel
          and c.state = 'available' and c.expires_at > now()
          and c.id is distinct from v_free_id
        union all
        -- Los que valen para todos, con las mismas reglas de validate_benefit_coupon.
        select p.ends_at, jsonb_build_object(
          'code', upper(trim(p.config->>'code')),
          'name', case when p.config->>'first_ride_only' = 'true'
                       then 'Cupón de primer viaje' else p.name end,
          'discount_type', p.config->>'discount_type',
          'value', nullif(p.config->>'value', '')::numeric,
          'max_discount', nullif(p.config->>'max_discount', '')::numeric,
          'expires_at', p.ends_at, 'service_type', p.config->>'service_type')
        from public.benefit_programs p
        where p.channel = p_channel and p.zone_id = v_zone
          and p.program_type = 'coupon' and p.state = 'active'
          and coalesce(trim(p.config->>'code'), '') <> ''
          and (p.starts_at is null or p.starts_at <= now())
          and (p.ends_at is null or p.ends_at > now())
          and coalesce(p.config->>'audience', 'passengers') in ('passengers', 'clients')
          and coalesce(p.config->>'service_mode', 'transport') in ('transport', 'taxi')
          and p.config->>'discount_type' in ('fixed', 'percent')
          and coalesce(nullif(p.config->>'value', '')::numeric, 0) > 0
          -- Solo los que se ponen solos: un código privado no se le muestra a todos.
          and p.config->>'auto_apply' = 'true'
          and not (v_has_trips and (p.config->>'first_ride_only' = 'true'
                                    or p.config->>'target_audience' = 'new'))
          and not (not v_has_trips and p.config->>'target_audience' = 'returning')
          and not (p.config->>'first_ride_only' = 'true' and exists (
            select 1 from public.benefit_coupon_reservations r
            where r.program_id = p.id and r.user_id = v_uid and r.state in ('reserved', 'redeemed')))
          and (nullif(p.config->>'max_total_uses', '') is null
            or (select count(*) from public.benefit_coupon_reservations r
                where r.program_id = p.id and r.channel = p_channel and r.state in ('reserved', 'redeemed'))
               < (p.config->>'max_total_uses')::integer)
          and (nullif(p.config->>'uses_per_user', '') is null
            or (select count(*) from public.benefit_coupon_reservations r
                where r.program_id = p.id and r.user_id = v_uid and r.channel = p_channel
                  and r.state in ('reserved', 'redeemed'))
               < (p.config->>'uses_per_user')::integer)
      ) q), '[]'::jsonb),
    'history', coalesce((
      select jsonb_agg(jsonb_build_object('name', h.name, 'amount', h.amount,
        'currency', h.currency, 'created_at', h.created_at) order by h.created_at desc)
      from (
        select x.* from (
          select case when p.program_type = 'loyalty' then 'Viaje gratis'
                      when p.config->>'first_ride_only' = 'true' then 'Cupón de primer viaje'
                      else coalesce(p.name, 'Cupón') end as name,
            r.amount, r.currency_code currency, r.created_at
          from public.benefit_redemptions r
          left join public.benefit_programs p on p.id = r.program_id
          where r.user_id = v_uid and r.zone_id = v_zone and r.channel = p_channel
            and r.benefit_type = 'ride_coupon' and r.state <> 'reversed'
          union all
          select coalesce(c.title, 'Cupón de comida'), m.discount_amount, v_currency, m.created_at
          from public.marketplace_coupon_redemptions m
          join public.marketplace_coupons c on c.id = m.coupon_id
          where m.user_id = v_uid and (c.zone_id is null or c.zone_id = v_zone)
        ) x order by x.created_at desc limit 30
      ) h), '[]'::jsonb));
end $$;

revoke all on function public.passenger_benefits_v1(text) from public, anon;
grant execute on function public.passenger_benefits_v1(text) to authenticated;
