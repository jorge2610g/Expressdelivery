-- Las cuentas de Prueba (conductor y pasajero) también deben verificar su WhatsApp
-- mientras esté activo «Verificar WhatsApp en cuentas nuevas».
create or replace function public.whatsapp_verification_status_v1()
returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare
  s record; u record; v_required boolean; v_verified boolean; v_preview boolean;
begin
  if auth.uid() is null then raise exception 'No autorizado'; end if;
  select * into s from public.app_settings where id = true;
  select id, phone, created_at, whatsapp_verified_at, whatsapp_verified_phone
    into u from public.users where id = auth.uid();
  if u.id is null or coalesce(trim(u.phone), '') = '' then
    return jsonb_build_object('required', false, 'verified', false, 'phone', null);
  end if;
  select exists(select 1 from public.account_runtime_bindings b
                where b.user_id = auth.uid() and b.environment = 'preview')
    into v_preview;
  v_verified := u.whatsapp_verified_at is not null
                and u.whatsapp_verified_phone is not distinct from u.phone;
  v_required := not v_verified and (
    coalesce(s.whatsapp_verification_critical_enabled, false)
    or (coalesce(s.whatsapp_verification_enabled, false)
        and (v_preview
             or (s.whatsapp_verification_started_at is not null
                 and u.created_at >= s.whatsapp_verification_started_at)))
  );
  return jsonb_build_object('required', v_required, 'verified', v_verified, 'phone', u.phone);
end $$;
revoke all on function public.whatsapp_verification_status_v1() from public, anon;
grant execute on function public.whatsapp_verification_status_v1() to authenticated;
