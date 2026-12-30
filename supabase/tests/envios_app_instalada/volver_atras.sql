-- Deshace 20270213000000_envios_en_app_instalada.
do $$ begin
  execute replace(pg_get_functiondef('public.app_zone_context_v3(numeric,numeric,text,text)'::regprocedure), ',
    ''services'', public.zone_services_with_parcels_v1(coalesce(v_base->''services'', ''[]''::jsonb), v_parcel, p_for)', '');
end $$;
drop trigger if exists a0_parcel_request_category on public.ride_requests;
drop function if exists public.parcel_request_category_v1();
drop function if exists public.zone_services_with_parcels_v1(jsonb, jsonb, text);
