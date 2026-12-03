-- Interruptor del panel: con cupón aplicado el viaje se despacha como precio fijo
-- (un conductor a la vez, solo aceptar o rechazar). Sin cupón sigue el flujo ofertado.
-- Apagado por defecto. El origen queda en la solicitud (benefit_coupon_code + dispatch_style).
alter table public.app_settings
  add column if not exists coupon_sequential_dispatch_enabled boolean not null default false;

create or replace function public.admin_coupon_sequential_dispatch_set_v1(p_enabled boolean)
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
     set coupon_sequential_dispatch_enabled = coalesce(p_enabled, false)
   where id = true;
  return coalesce(p_enabled, false);
end;
$$;
revoke all on function public.admin_coupon_sequential_dispatch_set_v1(boolean) from public, anon;
grant execute on function public.admin_coupon_sequential_dispatch_set_v1(boolean) to authenticated;

do $mig$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.apply_benefit_coupon_fixed_price'::regproc);
  if position('coupon_sequential_dispatch_enabled' in v_def) = 0 then
    v_def := replace(v_def,
      E'  new.pricing_mode := ''fixed'';\n  return new;',
      E'  new.pricing_mode := ''fixed'';\n  if coalesce((select s.coupon_sequential_dispatch_enabled from public.app_settings s where s.id = true), false) then\n    new.dispatch_style := ''sequential'';\n  end if;\n  return new;');
    if position('coupon_sequential_dispatch_enabled' in v_def) = 0 then
      raise exception 'No se pudo parchar apply_benefit_coupon_fixed_price';
    end if;
    execute v_def;
  end if;
end
$mig$;
