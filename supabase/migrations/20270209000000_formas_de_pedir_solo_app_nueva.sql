-- «Pedir sin destino» y «Tarifa propuesta por el conductor» (solicitudes sin precio) no se ofrecen a
-- un conductor cuyo Android es anterior a 1.6.28: esa app no las conoce y las muestra sin precio
-- («La tarifa de esta solicitud no es válida»). Manda el último teléfono o navegador que abrió la
-- cuenta. La web siempre está al día.

create or replace function public.driver_app_shows_request_v1(p_driver_id uuid, p_pricing_mode text)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select coalesce(p_pricing_mode, '') not in ('agreed', 'driver_offer')
    or coalesce((
      select t.platform <> 'android'
          or case when split_part(t.app_version, '+', 1) ~ '^[0-9]+(\.[0-9]+)*$'
                  then string_to_array(split_part(t.app_version, '+', 1), '.')::int[] >= array[1, 6, 28]
                  else false end
      from public.native_push_tokens t
      where t.user_id = p_driver_id
      order by t.last_seen_at desc nulls last
      limit 1
    ), true);
$$;
revoke all on function public.driver_app_shows_request_v1(uuid, text) from public, anon, authenticated;

-- Aviso al conductor y lista de solicitudes: mismo filtro, sobre la función viva.
do $migracion$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.notify_ride_candidates(public.ride_requests,numeric,numeric)'::regprocedure);
  v_new := replace(v_def,
    'from public.ride_dispatch_candidates(p_request, p_min_km, p_max_km) c',
    'from public.ride_dispatch_candidates(p_request, p_min_km, p_max_km) c' || chr(10) ||
    '    where public.driver_app_shows_request_v1(c.driver_id, p_request.pricing_mode)');
  if v_new = v_def then raise exception 'notify_ride_candidates cambió: revisar la migración'; end if;
  execute v_new;

  v_def := pg_get_functiondef('public.available_ride_requests_for_driver_v3(text)'::regprocedure);
  v_new := replace(v_def,
    'or public.driver_accepts_ride_payment_v1(v_uid, r);',
    'or (public.driver_accepts_ride_payment_v1(v_uid, r)' || chr(10) ||
    '         and public.driver_app_shows_request_v1(v_uid, r.pricing_mode));');
  if v_new = v_def then raise exception 'available_ride_requests_for_driver_v3 cambió: revisar la migración'; end if;
  execute v_new;
end
$migracion$;
