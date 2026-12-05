-- Finalizar un viaje con cupón personal ya aplicado al pedir fallaba:
-- benefit_redemptions.program_id llegaba nulo porque la reserva solo trae
-- user_coupon_id y el cupón (v_grant) no se cargaba en esa rama.
-- Se corrige tomando el programa desde el cupón del usuario.
do $$
declare v_def text;
begin
  select pg_get_functiondef('public.settle_trip_benefits_for_payment'::regproc) into v_def;
  if position('coalesce(v_reservation.program_id,v_grant.program_id)' in v_def)=0 then
    raise exception 'settle_trip_benefits_for_payment: texto esperado no encontrado';
  end if;
  v_def:=replace(v_def,
    'coalesce(v_reservation.program_id,v_grant.program_id)',
    'coalesce(v_reservation.program_id,v_grant.program_id,(select c.program_id from public.benefit_user_coupons c where c.id=v_reservation.user_coupon_id))');
  execute v_def;
end $$;
