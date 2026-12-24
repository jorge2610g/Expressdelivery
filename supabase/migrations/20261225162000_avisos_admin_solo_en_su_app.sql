-- Los avisos de administrador (soporte, SOS y recargas por aprobar) van a Express Admin, no a la app
-- de pasajeros y conductores de la misma cuenta. Se frenan antes de guardarse: ni aviso al teléfono ni
-- fila en Express. Los del propio viaje, pedido o cuenta de esa persona no se tocan.
--
-- Quien todavía no tiene abierta la sesión en Express Admin los sigue recibiendo en Express, para que
-- un SOS nunca quede sin avisar. Quien no es administrador activo, o no puede ver soporte o recargas en
-- el panel, deja de recibirlos.
create or replace function public.skip_admin_notice_in_express_v1()
returns trigger language plpgsql security definer set search_path to 'public' as $$
declare v_admin public.admin_users%rowtype; v_perm text;
begin
  select * into v_admin from public.admin_users where user_id = new.user_id and active;
  if not found then return null; end if;

  v_perm := case new.type when 'emergency_admin' then 'safety_sos.view'
                          when 'wallet_topup_pending' then 'payments.adjust_wallet' end;
  if v_admin.access_role <> 'super_admin'
     and (v_perm is null or v_perm <> all(coalesce(v_admin.allowed_permissions, '{}'))) then
    return null;
  end if;

  -- Express Admin instalada y con la sesión abierta: allí llega por admin_push_send_v1.
  if exists (
    select 1 from public.admin_push_tokens t
    join auth.sessions s on s.id = t.session_id and s.user_id = t.user_id
    where t.user_id = new.user_id
  ) then return null; end if;
  return new;
exception when others then
  return new; -- ante la duda, se avisa
end $$;
revoke all on function public.skip_admin_notice_in_express_v1() from public, anon, authenticated;

drop trigger if exists trg_a_skip_admin_notice_in_express on public.notifications;
create trigger trg_a_skip_admin_notice_in_express before insert on public.notifications for each row
  when (new.type in ('support_new', 'emergency_admin', 'wallet_topup_pending'))
  execute function public.skip_admin_notice_in_express_v1();
