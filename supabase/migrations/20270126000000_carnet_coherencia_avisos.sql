-- Pedido por el propietario: que se le dé una vuelta completa al carnet (lo que no se ve, lo mal escrito, lo que se
-- contradice) y que sea el conductor quien lo corrija. El lector ya dice qué falló en look_reasons; aquí se convierte
-- en una frase clara, en el motivo del documento y en el aviso. Mismos 3 intentos de antes; no cambia ninguna decisión.
create or replace function public.identity_look_text_v1(p_reasons text[]) returns text
language sql immutable set search_path to 'public' as $$
  select case
    when p_reasons && array['foto_no_se_ve'] then 'La foto de tu cara en el carnet no se ve. Toma otra sin dedos, brillos ni nada encima.'
    when p_reasons && array['numero_no_se_ve'] then 'El número del carnet no se ve completo. Toma otra foto sin dedos ni brillos.'
    when p_reasons && array['nombre_no_se_ve'] then 'Tus nombres o apellidos no se ven completos en el carnet. Toma otra foto sin dedos ni brillos.'
    when p_reasons && array['fecha_no_se_ve'] then 'Una fecha del carnet no se ve completa. Toma otra foto sin dedos ni brillos.'
    when p_reasons && array['menor_de_edad'] then 'Según la fecha de nacimiento del carnet eres menor de 18 años.'
    when p_reasons && array['reverso_no_coincide'] then 'El frente y el reverso no coinciden. Sube las dos caras del mismo carnet, nítidas.'
    when p_reasons && array['fecha_imposible', 'fechas_no_cuadran'] then 'Las fechas del carnet no cuadran o no se leen bien. Toma la foto del original, nítida y de cerca.'
    when p_reasons && array['numero_mal_escrito', 'numero_disparejo'] then 'El número del carnet no se lee bien. Toma la foto del original, nítida y de cerca.'
    when p_reasons && array['nombre_mal_escrito'] then 'El nombre del carnet no se lee bien. Toma la foto del original, nítida y de cerca.'
    when p_reasons && array['lectura_insegura'] then 'El carnet no se lee bien. Toma la foto de cerca, con buena luz y sin moverte.'
    when p_reasons && array['fotocopia', 'foto_de_pantalla', 'no_es_plastico_real'] then 'Parece una copia o la foto de una pantalla. Toma la foto del carnet original.'
    else 'No se ve como un carnet oficial. Toma la foto del original: completo, a color y sin nada encima.' end
$$;
revoke all on function public.identity_look_text_v1(text[]) from public, anon, authenticated;
grant execute on function public.identity_look_text_v1(text[]) to service_role;

do $do$
declare
  f text := pg_get_functiondef('public.driver_document_retry_open_v1(uuid,text[])'::regprocedure);
  g text := pg_get_functiondef('public.driver_auto_approval_evaluate_core_v1(uuid,boolean)'::regprocedure);
  a text; b text;
begin
  if position('identity_look_text_v1' in f) = 0 then
    a := $a$'No se ve como un carnet oficial. Toma la foto del original: completo, a color y sin nada encima.'$a$;
    b := $a$     order by x like 'names%', x like '%\_number\_mismatch', x limit 1;$a$;
    if length(f) - length(replace(f, a, '')) <> length(a) or length(f) - length(replace(f, b, '')) <> length(b) then
      raise exception 'driver_document_retry_open_v1 cambió';
    end if;
    f := replace(f, a, $n$public.identity_look_text_v1((select j.look_reasons from public.document_review_jobs j
          where j.document_id = d.id and j.kind = 'identity_card' order by j.created_at desc limit 1))$n$);
    -- Lo que se vio en el carnet es más concreto que «no se lee bien»: va antes.
    execute replace(f, b, $n$     order by x like 'names%', x like '%\_number\_mismatch', x !~ '_(not_document|wrong_type)$', x not like '%\_odd\_look', x limit 1;$n$);
  end if;
  if position('identity_look_text_v1' in g) = 0 then
    a := $a$'Tu carnet no se ve como uno oficial. Entra a Mis documentos y toma la foto del original: completo, a color y sin nada encima. Te quedan '$a$;
    if length(g) - length(replace(g, a, '')) <> length(a) then raise exception 'driver_auto_approval_evaluate_core_v1 cambió'; end if;
    execute replace(g, a, $n$public.identity_look_text_v1((select j.look_reasons from public.document_review_jobs j
                    where j.id = nullif(v_ri->>'job_id', '')::uuid)) || ' Entra a Mis documentos y súbela de nuevo. Te quedan '$n$);
  end if;
end $do$;
