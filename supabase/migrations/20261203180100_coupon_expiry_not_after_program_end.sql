-- El cupon emitido por un programa no puede vencer despues del fin del programa:
-- vence lo que llegue primero entre 90 dias y ends_at del programa.
create or replace function public.issue_benefit_user_coupon(p_program_id uuid, p_user_id uuid, p_trip_id uuid, p_channel text, p_zone_id uuid, p_source_type text, p_discount_type text, p_value numeric, p_max_discount numeric)
 returns uuid language plpgsql security definer set search_path to 'public'
as $function$
declare v_id uuid; v_code text; v_ends timestamptz;
begin
  if p_source_type not in ('activation','loyalty') or p_discount_type not in ('fixed','percent') or p_value<=0 then
    raise exception 'Recompensa de cupón inválida';
  end if;
  select id into v_id from public.benefit_user_coupons
    where program_id=p_program_id and user_id=p_user_id and source_trip_id=p_trip_id;
  if v_id is not null then return v_id; end if;
  select ends_at into v_ends from public.benefit_programs where id=p_program_id;
  v_code:='EX-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,10));
  insert into public.benefit_user_coupons(program_id,user_id,source_trip_id,channel,zone_id,
    code,discount_type,value,max_discount,source_type,expires_at)
  values(p_program_id,p_user_id,p_trip_id,p_channel,p_zone_id,v_code,
    p_discount_type,p_value,p_max_discount,p_source_type,
    least(now()+interval '90 days', coalesce(v_ends,'infinity'::timestamptz)))
  on conflict(program_id,user_id,source_trip_id) do nothing
  returning id into v_id;
  return v_id;
end $function$;

update public.benefit_user_coupons c
   set expires_at = p.ends_at
  from public.benefit_programs p
 where p.id=c.program_id and p.ends_at is not null and c.expires_at > p.ends_at
   and c.state in ('available','active','issued');
