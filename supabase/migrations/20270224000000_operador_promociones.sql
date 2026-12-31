-- Módulo «Promociones» para el operador de zona (cupones, premios, retos, campeonato, niveles,
-- banners e inicio de la app): ve y cambia solo lo de su ciudad y en Producción. El principal pasa
-- igual que antes. Siguen siendo solo del principal: las reglas de los niveles y su prioridad
-- (son de toda la app), los interruptores de cupones y los retos de todas las ciudades.

insert into public.admin_permission_catalog(key, module_key, group_label, label, sort_order, sensitive) values
  ('benefits.view','benefits','Promociones','Ver cupones, premios, campeonato y niveles',310,false),
  ('benefits.edit','benefits','Promociones','Crear y editar campeonatos sin premios',311,false),
  ('benefits.money','benefits','Promociones','Cupones, premios, regalos y cierre de campeonatos',312,true),
  ('passenger_ads.view','passenger_ads','Banners','Ver banners e inicio de la app',313,false),
  ('passenger_ads.edit','passenger_ads','Banners','Cambiar banners e inicio de la app',314,false),
  ('passenger_ads.money','passenger_ads','Banners','Cobro de los anuncios (monto y estado de pago)',315,true)
on conflict (key) do nothing;
insert into public.admin_operator_module_capabilities(module_key, runtime_ready) values
  ('benefits', false), ('passenger_ads', false)
on conflict (module_key) do nothing;

-- ¿Quien llama es un operador con este permiso en esa ciudad y en Producción? (Principal: falso.)
create or replace function public.admin_promos_op_can_v1(p_perm text, p_zone uuid, p_channel text default 'production')
returns boolean language sql stable security definer set search_path to 'public' as $$
  select coalesce(public.admin_zone_role_now() = 'operator' and public.admin_can(p_perm, p_zone), false)
    and coalesce(p_channel = 'production', false)
    and exists (select 1 from public.admin_operator_module_capabilities c
                 where c.module_key = split_part(p_perm, '.', 1) and c.runtime_ready)
$$;

-- ¿Se sabe que es de otra ciudad? (A un operador no se le muestran su nombre ni su teléfono.)
create or replace function public.admin_promos_other_city_v1(p_user uuid, p_zone uuid)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select coalesce(public.admin_zone_of_user(p_user) <> p_zone, false)
$$;

-- ¿Cuenta esta persona en las cifras y listas del programa? En uno de todas las ciudades, a un
-- operador solo le cuentan las de la suya.
create or replace function public.admin_promos_counts_v1(p_user uuid, p_zone uuid, p_config jsonb)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select public.is_admin() or p_config->>'zone_scope' is distinct from 'all'
    or coalesce(public.admin_zone_of_user(p_user) = p_zone, false)
$$;

-- Cambiar lo que se cobra por un anuncio pide «passenger_ads.money». Un banner nuevo sin ese
-- permiso queda sin monto y «sin pagar».
create or replace function public.admin_banner_money_check_v1(
  p_id uuid, p_zone uuid, p_channel text, p_amount numeric, p_status text)
returns void language plpgsql stable security definer set search_path to 'public' as $$
declare v_amount numeric; v_status text;
begin
  if public.is_admin() or public.admin_promos_op_can_v1('passenger_ads.money', p_zone, p_channel) then return; end if;
  select b.amount_bs, b.payment_status into v_amount, v_status
    from public.passenger_landing_banners b where b.id = p_id;
  if p_amount is distinct from v_amount or p_status is distinct from coalesce(v_status, 'unpaid') then
    raise exception 'No tienes permiso para cambiar el cobro del anuncio. Pide «Cobro de los anuncios».';
  end if;
end $$;

-- Banners: vale el permiso nuevo o, como hasta ahora, «marketplace.edit».
create or replace function public.admin_banners_require_v1(p_zone uuid, p_channel text)
returns void language plpgsql stable security definer set search_path to 'public' as $$
begin
  if public.is_admin() or public.admin_promos_op_can_v1('passenger_ads.edit', p_zone, p_channel) then return; end if;
  perform public.admin_require_permission('marketplace.edit', p_zone);
end $$;

-- Ver banners: un operador necesita algún permiso de banners o de Restaurantes.
create or replace function public.admin_banners_view_ok_v1(p_zone uuid, p_channel text)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select public.admin_zone_role_now() is distinct from 'operator'
    or public.admin_promos_op_can_v1('passenger_ads.view', p_zone, p_channel)
    or public.admin_promos_op_can_v1('passenger_ads.edit', p_zone, p_channel)
    or coalesce(public.admin_can('marketplace.view', p_zone) or public.admin_can('marketplace.edit', p_zone), false)
$$;

revoke all on function public.admin_promos_op_can_v1(text, uuid, text) from public, anon, authenticated;
revoke all on function public.admin_promos_other_city_v1(uuid, uuid) from public, anon, authenticated;
revoke all on function public.admin_promos_counts_v1(uuid, uuid, jsonb) from public, anon, authenticated;
revoke all on function public.admin_banner_money_check_v1(uuid, uuid, text, numeric, text) from public, anon, authenticated;
revoke all on function public.admin_banners_require_v1(uuid, text) from public, anon, authenticated;
revoke all on function public.admin_banners_view_ok_v1(uuid, text) from public, anon, authenticated;

-- Cambios puntuales. Si el texto esperado no está una sola vez, no se aplica nada.
do $mig$
declare x record; v_def text;
begin
  for x in select * from (values

  -- ── Cupones, premios y retos ──
  ('admin_benefit_program_list', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_promos_op_can_v1('benefits.view', p_zone_id, p_channel))$b$),
  ('admin_benefit_program_list', $a$not in ('super_admin','zone_monitor')$a$, $b$not in ('super_admin','zone_monitor','operator')$b$),

  ('admin_benefit_program_save', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_promos_op_can_v1('benefits.money', p_zone_id, p_channel))$b$),
  ('admin_benefit_program_save', $a$<>'super_admin' then$a$, $b$not in ('super_admin','operator') then$b$),
  ('admin_benefit_program_save', $a$if not exists(select 1 from public.service_zones z where z.id=p_zone_id and z.active) then$a$,
   $b$if not public.is_admin() then
    -- Ni tocar uno ajeno, ni ampliar el público fuera de su ciudad.
    if p_id is not null then
      perform public.admin_zone_require_v1('benefits.money',
        (select q.zone_id from public.benefit_programs q where q.id=p_id),
        (select q.channel from public.benefit_programs q where q.id=p_id));
      if exists(select 1 from public.benefit_programs q where q.id=p_id and q.config->>'zone_scope'='all') then
        raise exception 'No autorizado: este reto es de todas las ciudades y solo lo cambia el administrador principal';
      end if;
    end if;
    if coalesce(p_config->>'zone_scope','selected') <> 'selected' then
      raise exception 'No autorizado: solo puedes crear promociones para tu zona';
    end if;
    if jsonb_typeof(coalesce(p_config->'compatible_programs','[]'::jsonb)) <> 'array' or exists(
      select 1 from jsonb_array_elements_text(coalesce(p_config->'compatible_programs','[]'::jsonb)) e(v)
      where not exists(select 1 from public.benefit_programs q
        where q.id::text=e.v and q.zone_id=p_zone_id and q.channel=p_channel)) then
      raise exception 'No autorizado: hay retos compatibles de otra zona';
    end if;
  end if;
  if not exists(select 1 from public.service_zones z where z.id=p_zone_id and z.active) then$b$),

  ('admin_benefit_program_people_v1', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_promos_op_can_v1('benefits.view',
      (select q.zone_id from public.benefit_programs q where q.id=p_program_id), p_channel))$b$),
  ('admin_benefit_program_people_v1', $a$not in ('super_admin','zone_monitor')$a$, $b$not in ('super_admin','zone_monitor','operator')$b$),
  ('admin_benefit_program_people_v1', $a$left join public.users u on u.id = x0.user_id$a$,
   $b$left join public.users u on u.id = x0.user_id
      where public.admin_promos_counts_v1(x0.user_id, v_prog.zone_id, v_prog.config)$b$),
  ('admin_benefit_program_people_v1', $a$select x0.user_id, x0.event, x0.label,$a$,
   $b$select x0.user_id, x0.event,
             case when x0.event = 'referral' and not public.is_admin()
                   and public.admin_promos_other_city_v1(x0.ref::uuid, v_prog.zone_id)
                  then 'Invitó a una persona de otra ciudad' else x0.label end as label,$b$),
  ('admin_benefit_program_people_v1', $a$u.full_name as name, u.phone as phone$a$,
   $b$case when not public.is_admin() and public.admin_promos_other_city_v1(x0.user_id, v_prog.zone_id)
               then 'Persona de otra ciudad' else u.full_name end as name,
             case when not public.is_admin() and public.admin_promos_other_city_v1(x0.user_id, v_prog.zone_id)
               then null else u.phone end as phone$b$),

  ('admin_coupon_usage_list_v1', $a$or not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$then raise exception 'No autorizado'; end if;
  perform public.admin_zone_require_v1('benefits.view',
    (select q.zone_id from public.benefit_programs q where q.id = p_program_id),
    (select q.channel from public.benefit_programs q where q.id = p_program_id));$b$),
  ('admin_coupon_usage_list_v1', $a$coalesce(nullif(trim(u.full_name), ''), 'Pasajero')::text,$a$,
   $b$case when not public.is_admin() and public.admin_promos_other_city_v1(r.user_id, v_prog.zone_id)
           then 'Persona de otra ciudad' else coalesce(nullif(trim(u.full_name), ''), 'Pasajero') end::text,$b$),

  ('admin_driver_challenge_history_v1', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_promos_op_can_v1('benefits.view',
      (select q.zone_id from public.benefit_programs q where q.id=p_program_id), p_channel))$b$),
  ('admin_driver_challenge_history_v1', $a$not in ('super_admin', 'zone_monitor')$a$, $b$not in ('super_admin', 'zone_monitor', 'operator')$b$),
  ('admin_driver_challenge_history_v1', $a$where en.program_id = v_prog.id$a$,
   $b$where en.program_id = v_prog.id
                and public.admin_promos_counts_v1(en.user_id, v_prog.zone_id, v_prog.config)$b$),
  ('admin_driver_challenge_history_v1', $a$coalesce(nullif(trim(u.full_name), ''), 'Conductor') as name,
              u.phone as phone,$a$,
   $b$case when not public.is_admin() and public.admin_promos_other_city_v1(e.user_id, v_prog.zone_id)
                then 'Persona de otra ciudad' else coalesce(nullif(trim(u.full_name), ''), 'Conductor') end as name,
              case when not public.is_admin() and public.admin_promos_other_city_v1(e.user_id, v_prog.zone_id)
                then null else u.phone end as phone,$b$),
  ('admin_driver_challenge_history_v1', $a$select coalesce(sum(a.amount), 0)$a$,
   $b$select coalesce(sum(a.amount) filter (where public.admin_promos_counts_v1(a.user_id, v_prog.zone_id, v_prog.config)), 0)$b$),
  ('admin_driver_challenge_history_v1', $a$select coalesce(sum(a.commission_free_trips), 0)$a$,
   $b$select coalesce(sum(a.commission_free_trips) filter (where public.admin_promos_counts_v1(a.user_id, v_prog.zone_id, v_prog.config)), 0)$b$),

  ('admin_driver_challenge_progress_v1', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_promos_op_can_v1('benefits.view',
      (select q.zone_id from public.benefit_programs q where q.id=p_program_id), p_channel))$b$),
  ('admin_driver_challenge_progress_v1', $a$not in ('super_admin','zone_monitor')$a$, $b$not in ('super_admin','zone_monitor','operator')$b$),
  ('admin_driver_challenge_progress_v1', $a$where d.approval_status = 'approved'$a$,
   $b$where d.approval_status = 'approved'
          and (public.is_admin() or d.zone_id = v_prog.zone_id)$b$),

  ('admin_driver_referral_dashboard', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_promos_op_can_v1('benefits.view', p_zone_id, p_channel))$b$),
  ('admin_driver_referral_dashboard', $a$not in ('super_admin','zone_monitor')$a$, $b$not in ('super_admin','zone_monitor','operator')$b$),
  ('admin_driver_referral_dashboard', $a$referrer.full_name as referrer_name,$a$,
   $b$case when not public.is_admin() and public.admin_promos_other_city_v1(l.referrer_id, p_zone_id)
        then 'Persona de otra ciudad' else referrer.full_name end as referrer_name,$b$),
  ('admin_driver_referral_dashboard', $a$referrer.phone as referrer_phone,$a$,
   $b$case when not public.is_admin() and public.admin_promos_other_city_v1(l.referrer_id, p_zone_id)
        then null else referrer.phone end as referrer_phone,$b$),
  ('admin_driver_referral_dashboard', $a$referred.full_name as referred_name,$a$,
   $b$case when not public.is_admin() and public.admin_promos_other_city_v1(l.referee_id, p_zone_id)
        then 'Persona de otra ciudad' else referred.full_name end as referred_name,$b$),
  ('admin_driver_referral_dashboard', $a$referred.phone as referred_phone,$a$,
   $b$case when not public.is_admin() and public.admin_promos_other_city_v1(l.referee_id, p_zone_id)
        then null else referred.phone end as referred_phone,$b$),

  -- Regalos: sin «dinero» los códigos se ven tapados (cada código vale un descuento).
  ('admin_gift_coupons_list_v1', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_promos_op_can_v1('benefits.view', p_zone_id, p_channel))$b$),
  ('admin_gift_coupons_list_v1', $a$select g.code, g.campaign,$a$,
   $b$select case when public.is_admin() or public.admin_promos_op_can_v1('benefits.money', p_zone_id, p_channel)
           then g.code else split_part(g.code, '-', 1) || '-····-····' end, g.campaign,$b$),
  ('admin_gift_coupons_list_v1', $a$g.claimed_by, u.full_name, g.claimed_at,$a$,
   $b$case when not public.is_admin() and public.admin_promos_other_city_v1(g.claimed_by, p_zone_id)
           then null else g.claimed_by end,
         case when not public.is_admin() and public.admin_promos_other_city_v1(g.claimed_by, p_zone_id)
           then 'Persona de otra ciudad' else u.full_name end, g.claimed_at,$b$),
  ('admin_gift_coupons_generate_v1', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_promos_op_can_v1('benefits.money', p_zone_id, p_channel))$b$),
  ('admin_gift_coupons_generate_v1', $a$<> 'super_admin' then$a$, $b$not in ('super_admin','operator') then$b$),

  -- ── Campeonato ──
  ('admin_driver_championship_list', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_promos_op_can_v1('benefits.view', p_zone_id, p_channel))$b$),
  ('admin_driver_championship_ranking', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_promos_op_can_v1('benefits.view',
      (select q.zone_id from public.driver_championships q where q.id = p_championship_id),
      (select q.channel from public.driver_championships q where q.id = p_championship_id)))$b$),
  ('admin_driver_championship_driver_trips', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_promos_op_can_v1('benefits.view',
      (select q.zone_id from public.driver_championships q where q.id = p_championship_id),
      (select q.channel from public.driver_championships q where q.id = p_championship_id)))$b$),
  ('admin_driver_championship_driver_trips', $a$v_service := case$a$,
   $b$if not public.is_admin() and not exists(select 1 from public.driver_profiles d
      where d.id = p_driver_id and d.zone_id = v_champ.zone_id) then
    raise exception 'No autorizado: ese conductor es de otra zona';
  end if;
  v_service := case$b$),
  ('admin_driver_championship_save', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_promos_op_can_v1('benefits.edit', p_zone_id, p_channel))$b$),
  ('admin_driver_championship_save', $a$<> 'super_admin' then$a$, $b$not in ('super_admin','operator') then$b$),
  ('admin_driver_championship_save', $a$if p_id is not null then$a$,
   $b$if not public.is_admin() then
    if p_id is not null then
      perform public.admin_zone_require_v1('benefits.edit',
        (select q.zone_id from public.driver_championships q where q.id = p_id),
        (select q.channel from public.driver_championships q where q.id = p_id));
    end if;
    -- Con premios (antes o ahora) es dinero.
    if not public.admin_promos_op_can_v1('benefits.money', p_zone_id, p_channel)
       and (trim(coalesce(p_first_prize,'') || coalesce(p_second_prize,'') || coalesce(p_third_prize,'')) <> ''
         or exists(select 1 from public.driver_championships q where q.id = p_id
              and trim(q.first_prize || q.second_prize || q.third_prize) <> '')) then
      raise exception 'No tienes permiso para campeonatos con premios. Pide «Cupones, premios, regalos y cierre de campeonatos».';
    end if;
  end if;
  if p_id is not null then$b$),
  ('admin_driver_championship_finalize_preview', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_promos_op_can_v1('benefits.money', v_champ.zone_id, v_champ.channel))$b$),
  ('admin_driver_championship_finalize_preview', $a$<> 'super_admin' then$a$, $b$not in ('super_admin','operator') then$b$),
  ('admin_driver_championship_finalize', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_promos_op_can_v1('benefits.money', v_champ.zone_id, v_champ.channel))$b$),
  ('admin_driver_championship_finalize', $a$<> 'super_admin' then$a$, $b$not in ('super_admin','operator') then$b$),
  ('admin_driver_championship_finalize', $a$v_end := least(coalesce(p_closed_at, now()), v_champ.ends_at);$a$,
   $b$if p_notify and not public.is_admin()
     and not coalesce(public.admin_can('notifications.send', v_champ.zone_id), false) then
    raise exception 'No tienes permiso para enviar avisos. Finaliza sin avisar.';
  end if;
  v_end := least(coalesce(p_closed_at, now()), v_champ.ends_at);$b$),

  -- ── Niveles: la lista de su ciudad; las reglas son de toda la app (solo ver) ──
  ('admin_driver_levels_v1', $a$v_zone := public.admin_driver_requests_scope(p_channel, p_zone_id);$a$,
   $b$if public.admin_promos_op_can_v1('benefits.view', public.admin_scope_zone(p_zone_id), v_channel) then
    v_zone := public.admin_scope_zone(p_zone_id);
  else
    v_zone := public.admin_driver_requests_scope(p_channel, p_zone_id);
  end if;$b$),
  ('admin_driver_level_settings_get_v1', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_promos_op_can_v1('benefits.view', public.admin_scope_zone(null)))$b$),

  -- ── Banners ──
  ('admin_landing_banners_list_v2', $a$select coalesce(jsonb_agg($a$,
   $b$if not public.admin_banners_view_ok_v1(p_zone_id, p_channel) then raise exception 'No autorizado'; end if;

  select coalesce(jsonb_agg($b$),
  ('admin_landing_banners_list_v1', $a$perform public.admin_operator_assert_module('marketplace');$a$,
   $b$if not public.admin_banners_view_ok_v1(p_zone_id, p_channel) then raise exception 'No autorizado'; end if;$b$),
  ('admin_landing_banner_save_v1', $a$perform public.admin_require_permission('marketplace.edit', p_zone_id);$a$,
   $b$perform public.admin_banners_require_v1(p_zone_id, p_channel);$b$),
  ('admin_landing_banner_save_v1', $a$perform public.admin_operator_assert_module('marketplace');$a$, $b$$b$),
  ('admin_landing_banner_save_v2', $a$perform public.admin_require_permission('marketplace.edit', p_zone_id);$a$,
   $b$perform public.admin_banners_require_v1(p_zone_id, p_channel);$b$),
  ('admin_landing_banner_save_v2', $a$insert into public.passenger_landing_banners($a$,
   $b$perform public.admin_banner_money_check_v1(p_id, p_zone_id, p_channel, p_amount_bs, v_payment);
  insert into public.passenger_landing_banners($b$),
  ('admin_landing_banner_save_v3', $a$perform public.admin_require_permission('marketplace.edit', p_zone_id);$a$,
   $b$perform public.admin_banners_require_v1(p_zone_id, p_channel);$b$),
  ('admin_landing_banner_save_v3', $a$insert into public.passenger_landing_banners($a$,
   $b$perform public.admin_banner_money_check_v1(p_id, p_zone_id, p_channel, p_amount_bs, v_payment);
  insert into public.passenger_landing_banners($b$),
  ('admin_landing_banner_delete_v1', $a$perform public.admin_require_permission('marketplace.edit', p_zone_id);$a$,
   $b$perform public.admin_banners_require_v1(p_zone_id, p_channel);$b$),

  ('admin_free_trip_background_get_v1', $a$select z.country_code into v_country$a$,
   $b$if not public.admin_banners_view_ok_v1(p_zone_id, p_channel) then raise exception 'No autorizado'; end if;
  select z.country_code into v_country$b$),
  ('admin_free_trip_background_save_v1', $a$perform public.admin_require_permission('marketplace.edit', p_zone_id);$a$,
   $b$perform public.admin_zone_require_v1('passenger_ads.edit', p_zone_id, p_channel);$b$),
  ('admin_free_trip_background_save_v1', $a$if not public.is_admin() then raise exception 'No autorizado para cambiar el fondo'; end if;$a$, $b$$b$),

  -- ── Inicio de la app: «passenger_ads» cambia todo lo de su ciudad; «marketplace», lo de locales ──
  ('admin_home_sections_list', $a$perform public.admin_zone_scope_v1('marketplace.view', v_zone, v_env);$a$,
   $b$if not (public.admin_promos_op_can_v1('passenger_ads.view', v_zone, v_env)
      or public.admin_promos_op_can_v1('passenger_ads.edit', v_zone, v_env)) then
    perform public.admin_zone_scope_v1('marketplace.view', v_zone, v_env);
  end if;$b$),
  ('admin_home_section_save', $a$perform public.admin_zone_scope_v1('marketplace.edit', v_zone, v_env);
  if not public.is_admin() and ($a$,
   $b$if not public.admin_promos_op_can_v1('passenger_ads.edit', v_zone, v_env) then
    perform public.admin_zone_scope_v1('marketplace.edit', v_zone, v_env);
  end if;
  if not public.is_admin() and p_id is not null and not exists(select 1 from public.passenger_home_sections h
      where h.id=p_id and h.zone_id=v_zone and h.environment=v_env) then
    raise exception 'No autorizado: esa sección es de otra zona';
  end if;
  if not public.is_admin() and not public.admin_promos_op_can_v1('passenger_ads.edit', v_zone, v_env) and ($b$),
  ('admin_home_section_delete', $a$perform public.admin_zone_scope_v1('marketplace.edit', v_zone, v_env);
  if not public.is_admin() and exists($a$,
   $b$if not public.admin_promos_op_can_v1('passenger_ads.edit', v_zone, v_env) then
    perform public.admin_zone_scope_v1('marketplace.edit', v_zone, v_env);
  end if;
  if not public.is_admin() and not exists(select 1 from public.passenger_home_sections h
      where h.id=p_id and h.zone_id=v_zone and h.environment=v_env) then
    raise exception 'No autorizado: esa sección es de otra zona';
  end if;
  if not public.is_admin() and not public.admin_promos_op_can_v1('passenger_ads.edit', v_zone, v_env) and exists($b$),
  ('admin_home_sections_order', $a$perform public.admin_zone_scope_v1('marketplace.edit', v_zone, v_env);
  if not public.is_admin() then$a$,
   $b$if not public.admin_promos_op_can_v1('passenger_ads.edit', v_zone, v_env) then
    perform public.admin_zone_scope_v1('marketplace.edit', v_zone, v_env);
  end if;
  if not public.is_admin() and not public.admin_promos_op_can_v1('passenger_ads.edit', v_zone, v_env) then$b$)
  ) t(fn, antes, despues) loop
    v_def := pg_get_functiondef(('public.' || x.fn)::regproc);
    if length(v_def) - length(replace(v_def, x.antes, '')) <> length(x.antes) then
      raise exception 'Texto esperado no encontrado una sola vez en %: %', x.fn, x.antes;
    end if;
    execute replace(v_def, x.antes, x.despues);
  end loop;
end $mig$;

-- Cifras de un programa de todas las ciudades: al operador, solo las de la suya.
do $mig$
declare x record; v_def text := pg_get_functiondef('public.admin_benefit_program_list'::regproc);
begin
  for x in select * from (values
    ($a$r.benefit_type='ride_coupon' and r.state='approved'$a$, 'r.user_id', 2),
    ($a$where c.benefit_program_id=p.id$a$, 'r.user_id', 2),
    ($a$r.program_id=p.id and r.benefit_type='activation_wallet'$a$, 'r.user_id', 1),
    ($a$public.benefit_user_coupons c where c.program_id=p.id$a$, 'c.user_id', 4),
    ($a$public.benefit_driver_trip_credits c where c.program_id=p.id$a$, 'c.user_id', 2),
    ($a$where e.program_id=p.id$a$, 'e.user_id', 1),
    ($a$where a.program_id=p.id$a$, 'a.user_id', 2),
    ($a$public.benefit_referral_links l where l.program_id=p.id$a$, 'l.referrer_id', 4)
  ) t(antes, persona, veces) loop
    if length(v_def) - length(replace(v_def, x.antes, '')) <> x.veces * length(x.antes) then
      raise exception 'Cifra esperada no encontrada en admin_benefit_program_list: %', x.antes;
    end if;
    v_def := replace(v_def, x.antes, x.antes || ' and public.admin_promos_counts_v1(' || x.persona || ',p.zone_id,p.config)');
  end loop;
  execute v_def;
end $mig$;

-- Subir imágenes de banners: el operador solo a la carpeta de Producción de su ciudad.
create or replace function public.admin_banner_operator_upload_v1(p_name text)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists(
    select 1 from public.admin_users a
    where a.user_id = auth.uid() and a.access_role = 'operator' and a.zone_id is not null
      and p_name like 'production/' || a.zone_id || '/%'
      and p_name not like 'production/' || a.zone_id || '/%/%'
      and (public.admin_promos_op_can_v1('passenger_ads.edit', a.zone_id)
        or coalesce(public.admin_can('marketplace.edit', a.zone_id), false)))
$$;
revoke all on function public.admin_banner_operator_upload_v1(text) from public, anon;
grant execute on function public.admin_banner_operator_upload_v1(text) to authenticated;

drop policy if exists landing_banner_operator_upload on storage.objects;
create policy landing_banner_operator_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'express-landing-banners' and public.admin_banner_operator_upload_v1(name));

update public.admin_operator_module_capabilities set runtime_ready = true, updated_at = now()
where module_key in ('benefits', 'passenger_ads');
