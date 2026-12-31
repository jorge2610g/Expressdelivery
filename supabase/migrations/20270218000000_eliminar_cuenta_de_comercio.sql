-- «Eliminar mi cuenta» dentro del portal de comercios (Express Aliados).
-- Las dos funciones solo las usa la Edge Function merchant-account-delete (service_role), que
-- pasa el id de quien inició sesión. delete_my_account() (028) no cambia.
--
-- Se CIERRA un local si la cuenta es su único dueño activo; si tiene otro dueño, o la cuenta es
-- encargado o personal, el local sigue y solo se quita su acceso. Los registros de pedidos,
-- cobros y envíos se conservan. La cuenta temporal del panel (source restaurant_panel_access)
-- no cuenta como dueño ni puede borrarse por aquí.

create or replace function public.merchant_account_delete_check_v1(p_user_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_closes uuid[];
  v_keeps text[];
  v_close_names text[];
  v_blocks jsonb := '[]'::jsonb;
  v_express boolean;
  v_amount numeric;
  v_currency text;
  v_pending boolean;
  v_net numeric;
  v_sum numeric;
  v_channel text;
  m record;
begin
  if p_user_id is null then raise exception 'Falta la cuenta'; end if;

  select coalesce(array_agg(mu.merchant_id order by mu.merchant_id), '{}') into v_closes
  from public.marketplace_merchant_users mu
  where mu.user_id = p_user_id and mu.active and mu.role = 'owner'
    and not exists (
      select 1 from public.marketplace_merchant_users o
      where o.merchant_id = mu.merchant_id and o.user_id <> p_user_id and o.active and o.role = 'owner'
        and not exists (select 1 from public.account_runtime_bindings b
          where b.user_id = o.user_id and b.source = 'restaurant_panel_access'));

  select coalesce(array_agg(x.name order by x.name), '{}') into v_close_names
  from public.marketplace_merchants x where x.id = any (v_closes);

  select coalesce(array_agg(x.name order by x.name), '{}') into v_keeps
  from public.marketplace_merchant_users mu
  join public.marketplace_merchants x on x.id = mu.merchant_id
  where mu.user_id = p_user_id and mu.active and not (mu.merchant_id = any (v_closes));

  for m in
    select x.id, x.name from public.marketplace_merchants x where x.id = any (v_closes) order by x.name
  loop
    if exists (select 1 from public.marketplace_orders o
        where o.merchant_id = m.id and o.status not in ('delivered', 'cancelled')) then
      v_blocks := v_blocks || jsonb_build_object('code', 'active_orders', 'merchant', m.name,
        'count', (select count(*) from public.marketplace_orders o
          where o.merchant_id = m.id and o.status not in ('delivered', 'cancelled')));
    end if;

    -- La misma regla de «en curso» del módulo de envíos.
    if exists (
      select 1
      from public.marketplace_courier_requests cr
      join public.ride_requests r on r.id = cr.ride_request_id
      left join lateral (select t.status from public.trips t where t.ride_request_id = r.id
        order by t.created_at desc limit 1) t on true
      where cr.merchant_id = m.id
        and public.marketplace_shipment_stage_internal(r.status::text, r.cancellation_reason::text,
              r.expires_at, t.status::text) in ('searching', 'accepted', 'driver_waiting', 'in_progress')
    ) then
      v_blocks := v_blocks || jsonb_build_object('code', 'active_couriers', 'merchant', m.name);
    end if;

    -- Cortes sin pagar, pagos de Express pendientes y saldo que todavía no entró en un corte.
    v_pending := false;
    v_amount := 0;
    select coalesce(sum(c.amount), 0), count(*) > 0 into v_sum, v_pending
    from public.marketplace_weekly_cuts c where c.merchant_id = m.id and c.status <> 'paid';
    v_amount := v_amount + v_sum;
    select coalesce(sum(p.amount), 0) into v_sum
    from public.marketplace_express_payouts p where p.merchant_id = m.id and p.status = 'pending';
    v_amount := v_amount + v_sum;
    v_pending := v_pending or exists (select 1 from public.marketplace_express_payouts p
      where p.merchant_id = m.id and p.status = 'pending');
    foreach v_channel in array array['preview', 'production'] loop
      select coalesce(sum(q.to_merchant - q.to_express), 0) into v_net
      from (
        select e.to_merchant, e.to_express
        from public.marketplace_express_open_orders_v1(v_channel) e where e.merchant_id = m.id
        union all
        select o.to_merchant, o.to_express
        from public.marketplace_merchant_open_orders_v1(v_channel) o where o.merchant_id = m.id
      ) q;
      v_net := v_net + coalesce((select sum(p.amount) from public.marketplace_express_payouts p
        where p.merchant_id = m.id and p.channel = v_channel
          and p.status = 'carried' and p.carried_to is null), 0);
      if v_net <> 0 then
        v_pending := true;
        v_amount := v_amount + abs(v_net);
      end if;
    end loop;
    if v_pending then
      select z.currency_code into v_currency
      from public.marketplace_merchants x join public.service_zones z on z.id = x.zone_id
      where x.id = m.id;
      v_blocks := v_blocks || jsonb_build_object('code', 'pending_settlement', 'merchant', m.name,
        'amount', v_amount, 'currency', v_currency);
    end if;

    if exists (select 1 from public.marketplace_order_refunds f
        join public.marketplace_orders o on o.id = f.order_id
        where o.merchant_id = m.id and f.status in ('pending', 'processing', 'failed')) then
      v_blocks := v_blocks || jsonb_build_object('code', 'pending_refund', 'merchant', m.name);
    end if;
  end loop;

  if exists (select 1 from public.trips t
        where (t.passenger_id = p_user_id or t.driver_id = p_user_id)
          and t.status::text not in ('completed', 'cancelled'))
     or exists (select 1 from public.ride_requests r
        where r.passenger_id = p_user_id
          and r.status::text in ('searching', 'offers_received', 'driver_selected')
          and (r.expires_at is null or r.expires_at > now())
          and not exists (select 1 from public.marketplace_courier_requests cr
            where cr.ride_request_id = r.id and cr.merchant_id = any (v_closes)))
     or exists (select 1 from public.delivery_requests d
        where (d.customer_id = p_user_id or d.courier_id = p_user_id)
          and d.status::text not in ('delivered', 'cancelled', 'expired'))
     or exists (select 1 from public.marketplace_orders o
        where (o.customer_id = p_user_id or o.assigned_driver_id = p_user_id)
          and o.status not in ('delivered', 'cancelled'))
  then
    v_blocks := v_blocks || jsonb_build_object('code', 'active_trip');
  end if;

  if exists (select 1 from public.wallet_accounts w where w.user_id = p_user_id and w.balance <> 0)
     or exists (select 1 from public.wallet_country_accounts w where w.user_id = p_user_id and w.balance <> 0)
     or exists (select 1 from public.wallet_withdrawal_requests w
        where w.user_id = p_user_id and w.status = 'pending')
  then
    v_blocks := v_blocks || jsonb_build_object('code', 'wallet_balance');
  end if;

  if exists (select 1 from public.admin_users a where a.user_id = p_user_id) then
    v_blocks := v_blocks || jsonb_build_object('code', 'admin');
  end if;
  if exists (select 1 from public.account_runtime_bindings b
      where b.user_id = p_user_id and b.source = 'restaurant_panel_access') then
    v_blocks := v_blocks || jsonb_build_object('code', 'support_access');
  end if;

  v_express :=
    exists (select 1 from public.driver_profiles d where d.id = p_user_id)
    or exists (select 1 from public.trips t where t.passenger_id = p_user_id or t.driver_id = p_user_id)
    or exists (select 1 from public.ride_requests r where r.passenger_id = p_user_id
        and not exists (select 1 from public.marketplace_courier_requests cr where cr.ride_request_id = r.id))
    or exists (select 1 from public.delivery_requests d where d.customer_id = p_user_id)
    or exists (select 1 from public.marketplace_orders o where o.customer_id = p_user_id);

  return jsonb_build_object(
    'can_delete', jsonb_array_length(v_blocks) = 0,
    'closes_merchants', to_jsonb(v_close_names),
    'keeps_merchants', to_jsonb(v_keeps),
    'also_express', v_express,
    'blocks', v_blocks);
end;
$function$;

create or replace function public.merchant_account_delete_v1(p_user_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_check jsonb;
  v_closes uuid[];
  v_keeps uuid[];
  v_closed jsonb;
  v_files jsonb;
  v_urls text[];
  v_history boolean;
  v_mode text := 'anonymized';
  v_email text;
  v_table text;
  v_column text;
  r record;
begin
  -- Bloquear primero y revisar después: nada nuevo se cuelga de la cuenta ni de sus locales.
  perform 1 from auth.users u where u.id = p_user_id for update;
  if not found then raise exception 'La cuenta no existe'; end if;
  perform 1 from public.users u where u.id = p_user_id for update;
  perform 1 from public.marketplace_merchants m
  where m.id in (select mu.merchant_id from public.marketplace_merchant_users mu where mu.user_id = p_user_id)
  order by m.id for update;

  v_check := public.merchant_account_delete_check_v1(p_user_id);
  if (v_check ->> 'can_delete') is distinct from 'true' then
    raise exception 'merchant_account_blocked' using errcode = 'P0001', detail = v_check::text;
  end if;

  select coalesce(array_agg(mu.merchant_id), '{}') into v_closes
  from public.marketplace_merchant_users mu
  where mu.user_id = p_user_id and mu.active and mu.role = 'owner'
    and not exists (
      select 1 from public.marketplace_merchant_users o
      where o.merchant_id = mu.merchant_id and o.user_id <> p_user_id and o.active and o.role = 'owner'
        and not exists (select 1 from public.account_runtime_bindings b
          where b.user_id = o.user_id and b.source = 'restaurant_panel_access'));
  select coalesce(array_agg(mu.merchant_id), '{}') into v_keeps
  from public.marketplace_merchant_users mu
  where mu.user_id = p_user_id and not (mu.merchant_id = any (v_closes));

  select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'name', m.name)), '[]'::jsonb) into v_closed
  from public.marketplace_merchants m where m.id = any (v_closes);

  -- Archivos del local y de sus solicitudes (nunca comprobantes de pedidos o cortes).
  select coalesce(array_agg(distinct u.url), '{}') into v_urls
  from (
    select unnest(array[m.image_url, m.cover_image_url, m.store_banner_image_url]) as url
    from public.marketplace_merchants m where m.id = any (v_closes)
    union all
    select p.image_url from public.marketplace_products p where p.merchant_id = any (v_closes)
    union all
    select unnest(array[a.logo_url, a.cover_image_url])
    from public.marketplace_merchant_applications a
    where a.user_id = p_user_id or a.merchant_id = any (v_closes)
  ) u
  where u.url is not null
    -- Una imagen que todavía usa otro local no se borra.
    and not exists (select 1 from public.marketplace_merchants m
      where not (m.id = any (v_closes))
        and u.url in (m.image_url, m.cover_image_url, m.store_banner_image_url))
    and not exists (select 1 from public.marketplace_products p
      where not (p.merchant_id = any (v_closes)) and p.image_url = u.url);

  select coalesce(jsonb_agg(distinct jsonb_build_object('bucket', f.bucket, 'path', f.path)), '[]'::jsonb)
    into v_files
  from (
    select x[1] as bucket, x[2] as path
    from unnest(v_urls) as u(url)
    cross join lateral regexp_match(u.url,
      '/storage/v1/object/public/(marketplace-merchant-applications)/([^?#]+)') as x
    where x is not null
    union all
    select 'merchant-payouts', q.path from public.marketplace_merchant_payout_qr q
    where q.merchant_id = any (v_closes)
    union all
    select 'marketplace-merchant-requirements', s.object_path
    from public.marketplace_merchant_requirement_submissions s
    join public.marketplace_merchant_applications a on a.id = s.application_id
    where a.user_id = p_user_id or a.merchant_id = any (v_closes)
  ) f;

  delete from public.marketplace_merchant_applications a
  where a.user_id = p_user_id or a.merchant_id = any (v_closes);

  if cardinality(v_closes) > 0 then
    -- El borrado de las credenciales borra también su secreto de Vault (disparador).
    delete from public.marketplace_merchant_mp_credentials where merchant_id = any (v_closes);
    delete from public.marketplace_merchant_bank_accounts where merchant_id = any (v_closes);
    delete from public.marketplace_merchant_payout_qr where merchant_id = any (v_closes);
    delete from public.marketplace_merchant_quick_replies where merchant_id = any (v_closes);
    delete from public.marketplace_merchant_payment_settings where merchant_id = any (v_closes);
    delete from public.marketplace_shipment_addresses where merchant_id = any (v_closes);
    delete from public.marketplace_banners where merchant_id = any (v_closes);

    -- Los productos con pedidos o reseñas se quedan vacíos; borrar rompería esos registros.
    update public.marketplace_products p
    set active = false, name = 'Producto eliminado', description = null, image_url = null,
        menu_section_id = null, category_id = null, updated_at = now()
    where p.merchant_id = any (v_closes)
      and (exists (select 1 from public.marketplace_order_items i where i.product_id = p.id)
        or exists (select 1 from public.marketplace_reviews v where v.product_id = p.id));
    delete from public.marketplace_products p
    where p.merchant_id = any (v_closes)
      and not exists (select 1 from public.marketplace_order_items i where i.product_id = p.id)
      and not exists (select 1 from public.marketplace_reviews v where v.product_id = p.id);
    delete from public.marketplace_menu_sections where merchant_id = any (v_closes);
    delete from public.marketplace_merchant_product_categories where merchant_id = any (v_closes);

    update public.marketplace_merchants
    set active = false, preview_visible = false, production_visible = false, open_override = false,
        name = 'Local eliminado', description = null, address = null, latitude = null, longitude = null,
        image_url = null, cover_image_url = null, transfer_instructions = null,
        business_hours = '{}'::jsonb, share_slug = null, tags = '{}'::text[], tag_keys = '{}'::text[],
        store_banner_title = null, store_banner_subtitle = null, store_banner_image_url = null,
        store_banner_active = false, updated_at = now()
    where id = any (v_closes);
    delete from public.marketplace_merchant_users where merchant_id = any (v_closes);
  end if;

  delete from public.marketplace_merchant_users where user_id = p_user_id;
  -- Un local que se queda sin nadie se cierra (no se elimina).
  update public.marketplace_merchants m set open_override = false, updated_at = now()
  where m.id = any (v_keeps)
    and not exists (select 1 from public.marketplace_merchant_users mu
      where mu.merchant_id = m.id and mu.active
        and not exists (select 1 from public.account_runtime_bindings b
          where b.user_id = mu.user_id and b.source = 'restaurant_panel_access'));

  delete from public.merchant_push_tokens where user_id = p_user_id;
  delete from public.native_push_tokens where user_id = p_user_id;
  delete from public.app_error_logs where user_id = p_user_id;

  -- Fotos y documentos personales (carpeta con el id de la cuenta en depósitos propios).
  if to_regclass('storage.objects') is not null then
    select v_files || coalesce(jsonb_agg(jsonb_build_object('bucket', o.bucket_id, 'path', o.name)), '[]'::jsonb)
      into v_files
    from storage.objects o
    where o.bucket_id in ('driver-onboarding', 'passenger-profile', 'passenger-verification',
                          'driver-payment-qr', 'withdrawal-qr')
      and starts_with(o.name, p_user_id::text || '/');
  end if;

  -- Con historial de viajes, pedidos o dinero no se intenta borrar: alguna clave en cascada
  -- podría llevarse registros que hay que conservar.
  v_history :=
    exists (select 1 from public.trips t where t.passenger_id = p_user_id or t.driver_id = p_user_id)
    or exists (select 1 from public.ride_requests x where x.passenger_id = p_user_id)
    or exists (select 1 from public.delivery_requests d where d.customer_id = p_user_id or d.courier_id = p_user_id)
    or exists (select 1 from public.marketplace_orders o
      where o.customer_id = p_user_id or o.assigned_driver_id = p_user_id)
    or exists (select 1 from public.marketplace_order_messages g where g.sender_id = p_user_id)
    or exists (select 1 from public.payment_transactions p where p.payer_id = p_user_id or p.payee_id = p_user_id)
    or exists (select 1 from public.wallet_transactions w where w.user_id = p_user_id)
    or exists (select 1 from public.driver_profiles d where d.id = p_user_id);

  if not v_history then
    begin
      delete from public.users u where u.id = p_user_id;
      delete from auth.users u where u.id = p_user_id;
      v_mode := 'deleted';
    exception when foreign_key_violation or restrict_violation then
      v_mode := 'anonymized';
    end;
  end if;

  if v_mode = 'anonymized' then
    v_email := 'eliminado-' || p_user_id::text || '@eliminado.invalid';

    -- Datos personales que no son registros de viajes ni de dinero.
    for r in
      select * from (values
        ('saved_addresses', 'user_id'), ('trusted_contacts', 'user_id'),
        ('marketplace_billing_profiles', 'user_id'), ('push_subscriptions', 'user_id'),
        ('notifications', 'user_id'), ('user_call_preferences', 'user_id'),
        ('passenger_identity', 'user_id'), ('passenger_identity_checks', 'user_id'),
        ('passenger_verification_documents', 'user_id'), ('driver_documents', 'driver_id'),
        ('face_pilot_results', 'user_id'), ('document_read_pilot_results', 'user_id'),
        ('whatsapp_verification_codes', 'user_id')
      ) as k(name, col)
    loop
      if exists (select 1 from information_schema.columns c
          where c.table_schema = 'public' and c.table_name = r.name and c.column_name = r.col) then
        execute format('delete from public.%I where %I = $1', r.name, r.col) using p_user_id;
      end if;
    end loop;

    -- Columnas personales de public.users que existan.
    for r in
      select c.column_name, c.is_nullable from information_schema.columns c
      where c.table_schema = 'public' and c.table_name = 'users'
        and c.column_name in ('full_name', 'phone', 'email', 'avatar_url', 'profile_photo_path',
          'profile_photo_taken_at', 'whatsapp_verified_phone', 'whatsapp_verified_at',
          'phone_country_code', 'phone_verified_at', 'last_zone_id', 'account_status')
    loop
      if r.column_name = 'full_name' then
        update public.users set full_name = 'Cuenta eliminada' where id = p_user_id;
      elsif r.column_name = 'account_status' then
        update public.users set account_status = 'blocked' where id = p_user_id;
      elsif r.is_nullable = 'YES' then
        execute format('update public.users set %I = null where id = $1', r.column_name) using p_user_id;
      end if;
    end loop;

    for r in
      select * from (values ('identities', 'user_id'), ('sessions', 'user_id'),
        ('refresh_tokens', 'user_id'), ('mfa_factors', 'user_id'), ('one_time_tokens', 'user_id'))
        as k(name, col)
    loop
      if to_regclass('auth.' || r.name) is not null then
        -- refresh_tokens guarda el id como texto.
        execute format('delete from auth.%I where %I::text = $1', r.name, r.col) using p_user_id::text;
      end if;
    end loop;

    update auth.users
    set email = v_email, phone = null, encrypted_password = '',
        raw_user_meta_data = '{}'::jsonb, raw_app_meta_data = '{}'::jsonb,
        email_change = '', phone_change = '', banned_until = '2999-01-01'::timestamptz,
        updated_at = now()
    where id = p_user_id;
  end if;

  insert into public.admin_audit_log(admin_user_id, action, entity_type, entity_id, details)
  values (null, 'merchant_account_deleted', 'users', p_user_id::text,
    jsonb_build_object('closed_merchants', v_closed, 'kept_merchants', to_jsonb(v_keeps), 'account', v_mode));

  return jsonb_build_object('deleted', true, 'account', v_mode, 'files', v_files);
end;
$function$;

revoke all on function public.merchant_account_delete_check_v1(uuid) from public, anon, authenticated;
revoke all on function public.merchant_account_delete_v1(uuid) from public, anon, authenticated;
grant execute on function public.merchant_account_delete_check_v1(uuid) to service_role;
grant execute on function public.merchant_account_delete_v1(uuid) to service_role;
