-- La revisión de la foto de perfil del conductor pasa a ser un interruptor por ciudad («driver_photo_quality_enabled»),
-- como Socure. Encendido en Prueba y apagado en Producción: nada cambia hasta que el propietario lo encienda.
do $do$
declare
  f text := pg_get_functiondef('public.feature_switch_scoped_keys_v1()'::regprocedure);
  a text := $a$'socure_docv_enabled',$a$;
begin
  if position('driver_photo_quality_enabled' in f) > 0 then return; end if;
  if length(f) - length(replace(f, a, '')) <> length(a) then raise exception 'feature_switch_scoped_keys_v1 cambió'; end if;
  execute replace(f, a, a || $n$
    'driver_photo_quality_enabled',$n$);
end $do$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('driver_photo_quality_enabled', 'preview', true), ('driver_photo_quality_enabled', 'production', false)
on conflict do nothing;

create or replace function public.driver_photo_quality_enabled_v1(p_user uuid) returns boolean
language sql stable security definer set search_path to 'public' as $$
  select coalesce(public.feature_switch_enabled_v1('driver_photo_quality_enabled', p_user,
    (select p.zone_id from public.driver_profiles p where p.id = p_user)), false)
$$;
