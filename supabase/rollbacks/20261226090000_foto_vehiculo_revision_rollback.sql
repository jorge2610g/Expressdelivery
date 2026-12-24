-- Vuelta atrás de 20261226090000_foto_vehiculo_revision. No borra driver_vehicle_photo_reviews ni las
-- columnas nuevas de driver_profiles: guardan qué fotos se rechazaron o pidieron. Sin los disparadores
-- ni las funciones nadie bloquea por ellas. No vuelve a conectar a nadie.
drop trigger if exists a3_driver_pending_photo_guard on public.driver_profiles;
drop trigger if exists trg_driver_profile_photo_answered on public.driver_profiles;
drop trigger if exists zz_driver_photo_disconnect on public.driver_profiles;
drop trigger if exists zz_driver_photo_disconnect on public.driver_documents;
drop trigger if exists zz_driver_photo_disconnect on public.driver_vehicle_photo_reviews;
drop trigger if exists zz_driver_photo_after_service on public.trips;
drop trigger if exists zz_driver_photo_after_service on public.delivery_requests;

do $mig$
declare
  x record; v_def text;
begin
  for x in select * from (values
    ('public.queued_dispatch_candidates_v1(public.ride_requests)',
     '
    and public.driver_pending_photo_requests_v1(dp.id) = ''[]''::jsonb', ''),
    ('public.admin_drivers_board_v1(text,uuid,text,text,integer,integer)',
     'select f.*, public.driver_pending_photo_requests_v1(f.user_id) as photo_requests,
      (case when public.driver_pending_photo_requests_v1(f.user_id) <> ''[]''::jsonb
        then array[''foto_pedida''] else array[]::text[] end) || array_remove(',
     'select f.*, array_remove(')
  ) t(fn, antes, despues) loop
    v_def := pg_get_functiondef(x.fn::regprocedure);
    execute replace(v_def, x.antes, x.despues);
  end loop;
end $mig$;

drop trigger if exists trg_driver_vehicle_photos_guard on public.driver_vehicles;
drop function if exists public.driver_vehicle_photos_guard_v1();
drop function if exists public.submit_my_vehicle_photo_v1(text);
drop function if exists public.my_pending_photo_requests_v1();
drop function if exists public.trg_driver_pending_photo_guard();
drop function if exists public.trg_driver_profile_photo_answered();
drop function if exists public.trg_driver_photo_disconnect();
drop function if exists public.trg_driver_photo_disconnect_after_service();
drop function if exists public.driver_photo_disconnect_v1(uuid);
drop function if exists public.admin_driver_request_profile_photo_v1(uuid,text,text);
drop function if exists public.driver_pending_photo_requests_v1(uuid);
drop function if exists public.admin_driver_vehicle_photos_request_v1(uuid,text,text);
drop function if exists public.admin_driver_vehicle_photos_replace_v1(uuid,text,text,text);
drop function if exists public.admin_driver_vehicle_photos_review_v1(uuid,text,text,text,text);
drop function if exists public.admin_driver_vehicle_photos_v1(uuid,text);
drop function if exists public.driver_vehicle_photo_notify_v1(uuid,text,text);
drop function if exists public.driver_vehicle_photo_check_path_v1(uuid,text);
drop function if exists public.driver_vehicle_photo_lock_v1(uuid);
drop function if exists public.driver_vehicle_photo_admin_check_v1(uuid,text,text);

-- Versión de 20261225164000.
create or replace function public.admin_operator_can_upload_driver_file(p_name text)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select case
    when split_part(coalesce(p_name, ''), '/', 1) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      and split_part(p_name, '/', 2) in ('profile', 'documents')
    then coalesce(public.admin_can(
      case split_part(p_name, '/', 2) when 'profile' then 'drivers.edit' else 'drivers.review_documents' end,
      public.admin_zone_of_user(split_part(p_name, '/', 1)::uuid)), false)
    else false
  end;
$$;
revoke all on function public.admin_operator_can_upload_driver_file(text) from public, anon;
grant execute on function public.admin_operator_can_upload_driver_file(text) to authenticated;

-- admin_push_tick_v1 de 20261225100000.
create or replace function public.admin_push_tick_v1()
returns void language plpgsql security definer set search_path to 'public' as $$
declare r record;
begin
  if not exists (select 1 from public.admin_push_tokens) then return; end if;
  delete from public.admin_push_sent where created_at < now() - interval '30 days';

  -- Pedidos y envíos sin repartidor después de 5 minutos. Con ofertas por elegir, decide el cliente.
  for r in
    select d.id, d.channel, d.pickup_address, o.id as order_id, m.name as merchant,
           coalesce(o.zone_id, public.service_zone_id_for_point(d.pickup_latitude::numeric, d.pickup_longitude::numeric)) as zone_id
    from public.delivery_requests d
    left join public.marketplace_orders o on o.id = d.marketplace_order_id
    left join public.marketplace_merchants m on m.id = o.merchant_id
    where d.status = 'searching' and d.courier_id is null
      and d.created_at between now() - interval '3 hours' and now() - interval '5 minutes'
      and not exists (select 1 from public.admin_push_sent s where s.key = 'courier:' || d.id)
      and not exists (select 1 from public.delivery_driver_offers f
        where f.delivery_id = d.id and f.status = 'pending' and (f.expires_at is null or f.expires_at > now()))
  loop
    perform public.admin_push_send_v1('courier:' || r.id, r.channel, r.zone_id, 'delivery.view', 'courier', r.id::text,
      case when r.order_id is null then 'Envío' else 'Pedido' end || ' sin repartidor',
      '#' || upper(left(coalesce(r.order_id, r.id)::text, 6)) || ' · ' || coalesce(r.merchant, r.pickup_address, ''));
  end loop;

  -- Local que no acepta el pedido en 5 minutos.
  for r in
    select o.id, o.channel, o.zone_id, m.name as merchant
    from public.marketplace_orders o join public.marketplace_merchants m on m.id = o.merchant_id
    where o.accepted_at is null and o.status not in ('delivered', 'cancelled')
      and o.created_at > now() - interval '3 hours' and o.updated_at <= now() - interval '5 minutes'
      and public.merchant_order_needs_accept_v1(o)
      and not exists (select 1 from public.admin_push_sent s where s.key = 'merchant:' || o.id)
  loop
    perform public.admin_push_send_v1('merchant:' || r.id, r.channel, r.zone_id, 'delivery_orders.view', 'merchant', r.id::text,
      'El local no responde', r.merchant || ' no acepta el pedido #' || upper(left(r.id::text, 6)));
  end loop;

  -- Conductor nuevo: se espera 5 minutos por si la aprobación automática lo resuelve sola.
  for r in
    select d.id, d.zone_id, u.full_name, d.onboarding_completed_at as at
    from public.driver_profiles d join public.users u on u.id = d.id
    where d.approval_status = 'pending'
      and d.onboarding_completed_at between now() - interval '1 day' and now() - interval '5 minutes'
  loop
    perform public.admin_push_send_v1('driver:' || r.id || ':' || extract(epoch from r.at)::bigint,
      public.admin_user_runtime_environment(r.id), r.zone_id, 'drivers.approve', 'driver', r.id::text,
      'Conductor nuevo por revisar', coalesce(nullif(trim(r.full_name), ''), 'Conductor'));
  end loop;

  -- Documentos de un conductor ya registrado que siguen pendientes o con un caso por revisar. Un aviso por archivo subido.
  for r in
    select d.driver_id, p.zone_id, u.full_name,
           string_agg(distinct coalesce(q.label, 'Documento'), ', ') as labels,
           md5(string_agg(concat_ws('|', d.id, d.front_object_path, d.back_object_path, d.selfie_object_path), '|' order by d.id)) as sig
    from public.driver_documents d
    join public.driver_profiles p on p.id = d.driver_id and p.approval_status <> 'pending'
    join public.users u on u.id = d.driver_id
    left join public.driver_document_requirements q on q.id = d.requirement_id
    left join lateral (select min(c.created_at) as at from public.document_review_cases c
      where c.document_id = d.id and c.status = 'pending') c on true
    where (d.status = 'pending' or c.at is not null)
      and coalesce(c.at, d.updated_at) between now() - interval '1 day' and now() - interval '5 minutes'
      and coalesce(d.front_object_path, d.back_object_path, d.selfie_object_path) is not null
    group by 1, 2, 3
  loop
    perform public.admin_push_send_v1('document:' || r.driver_id || ':' || r.sig,
      public.admin_user_runtime_environment(r.driver_id), r.zone_id, 'drivers.review_documents', 'document', r.driver_id::text,
      'Documento por revisar', coalesce(nullif(trim(r.full_name), ''), 'Conductor') || ' · ' || r.labels);
  end loop;
exception when others then
  raise warning 'admin_push_tick_v1: %', sqlerrm;
end $$;
revoke all on function public.admin_push_tick_v1() from public, anon, authenticated;
