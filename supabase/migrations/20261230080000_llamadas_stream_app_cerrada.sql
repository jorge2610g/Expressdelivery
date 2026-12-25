-- Llamadas con Stream: también suenan con la app de la otra persona cerrada.
-- Solo cambia donde `stream_calls_enabled` está encendido; ZEGO queda igual.
create or replace function public.call_route_for_counterpart(p_counterpart_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_me public.user_call_preferences%rowtype;
  v_other public.user_call_preferences%rowtype;
  v_has_trip boolean;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;

  select exists (
    select 1 from public.trips t
    where t.status not in ('completed','cancelled')
      and (
        (t.passenger_id = v_uid and t.driver_id = p_counterpart_id)
        or (t.driver_id = v_uid and t.passenger_id = p_counterpart_id)
      )
  ) or exists (
    select 1 from public.delivery_requests d
    where d.status not in ('delivered','cancelled')
      and d.courier_id is not null
      and (
        (d.customer_id = v_uid and d.courier_id = p_counterpart_id)
        or (d.courier_id = v_uid and d.customer_id = p_counterpart_id)
      )
  ) into v_has_trip;
  if not v_has_trip then
    raise exception 'No hay un viaje activo con esta persona';
  end if;

  -- Interruptor por alcance de llamadas por internet (ZEGO). Apagado: solo el telefono normal.
  if not public.feature_switch_enabled_v1('zego_calls_enabled', v_uid) then
    return jsonb_build_object('route', 'phone', 'reason', 'internet_calls_disabled');
  end if;

  select * into v_me from public.user_call_preferences where user_id = v_uid;
  select * into v_other from public.user_call_preferences where user_id = p_counterpart_id;

  if coalesce(v_other.app_foreground, false)
     and v_other.app_seen_at > now() - interval '90 seconds' then
    return jsonb_build_object('route', 'internet');
  end if;

  if coalesce(v_me.overlay_enabled, false) and coalesce(v_other.overlay_enabled, false) then
    return jsonb_build_object('route', 'internet', 'background', true);
  end if;

  -- Con Stream el aviso de llamada no necesita el permiso de mostrar sobre otras apps:
  -- basta con que la otra persona se haya conectado hace poco (6 h, lo mismo que exige
  -- `zego-call`) y tenga la app que sabe mostrarlo.
  if public.feature_switch_enabled_v1('stream_calls_enabled', v_uid)
     and public.feature_switch_enabled_v1('stream_calls_enabled', p_counterpart_id)
     and exists (
       select 1 from public.voice_call_sessions s
       where s.user_id = p_counterpart_id
         and s.provider = 'stream'
         and s.last_seen_at > now() - interval '6 hours'
     )
     and exists (
       select 1 from public.native_push_tokens n
       where n.user_id = p_counterpart_id
         and n.active
         and n.platform = 'android'
         and n.app_build >= 212
     ) then
    return jsonb_build_object('route', 'internet', 'background', true);
  end if;

  return jsonb_build_object('route', 'unavailable', 'reason', 'counterpart_away');
end;
$function$;
