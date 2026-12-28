-- La portada del inicio respeta el interruptor de Restaurante y Súper de la
-- ciudad (`zone_market_module_env`): lo oculto o en «Muy pronto» no sale.
-- No enciende ningún servicio.
create or replace function public.passenger_home_feed_v1(
  p_channel text default 'production',
  p_zone_id uuid default null,
  p_lat numeric default null,
  p_lng numeric default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_env text := case when lower(coalesce(p_channel,'production'))='preview' then 'preview' else 'production' end;
  v_cover jsonb;
  v_covers jsonb;
  v_state jsonb;
  v_items jsonb;
  v_out jsonb := '[]'::jsonb;
  v_zone uuid;
  s public.passenger_home_sections%rowtype;
begin
  -- Cada portada valida la sesión, la zona y si el servicio está disponible.
  -- Basta uno de los dos: el inicio muestra solo lo del que está activo en la ciudad.
  v_covers := '{}'::jsonb;
  v_cover := public.marketplace_service_cover_v1('restaurants',v_env,p_zone_id);
  v_zone := coalesce((v_cover->>'zone_id')::uuid,p_zone_id);
  v_state := public.zone_market_modules_state_v1(v_zone,v_env);
  if coalesce((v_cover->>'enabled')::boolean,false) and v_state->>'restaurants'='active' then
    v_covers := v_covers || jsonb_build_object('restaurants',v_cover);
  end if;
  v_cover := public.marketplace_service_cover_v1('markets',v_env,v_zone);
  if coalesce((v_cover->>'enabled')::boolean,false) and v_state->>'markets'='active' then
    v_covers := v_covers || jsonb_build_object('markets',v_cover);
  end if;
  if v_covers='{}'::jsonb then
    return jsonb_build_object('enabled',false,'sections','[]'::jsonb);
  end if;

  for s in
    select * from public.passenger_home_sections h
    where h.zone_id=v_zone and h.environment=v_env and h.active
      and (h.service_key is null or v_covers ? h.service_key)
    order by h.sort_order,h.created_at
  loop
    v_items := '[]'::jsonb;
    if s.kind='banners' then
      select coalesce(jsonb_agg(jsonb_build_object(
          'title',b.value->>'title','cta_label',b.value->>'cta_label',
          'merchant_id',m.id,'merchant_name',m.name,'category_key',m.category_key,
          'image_url',coalesce(nullif(b.value->>'image_url',''),nullif(m.cover_image_url,''),nullif(m.image_url,'')))
        order by b.ordinality),'[]'::jsonb)
      into v_items
      from jsonb_array_elements(s.banners) with ordinality b
      left join public.marketplace_merchants m
        on m.id=nullif(b.value->>'merchant_id','')::uuid
       and m.active and m.zone_id=v_zone and v_covers ? m.category_key
       and case when v_env='preview' then m.preview_visible else m.production_visible end
      where (nullif(b.value->>'merchant_id','') is null or m.id is not null)
        and coalesce(nullif(b.value->>'starts_at','')::timestamptz,now())<=now()
        and coalesce(nullif(b.value->>'ends_at','')::timestamptz,'infinity')>now();
    else
      v_cover := v_covers->s.service_key;
      if s.kind='categories' then
        v_items := v_cover->'categories';
      elsif s.kind='products' then
        select coalesce(jsonb_agg(x.p order by x.n),'[]'::jsonb) into v_items from (
          select p.value as p,row_number() over (order by
            case when s.rule='manual' then array_position(s.item_ids,(p.value->>'id')::uuid) end,
            case when s.rule='deals' then -(p.value->>'discount_percent')::numeric end,
            case when s.rule='lowest_price' then (p.value->>'effective_price')::numeric end,
            p.ordinality) as n
          from jsonb_array_elements(v_cover->'featured_products') with ordinality p
          where case s.rule
            when 'manual' then (p.value->>'id')::uuid=any(s.item_ids)
            when 'deals' then (p.value->>'discount_percent')::numeric>0
            when 'popular' then (p.value->>'sold_recent')::numeric>0
            else true end
          order by n limit 12
        ) x;
      else
        select coalesce(jsonb_agg(x.m order by x.n),'[]'::jsonb) into v_items from (
          select (m.value-'search_terms')||jsonb_build_object('top_discount',coalesce(d.off,0)) as m,
            row_number() over (order by
              case when s.rule='manual' then array_position(s.item_ids,(m.value->>'id')::uuid) end,
              case when s.rule='rating' then -coalesce((m.value->>'rating')::numeric,0) end,
              case when s.rule='popular' then -coalesce(d.sold,0) end,
              case when s.rule='nearest' and p_lat is not null and p_lng is not null then
                (g.latitude-p_lat)^2+((g.longitude-p_lng)*cos(radians(p_lat)))^2 end nulls last,
              (m.value->>'eta_max_minutes')::numeric nulls last,
              m.ordinality) as n
          from jsonb_array_elements(v_cover->'merchants') with ordinality m
          join public.marketplace_merchants g on g.id=(m.value->>'id')::uuid
          left join (
            select p.value->>'merchant_id' as id,max((p.value->>'discount_percent')::numeric) as off,
                   sum((p.value->>'sold_recent')::numeric) as sold
            from jsonb_array_elements(v_cover->'featured_products') p group by 1
          ) d on d.id=m.value->>'id'
          where s.rule<>'manual' or (m.value->>'id')::uuid=any(s.item_ids)
          order by n limit 12
        ) x;
      end if;
    end if;
    -- Una sección sin datos no se muestra.
    if jsonb_array_length(coalesce(v_items,'[]'::jsonb))>0 then
      v_out := v_out || jsonb_build_array(jsonb_build_object(
        'id',s.id,'kind',s.kind,'service_key',s.service_key,'rule',s.rule,
        'title',s.title,'subtitle',s.subtitle,'items',v_items));
    end if;
  end loop;
  return jsonb_build_object('enabled',true,'zone_id',v_zone,'sections',v_out);
end;
$function$;
