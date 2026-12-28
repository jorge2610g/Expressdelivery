"""Inicio con Restaurante o Súper activo: debajo del mapa sigue la portada general (propuesta 2026-12-24).

Se ve con Restaurante o Súper activo, aunque falten otros servicios, y solo lo del que esté activo. Las secciones, su orden y cuáles se ven salen del
panel (Restaurantes y Súper › Portada y categorías › General). Una sección sin datos no se muestra.
Reutiliza las tarjetas de portada.py. proto.py inserta HTML y JS. Aquí las llaves van normales, sin doblar.
"""
from pedidos import B, IF, FOR, BT, I
from portada import AD, CIRCLE, PRICE, OFF, ph, shop, head as _head, strip as _strip
from pedidos import ELL

strip = lambda body, gap=12: _strip(body, gap).replace('0 -16px', '0 -18px').replace('0 16px', '0 18px')
head = lambda title, sub='', go='': _head(title, sub, go, 'margin-top:24px;')

# Producto sin botón «+»: en el inicio no hay carrito a la vista, se agrega desde el producto.
def prod(w, img_h):
    return ('<div style="position:relative;flex:none;width:' + w + ';scroll-snap-align:start">' + BT('p.open', 'width:100%;border:none;background:transparent;padding:0;display:flex;flex-direction:column;gap:3px;text-align:left;color:#111827',
        ph('{{p.ph}}', f'width:100%;height:{img_h}px;border-radius:16px;margin-bottom:4px')
        + f'<span style="font-size:13.5px;font-weight:800;line-height:1.2;width:100%;{ELL}">{{{{p.name}}}}</span><span style="font-size:11.5px;color:#4B5563;{ELL}">{{{{p.shop}}}}</span>{PRICE}') + OFF() + '</div>')

HTML = IF('h4On', '<div style="padding:0 18px;display:flex;flex-direction:column">'
  + '<div style="margin-top:24px">' + strip(FOR('h4Ads', 'a', AD)) + '</div>'
  + IF('h4Rest', '<div>' + head('¿Qué se te antoja?', '', 'h4GoFood') + strip(FOR('h4Food', 'c', CIRCLE, 6), 8)
  + head('Restaurantes destacados', 'Mejor calificados por los clientes', 'h4GoBest') + strip(FOR('h4Best', 'm', shop('226px', 124)))
  + head('Descuentos en restaurantes', 'Platos con precio rebajado', 'h4GoFoodDeals') + strip(FOR('h4FoodDeals', 'p', prod('148px', 118))) + '</div>', 'true')
  + IF('h4Sup', '<div><div style="margin-top:24px">' + strip(FOR('h4Ads2', 'a', AD)) + '</div>'
  + head('Ofertas del súper', 'Precios rebajados por tiempo limitado', 'h4GoSupDeals') + strip(FOR('h4SupDeals', 'p', prod('136px', 112)))
  + head('Pasillos del súper', '', 'h4GoSup') + strip(FOR('h4Aisles', 'c', CIRCLE, 6), 8)
  + head('Supermercados cerca de ti', '', 'h4GoSup') + strip(FOR('h4Shops', 'm', shop('226px', 124))) + '</div>', 'true')
  + '</div>', 'true')

JS = r'''
    // ---- Inicio con Restaurante o Súper: portada general ----
    const h4Go = (svc, x) => () => set({ screen: 'market', mkSvc: svc, mkCat: '', mkQ: '', mkSort: 0, mkD: false, mkP: false, mkEta: 0, mkSh: '', ...x });
    const h4Cat = (svc) => MKC.filter((c) => c[0] === svc).map((c) => ({ name: c[1], on: 'false', ph: 'f-' + PHC[c[1]], pick: h4Go(svc, { mkCat: c[1] }), txt: poTxt(false), ring: 'padding: 2px; border-radius: 34px; border: 2.5px solid transparent' }));
    const h4Ad = (a, w) => ({ title: a[0], shop: a[1], ph: 'f-' + a[2], btn: a[3], w, open: mkOpen(a[1]) });
    Object.assign(v, { h4On: [0, 2, 3, 8].includes(st.homeSet || 0), h4Rest: st.homeSet !== 8, h4Sup: !st.homeSet || st.homeSet === 8,
      h4Ads: [['Rolls de salmón con 20 % menos', 'Sushi Cavancha', 'sushi', 'Pedir ahora'], ['Semana de frutas y verduras', 'Frutería La Vega', 'verdura', 'Ver ofertas']].slice(st.homeSet === 8 ? 1 : 0, !st.homeSet || st.homeSet === 8 ? 2 : 1).map((a) => h4Ad(a, '304px')),
      h4Ads2: [['Llena tu despensa con descuento', 'Súper Central', 'super', 'Comprar']].map((a) => h4Ad(a, '100%')),
      h4Food: h4Cat('restaurants'), h4Aisles: h4Cat('markets'),
      h4Best: MKM.filter((m) => m[0] === 'restaurants').sort((a, b) => b[2] - a[2]).slice(0, 4).map(poM), h4Shops: MKM.filter((m) => m[0] === 'markets').map(poM),
      h4FoodDeals: ['sus', 'alm', 'tor'].map(poP), h4SupDeals: ['leche', 'ens', 'aceite', 'limp'].map(poP),
      h4GoFood: h4Go('restaurants'), h4GoSup: h4Go('markets'), h4GoBest: h4Go('restaurants', { mkSort: 1 }), h4GoFoodDeals: h4Go('restaurants', { mkD: true }), h4GoSupDeals: h4Go('markets', { mkD: true }) });
'''
