-- Aplicada el 2026-12-20 (registrada como 20261220165546).
-- La app del cliente recibe la portada del local (cover_image_url) además del logo
-- (image_url): detalle del local, feed por categoría e inicio de Market.
-- Parche vivo: cada texto debe aparecer exactamente 1 vez.
do $mig$
declare
  v_def text;
  v_edit record;
  v_count int;
begin
  for v_edit in
    select * from (values
      (1, 'public.marketplace_merchant_detail_v2(uuid,text)'::regprocedure,
          $o$'image_url',m.image_url,$o$,
          $n$'image_url',m.image_url,'cover_image_url',m.cover_image_url,$n$),
      (2, 'public.marketplace_category_feed_v2(text,text,uuid,text,boolean,boolean,integer)'::regprocedure,
          $o$m.id,m.name,m.description,m.image_url,$o$,
          $n$m.id,m.name,m.description,m.image_url,m.cover_image_url,$n$),
      (3, 'public.marketplace_home_v2(text,uuid,numeric,numeric,uuid)'::regprocedure,
          $o$m.id,m.category_key,m.name,m.description,m.image_url,$o$,
          $n$m.id,m.category_key,m.name,m.description,m.image_url,m.cover_image_url,$n$)
    ) e(n, fn, old_text, new_text)
    order by n
  loop
    v_def := pg_get_functiondef(v_edit.fn);
    v_count := (length(v_def) - length(replace(v_def, v_edit.old_text, ''))) / length(v_edit.old_text);
    if v_count <> 1 then
      raise exception 'Edición %: se esperaba 1 coincidencia y hay %', v_edit.n, v_count;
    end if;
    execute replace(v_def, v_edit.old_text, v_edit.new_text);
  end loop;
end
$mig$;
