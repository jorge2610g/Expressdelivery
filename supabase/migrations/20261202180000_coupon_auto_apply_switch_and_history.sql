-- Interruptor «Aplicar automáticamente» por cupón + historial con marca automático/cliente.
alter table public.ride_requests add column if not exists benefit_coupon_auto boolean not null default false;
alter table public.benefit_coupon_reservations add column if not exists applied_via text not null default 'manual';
alter table public.benefit_coupon_reservations drop constraint if exists benefit_coupon_reservations_applied_via_check;
alter table public.benefit_coupon_reservations add constraint benefit_coupon_reservations_applied_via_check check (applied_via in ('manual','auto'));

do $m$
declare d text;
begin
  d := pg_get_functiondef('public.reserve_benefit_coupon_for_request()'::regprocedure);
  d := replace(d, 'zone_id, user_id, program_id)', 'zone_id, user_id, program_id, applied_via)');
  d := replace(d, 'new.passenger_id, v_program.id);', 'new.passenger_id, v_program.id, case when new.benefit_coupon_auto then ''auto'' else ''manual'' end);');
  if position('applied_via' in d) = 0 or position('''auto''' in d) = 0 then
    raise exception 'No se pudo actualizar reserve_benefit_coupon_for_request';
  end if;
  execute d;
end
$m$;

create or replace function public.auto_first_trip_coupon_v1(
  p_channel text, p_lat numeric, p_lng numeric, p_category text, p_fare numeric, p_payment_method text)
returns jsonb
language plpgsql stable security definer set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_zone uuid;
  r record;
  v jsonb;
  best jsonb;
begin
  if v_uid is null or not public.is_account_active() then
    return jsonb_build_object('valid', false);
  end if;
  v_zone := public.service_zone_id_for_point(p_lat, p_lng);
  if v_zone is null then return jsonb_build_object('valid', false); end if;

  for r in
    select upper(trim(p.config->>'code')) as code
    from public.benefit_programs p
    where p.channel = p_channel and p.zone_id = v_zone
      and p.program_type = 'coupon' and p.state = 'active'
      and coalesce(p.config->>'first_ride_only', 'false') = 'true'
      and coalesce(p.config->>'auto_apply', 'false') = 'true'
      and coalesce(trim(p.config->>'code'), '') <> ''
      and (p.starts_at is null or p.starts_at <= now())
      and (p.ends_at is null or p.ends_at > now())
  loop
    begin
      v := public.validate_benefit_coupon(r.code, p_channel, p_lat, p_lng, p_category, p_fare, p_payment_method);
    exception when others then
      continue;
    end;
    if coalesce((v->>'valid')::boolean, false) and coalesce((v->>'discount')::numeric, 0) > 0 then
      if best is null or (v->>'discount')::numeric > (best->>'discount')::numeric then
        best := v;
      end if;
    end if;
  end loop;

  return coalesce(best, jsonb_build_object('valid', false));
end;
$$;

create or replace function public.admin_coupon_usage_list_v1(p_program_id uuid, p_limit integer default 100)
returns table(created_at timestamptz, passenger text, state text, applied_via text,
              original_fare numeric, discount numeric, trip_status text)
language plpgsql stable security definer set search_path to 'public'
as $$
declare
  v_prog public.benefit_programs%rowtype;
  v_context jsonb;
begin
  if auth.uid() is null or not public.is_admin() then raise exception 'No autorizado'; end if;
  select * into v_prog from public.benefit_programs where id = p_program_id;
  if not found then raise exception 'Cupón no encontrado'; end if;
  if not public.admin_environment_allowed(v_prog.channel) then raise exception 'Entorno no autorizado'; end if;
  v_context := public.admin_access_context();
  if v_context->>'zone_id' is not null and (v_context->>'zone_id')::uuid <> v_prog.zone_id then
    raise exception 'Zona administrativa no autorizada';
  end if;
  return query
  select r.created_at,
         coalesce(nullif(trim(u.full_name), ''), 'Pasajero')::text,
         r.state::text, r.applied_via::text,
         rr.benefit_original_fare, rr.benefit_discount_amount, rr.status::text
  from public.benefit_coupon_reservations r
  left join public.users u on u.id = r.user_id
  left join public.ride_requests rr on rr.id = r.ride_request_id
  where r.program_id = p_program_id
  order by r.created_at desc
  limit least(greatest(coalesce(p_limit, 100), 1), 500);
end;
$$;
revoke all on function public.admin_coupon_usage_list_v1(uuid, integer) from public, anon;
grant execute on function public.admin_coupon_usage_list_v1(uuid, integer) to authenticated;

update public.benefit_programs
   set config = jsonb_set(config, '{auto_apply}', 'true'::jsonb), updated_at = now()
 where program_type = 'coupon' and channel = 'production'
   and upper(coalesce(config->>'code','')) = 'MIPRIMERVIAJE'
   and coalesce(config->>'first_ride_only','false') = 'true';
