-- Socure también para el conductor pendiente que revisa una persona («manual_review_required»).
-- Esa marca se pone al corregir otro documento (la licencia) con el carnet todavía rechazado, y le quitaba
-- Socure justo a quien tenía que corregir el carnet. La marca no cambia: lo sigue aprobando una persona.
-- Sin interruptores ni datos: solo la regla de quién puede verificarse.
create or replace function public.socure_docv_access_v1(p_user uuid, p_zone uuid default null)
returns text
language plpgsql stable security definer set search_path to 'public' as $$
declare v_prof public.driver_profiles%rowtype; v_zone uuid;
begin
  if p_user is null then return 'not_allowed'; end if;
  select * into v_prof from public.driver_profiles where id = p_user;
  -- Solo registro de conductor: a un aprobado, rechazado o suspendido no se le pide.
  if v_prof.id is not null and v_prof.approval_status is distinct from 'pending' then
    return 'not_allowed';
  end if;
  v_zone := coalesce(v_prof.zone_id, p_zone, (select u.last_zone_id from public.users u where u.id = p_user));
  if not exists (select 1 from public.service_zones z
                 where z.id = v_zone and z.active and upper(z.country_code) = 'CL') then
    return 'feature_off';
  end if;
  -- Sin aprobación automática el resultado no sirve de nada: camino de siempre.
  if not public.feature_switch_enabled_v1('socure_docv_enabled', p_user, v_zone)
     or not public.feature_switch_enabled_v1('auto_approval_shadow_enabled', p_user, v_zone)
     or not public.feature_switch_enabled_v1('doc_review_shadow_enabled', p_user, v_zone) then
    return 'feature_off';
  end if;
  return null;
end $$;
