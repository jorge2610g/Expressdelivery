-- Cupón de viaje gratis (fidelidad): respeta el tipo de vehículo del programa.
-- 1) Función común: ¿la categoría del viaje cumple el service_type del programa?
-- 2) validate_benefit_coupon y reserve_benefit_coupon_for_request: los cupones
--    ganados (benefit_user_coupons con program_id) respetan el service_type del
--    programa, igual que los cupones con código. 'moto' incluye motorcycle_comfort.
-- 3) benefit_loyalty_progress_v1: el aviso solo sale si la zona tiene activo, en
--    el entorno, un servicio de viaje donde valga; y solo cuenta viajes que valen.
-- 4) Los programas de fidelidad activos de Iquique (Prueba) y Trinidad
--    (Producción) pasan a solo moto (pedido del propietario, 2026-12-20).

create or replace function public.benefit_service_type_matches_v1(p_service_type text, p_category text)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select case
    when coalesce(nullif(trim(p_service_type), ''), 'all') = 'all' then true
    when coalesce(p_category, '') = '' then false
    when p_service_type = p_category then true
    when p_service_type = 'moto' then
      p_category in ('moto', 'motorcycle')
      or exists (select 1 from public.service_catalog sc
                 where sc.service_key = p_category and sc.vehicle_type = 'motorcycle')
    else false
  end;
$$;
revoke all on function public.benefit_service_type_matches_v1(text, text) from public, anon;
grant execute on function public.benefit_service_type_matches_v1(text, text) to authenticated, service_role;

do $mig$
declare
  v_def text;
  v_edit record;
  v_count int;
begin
  for v_edit in
    select * from (values
      -- validate: cupones con código, ahora con la función común.
      (1, 'public.validate_benefit_coupon(text,text,numeric,numeric,text,numeric,text)'::regprocedure,
$o$    if coalesce(v_config->>'service_type','all') not in ('all',coalesce(p_category,''))
       and not (v_config->>'service_type'='moto' and coalesce(p_category,'') in ('motorcycle','moto')) then$o$,
$n$    if not public.benefit_service_type_matches_v1(v_config->>'service_type', p_category) then$n$),
      -- validate: cupón ganado respeta el programa.
      (2, 'public.validate_benefit_coupon(text,text,numeric,numeric,text,numeric,text)'::regprocedure,
$o$    return jsonb_build_object('valid',false,'message','El código no existe, ya venció o no está disponible para ti');
  end if;
$o$,
$n$    return jsonb_build_object('valid',false,'message','El código no existe, ya venció o no está disponible para ti');
  end if;
  if v_coupon.program_id is not null and exists (
       select 1 from public.benefit_programs bp
       where bp.id = v_coupon.program_id
         and not public.benefit_service_type_matches_v1(bp.config->>'service_type', p_category)) then
    return jsonb_build_object('valid',false,'message','Este cupón no aplica a esta categoría de vehículo');
  end if;
$n$),
      -- reserve: cupones con código, función común.
      (3, 'public.reserve_benefit_coupon_for_request()'::regprocedure,
$o$    if coalesce(v_config->>'service_type', 'all') not in ('all', new.category)
       and not (v_config->>'service_type' = 'moto' and new.category in ('motorcycle', 'moto')) then$o$,
$n$    if not public.benefit_service_type_matches_v1(v_config->>'service_type', new.category) then$n$),
      -- reserve: cupón ganado respeta el programa.
      (4, 'public.reserve_benefit_coupon_for_request()'::regprocedure,
$o$    raise exception 'El código de cupón no es válido o no está disponible';
  end if;
$o$,
$n$    raise exception 'El código de cupón no es válido o no está disponible';
  end if;
  if v_coupon.program_id is not null and exists (
       select 1 from public.benefit_programs bp
       where bp.id = v_coupon.program_id
         and not public.benefit_service_type_matches_v1(bp.config->>'service_type', new.category)) then
    raise exception 'El cupón no aplica a esta categoría de vehículo';
  end if;
$n$),
      -- progreso: solo cuenta viajes que valen para el programa.
      (5, 'public.benefit_loyalty_progress_v1(text)'::regprocedure,
$o$rr.service_mode<>'parcel' and rr.zone_id=p.zone_id)$o$,
$n$rr.service_mode<>'parcel' and rr.zone_id=p.zone_id
            and public.benefit_service_type_matches_v1(p.config->>'service_type', rr.category))$n$),
      -- progreso: solo si la zona tiene activo un servicio de viaje donde vale.
      (6, 'public.benefit_loyalty_progress_v1(text)'::regprocedure,
$o$and t.thr>0
    ) q)$o$,
$n$and t.thr>0
        and exists (select 1 from public.zone_service_catalog_base b
          where b.zone_id = p.zone_id and b.channel = v_channel and b.enabled
            and b.service_key <> 'delivery' and b.service_key not like 'parcel%'
            and public.benefit_service_type_matches_v1(p.config->>'service_type', b.service_key))
    ) q)$n$)
    ) e(n, fn, old_text, new_text)
    order by n
  loop
    v_def := pg_get_functiondef(v_edit.fn);
    v_count := (length(v_def) - length(replace(v_def, v_edit.old_text, ''))) / length(v_edit.old_text);
    if v_count <> 1 then
      raise exception 'Edición %: se esperaba 1 coincidencia y hay %', v_edit.n, v_count;
    end if;
    execute replace(v_def, v_edit.old_text, v_edit.new_text);
  end loop;
end
$mig$;

-- Programas de fidelidad activos: solo moto.
update public.benefit_programs p
   set config = p.config || '{"service_type":"moto"}'::jsonb
  from public.service_zones z
 where z.id = p.zone_id
   and p.program_type = 'loyalty' and p.state = 'active'
   and ((p.channel = 'preview' and z.name = 'Iquique')
     or (p.channel = 'production' and z.name = 'Trinidad'));
