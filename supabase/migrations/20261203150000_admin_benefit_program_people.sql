-- Lista de personas por programa de beneficios (cupones, fidelidad, retos,
-- referidos): a quién se otorgó, quién lo usó, quién se inscribió y quién
-- completó. Solo lectura, mismo control de acceso que admin_benefit_program_list.
create or replace function public.admin_benefit_program_people_v1(
  p_program_id uuid,
  p_channel text
) returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_context jsonb;
  v_prog public.benefit_programs%rowtype;
begin
  if auth.uid() is null or not public.is_admin()
    or p_channel not in ('preview','production')
    or not public.admin_environment_allowed(p_channel) then
    raise exception 'Acceso a beneficios no autorizado';
  end if;
  v_context := public.admin_access_context();
  if coalesce(v_context->>'role','') not in ('super_admin','zone_monitor') then
    raise exception 'El módulo de beneficios requiere rol administrativo central';
  end if;
  select * into v_prog from public.benefit_programs
    where id = p_program_id and channel = p_channel;
  if not found then
    raise exception 'Programa no encontrado';
  end if;
  if v_context->>'zone_id' is not null
    and (v_context->>'zone_id')::uuid <> v_prog.zone_id then
    raise exception 'Zona administrativa no autorizada';
  end if;

  return coalesce((
    select jsonb_agg(to_jsonb(x) order by x.at desc nulls last)
    from (
      select x0.user_id, x0.event, x0.label, x0.amount, x0.state, x0.at, x0.ref,
             u.full_name as name, u.phone as phone
      from (
        select r.user_id, 'used'::text as event, 'Usó el cupón'::text as label,
               r.amount as amount, r.state as state, r.created_at as at,
               r.trip_id::text as ref
          from public.benefit_redemptions r
         where r.program_id = p_program_id
           and r.benefit_type in ('ride_coupon','activation_wallet')
        union all
        select m.user_id, 'used', 'Usó el cupón', m.discount_amount, 'approved',
               m.created_at, m.order_id::text
          from public.marketplace_coupon_redemptions m
          join public.marketplace_coupons c on c.id = m.coupon_id
         where c.benefit_program_id = p_program_id
        union all
        select c.user_id,
               case when c.state = 'redeemed' then 'used' else 'granted' end,
               case when c.state = 'redeemed' then 'Ya lo usó'
                    when c.state = 'reserved' then 'Lo tiene reservado en un viaje'
                    else 'Otorgado, aún sin usar' end,
               c.value, c.state, c.created_at,
               coalesce(c.redeemed_trip_id, c.source_trip_id)::text
          from public.benefit_user_coupons c
         where c.program_id = p_program_id
        union all
        select t.user_id, 'granted', 'Recibió viajes sin comisión',
               t.credit_count::numeric,
               case when t.remaining_count = 0 then 'used' else 'available' end,
               t.created_at, t.source_trip_id::text
          from public.benefit_driver_trip_credits t
         where t.program_id = p_program_id
        union all
        select e.user_id, 'enrolled', 'Inscrito en el reto', null::numeric,
               'enrolled', e.enrolled_at, null::text
          from public.benefit_driver_challenge_enrollments e
         where e.program_id = p_program_id
        union all
        select a.user_id, 'completed', 'Completó el reto', a.amount, 'completed',
               a.created_at, a.trip_id::text
          from public.benefit_driver_challenge_awards a
         where a.program_id = p_program_id
        union all
        select l.referrer_id, 'referral',
               'Invitó a ' || coalesce(
                 (select u2.full_name from public.users u2 where u2.id = l.referee_id),
                 'un usuario'),
               null::numeric, l.state, l.created_at, l.referee_id::text
          from public.benefit_referral_links l
         where l.program_id = p_program_id
      ) x0
      left join public.users u on u.id = x0.user_id
    ) x
  ), '[]'::jsonb);
end $function$;

revoke all on function public.admin_benefit_program_people_v1(uuid, text) from public, anon;
grant execute on function public.admin_benefit_program_people_v1(uuid, text) to authenticated;
