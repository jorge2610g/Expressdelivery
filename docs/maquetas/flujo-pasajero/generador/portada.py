"""Portadas nuevas de Restaurante y Súper (propuesta 2026-12-22).

proto.py inserta HTML, CSS y JS en la maqueta. Aquí las llaves van normales, sin doblar.
Fotos de relleno de Unsplash (img/fotos); en la app van las fotos reales de cada local y producto.
"""
import base64, glob, os
from pedidos import B, I, IF, FOR, BT, ELL

DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'img', 'fotos')
CSS = '.ph{background-color:#E6EEFC;background-size:cover;background-position:center;display:block;flex:none}\n' + '\n'.join(
    f".f-{os.path.basename(p)[:-5]}{{background-image:url(data:image/webp;base64,{base64.b64encode(open(p, 'rb').read()).decode()})}}" for p in sorted(glob.glob(DIR + '/*.webp')))

CSS += '''
.f-ofertas{background-color:#0B57D0;background-size:30px;background-repeat:no-repeat;background-image:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='white' stroke-width='2.6' stroke-linecap='round'%3E%3Cpath d='M19 5L5 19'/%3E%3Ccircle cx='7' cy='7' r='2.6'/%3E%3Ccircle cx='17' cy='17' r='2.6'/%3E%3C/svg%3E")}'''

def ph(cls, style):
    return f'<span class="ph {cls}" style="{style}"></span>'

def head(title, sub='', go='', x=''):
    s = f'<span style="font-size:12px;color:#4B5563">{sub}</span>' if sub else ''
    g = BT(go, f'flex:none;min-height:44px;border:none;background:transparent;padding:0 0 0 8px;font-size:13px;font-weight:800;color:{B}', 'Ver todo') if go else ''
    return f'<div style="display:flex;align-items:center;min-height:44px;margin:16px 0 6px;{x}"><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:1px"><span style="font-size:18px;font-weight:900;letter-spacing:-0.01em">{title}</span>{s}</span>{g}</div>'

def strip(body, gap=12):
    return f'<div class="nosb" style="display:flex;gap:{gap}px;overflow-x:auto;margin:0 -16px;padding:0 16px 2px;scroll-snap-type:x proximity;scroll-padding:0 16px">{body}</div>'

OFF = lambda s='left:8px;top:8px': IF('p.off', f'<span style="position:absolute;{s};padding:3px 7px;border-radius:8px;background:#D92D20;color:#FFFFFF;font-size:11.5px;font-weight:900">{{{{p.off}}}}</span>')
PRICE = '<span style="display:flex;align-items:baseline;gap:5px"><span style="{{p.priceSt}}">{{p.price}}</span>' + IF('p.old', '<span style="font-size:11.5px;color:#4B5563;text-decoration:line-through">{{p.old}}</span>') + '</span>'
# Botón de agregar: 44 px para tocar, círculo de 32 a la vista; con productos muestra cuántos
def add(pos):
    return BT('p.add', f'position:absolute;{pos};width:44px;height:44px;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:center', '<span style="{{p.addSt}}">' + IF('p.none', I('add', 20, B), 'true') + IF('p.some', '{{p.qty}}') + '</span>', 'aria-label="Agregar {{p.name}}"')

def prod(w, img_h, shop=True):
    s = f'<span style="font-size:11.5px;color:#4B5563;{ELL}">{{{{p.shop}}}}</span>' if shop else ''
    return (f'<div style="position:relative;flex:none;width:{w};scroll-snap-align:start">' + BT('p.open', 'width:100%;border:none;background:transparent;padding:0;display:flex;flex-direction:column;gap:3px;text-align:left;color:#111827',
        ph('{{p.ph}}', f'width:100%;height:{img_h}px;border-radius:16px;margin-bottom:4px')
        + f'<span style="font-size:13.5px;font-weight:800;line-height:1.2;width:100%;{ELL}">{{{{p.name}}}}</span>{s}{PRICE}') + OFF() + add(f'right:2px;top:{img_h - 42}px') + '</div>')

STAR = '<span style="display:flex;align-items:center;gap:2px;flex:none;font-size:13px;font-weight:800">' + I('star', 15, '#F59E0B') + '{{m.rating}}</span>'
PLUS = IF('m.plus', f'<span style="display:flex;align-items:center;gap:2px;padding:3px 7px;border-radius:8px;background:#FFFFFF;color:{B};font-size:11px;font-weight:900">{I("bolt", 13, B)}Plus</span>')
PROMO = IF('m.promo', '<span style="padding:3px 7px;border-radius:8px;background:#D92D20;color:#FFFFFF;font-size:11px;font-weight:900">{{m.promoT}}</span>')
def shop(w, h):
    return BT('m.open', f'flex:none;width:{w};border:none;background:transparent;padding:0;display:flex;flex-direction:column;text-align:left;color:#111827;scroll-snap-align:start', 
      f'<span style="position:relative;display:block;width:100%">' + ph('{{m.ph}}', f'width:100%;height:{h}px;border-radius:18px') + f'<span style="position:absolute;left:10px;top:10px;display:flex;gap:5px">{PROMO}{PLUS}</span></span>'
      + f'<span style="display:flex;align-items:center;gap:8px;width:100%;margin-top:8px"><span style="flex:1;min-width:0;font-size:15.5px;font-weight:900;{ELL}">{{{{m.name}}}}</span>{STAR}</span>'
      + f'<span style="font-size:12.5px;color:#4B5563;margin-top:2px;width:100%;{ELL}">{{{{m.line}}}}</span>', 'data-foto="{{m.name}}"')

AD = BT('a.open', 'position:relative;flex:none;width:{{a.w}};height:148px;border:none;border-radius:20px;overflow:hidden;padding:0;text-align:left;color:#FFFFFF;scroll-snap-align:start',
  ph('{{a.ph}}', 'position:absolute;inset:0') + '<span style="position:absolute;inset:0;background:linear-gradient(90deg,rgba(11,62,145,0.94) 0%,rgba(11,62,145,0.82) 42%,rgba(11,62,145,0) 82%)"></span>'
  + '<span style="position:absolute;left:16px;top:14px;bottom:14px;width:176px;display:flex;flex-direction:column;align-items:flex-start"><span style="font-size:11px;font-weight:700;opacity:.9">{{a.shop}}</span><span style="font-size:19px;font-weight:900;line-height:1.12;margin-top:3px">{{a.title}}</span>'
  + f'<span style="margin-top:auto;padding:7px 13px;border-radius:99px;background:#FFFFFF;color:{B};font-size:12.5px;font-weight:900">{{{{a.btn}}}}</span></span>'
  + '<span style="position:absolute;right:10px;bottom:10px;padding:2px 7px;border-radius:7px;background:rgba(17,24,39,0.6);font-size:10.5px;font-weight:700">Anuncio</span>', 'data-foto="{{a.shop}}"')

COUPON = BT('poCoupon', 'width:100%;margin-top:22px;min-height:64px;border:none;border-radius:18px;background:#E6EEFC;padding:10px 14px;display:flex;align-items:center;gap:12px;text-align:left;color:#111827',
  f'<span style="width:40px;height:40px;border-radius:20px;background:{B};display:flex;align-items:center;justify-content:center;flex:none">{I("local_offer", 21, "#FFFFFF")}</span><span style="flex:1;display:flex;flex-direction:column;gap:1px"><span style="font-size:14.5px;font-weight:900">{{{{poCouponT}}}}</span><span style="font-size:12.5px;color:#4B5563">{{{{poCouponS}}}}</span></span>' + I('chevron_right', 22, '#4B5563'))

CIRCLE = BT('c.pick', 'flex:none;width:72px;border:none;background:transparent;padding:0;display:flex;flex-direction:column;align-items:center;gap:6px;color:#111827', '<span style="{{c.ring}}">' + ph('{{c.ph}}', 'width:60px;height:60px;border-radius:30px') + '</span><span style="{{c.txt}}">{{c.name}}</span>', 'aria-pressed="{{c.on}}" aria-label="{{c.name}}"')
AISLE = BT('c.pick', 'border:none;background:transparent;padding:0;display:flex;flex-direction:column;align-items:center;gap:6px;color:#111827;min-width:0', '<span style="{{c.box}}">' + ph('{{c.ph}}', 'width:100%;height:58px;border-radius:13px') + '</span><span style="{{c.txt}}">{{c.name}}</span>', 'aria-pressed="{{c.on}}" aria-label="{{c.name}}"')

RANK = ('<div style="{{p.rowSt}}">' + BT('p.open', 'flex:1;min-width:0;min-height:76px;border:none;background:transparent;padding:0;display:flex;align-items:center;gap:12px;text-align:left;color:#111827',
  f'<span style="width:18px;flex:none;text-align:center;font-size:20px;font-weight:900;color:{B}">{{{{p.n}}}}</span>' + ph('{{p.ph}}', 'width:56px;height:56px;border-radius:14px')
  + f'<span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:14px;font-weight:800;{ELL}">{{{{p.name}}}}</span><span style="font-size:12px;color:#4B5563;{ELL}">{{{{p.shop}}}}</span>{PRICE}</span>') + '<span style="position:relative;width:44px;height:44px;flex:none">' + add('right:0;top:0') + '</span></div>')

CHIP = lambda h, st, t, ic='': BT(h, '{{' + st + '}}', (I(ic, 16) if ic else '') + t)
CHIPS = strip(CHIP('mkOpenSort', 'mkSortSt', '{{mkSortName}}', 'swap_vert') + CHIP('mkDeals', 'mkDealsSt', 'Descuentos') + CHIP('mkPlus', 'mkPlusSt', 'Express Plus') + CHIP('mkOpenEta', 'mkEtaSt', '{{mkEtaName}}', 'schedule'), 8)
LISTING = ('<div style="display:flex;flex-direction:column;gap:20px;margin-top:14px">' + FOR('poList', 'm', shop('100%', 138)) + '</div>'
  + IF('mkNone', '<div style="display:flex;flex-direction:column;align-items:center;gap:6px;padding:28px 24px;text-align:center">' + I('store_mall_directory', 44, '#4B5563') + '<span style="font-size:16px;font-weight:900">Sin locales por ahora</span><span style="font-size:13px;color:#4B5563">Prueba otro filtro o categoría.</span></div>'))

HTML = (
  # Categorías arriba
  IF('poFood', strip(FOR('poCats', 'c', CIRCLE, 6), 8), 'true')
  + IF('poSup', '<div style="display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:12px 10px">' + FOR('poCats', 'c', AISLE, 8) + '</div>')
  + IF('poAll',
    '<div style="margin-top:18px">' + strip(FOR('poAds', 'a', AD)) + '</div>'
    + IF('poFood', head('Los mejores restaurantes', 'Mejor calificados por los clientes', 'poGoBest') + strip(FOR('poBest', 'm', shop('226px', 124)))
        + head('Descuentos de hoy', 'Platos con precio rebajado', 'poGoDeals') + strip(FOR('poDeals', 'p', prod('148px', 118)))
        + COUPON + head('Los más pedidos', 'Lo que más se pidió esta semana') + '<div>' + FOR('poTop', 'p', RANK, 4) + '</div>', 'true')
    + IF('poSup', head('Ofertas de la semana', 'Precios rebajados por tiempo limitado', 'poGoDeals') + strip(FOR('poDeals', 'p', prod('136px', 112)))
        + head('Los más vendidos', 'Lo que más se compra en tu ciudad') + '<div style="display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:14px 10px">' + FOR('poTop', 'p', prod('100%', 92, False), 6) + '</div>'
        + COUPON + head('Frutas y verduras', 'Frescas, para hoy', 'poGoFresh') + strip(FOR('poFresh', 'p', prod('136px', 112)))), 'true')
  + IF('poSome', '<div style="display:flex;align-items:center;margin:18px 0 0">' + '<span style="flex:1;font-size:18px;font-weight:900">{{poSomeT}}</span>' + BT('poClear', f'min-height:44px;border:none;background:transparent;padding:0 0 0 8px;font-size:13px;font-weight:800;color:{B}', 'Quitar filtros') + '</div>'
      + IF('poHasP', '<div style="margin-top:6px">' + strip(FOR('poProds', 'p', prod('136px', 112))) + '</div>'))
  + head('{{poListT}}', '{{mkCount}}', '', 'margin-bottom:4px;') + CHIPS + LISTING)

JS = r'''
    // ---- Portadas de Restaurante y Súper ----
    const poS = mkV === 'markets', PHP = { alm: 'bowl', pol: 'pollo', caz: 'sopa', jug: 'jugo', pfa: 'pizza', pme: 'pizza', las: 'lasana', ham: 'burger', ppa: 'pollo', pap: 'papas', leche: 'leche', yogur: 'yogur', queso: 'queso', mante: 'mante', platano: 'platano', tomate: 'tomate', palta: 'palta', papa: 'papa', arroz: 'arroz', aceite: 'aceite', cafe: 'cafe', agua: 'agua', jugo: 'jugo', sus: 'sushi', tor: 'torta', tna: 'postre', ens: 'verdura', pan: 'pan', limp: 'limpieza', carne: 'carne' };
    const PHM = { 'Sabores del Puerto': 'bowl', 'Pizzería Don Luis': 'pizza', 'Pollos El Norte': 'burger', 'Sushi Cavancha': 'sushi', 'Dulce Norte': 'torta', 'Súper Central': 'super', 'Minimarket Prat': 'pan', 'Frutería La Vega': 'verdura' };
    const PHC = { Pizza: 'pizza', Hamburguesas: 'burger', Sushi: 'sushi', 'Comida casera': 'sopa', Pollo: 'pollo', Postres: 'torta', 'Frutas y verduras': 'verdura', 'Lácteos': 'queso', Abarrotes: 'arroz', Carnes: 'carne', 'Panadería': 'pan', Bebidas: 'jugo', Limpieza: 'limpieza' };
    const poP = (id, n) => { const p = oView(oP(id)); return { ...p, n: (n || 0) + 1, ph: 'f-' + PHP[id], addSt: 'width: 32px; height: 32px; border-radius: 16px; display: flex; align-items: center; justify-content: center; font-size: 14px; font-weight: 900; box-shadow: 0 2px 8px rgba(17,24,39,0.22); ' + (p.qty ? 'background: #0B57D0; color: #FFFFFF' : 'background: #FFFFFF'), rowSt: 'display: flex; align-items: center; gap: 6px; border-top: ' + (n ? '1px solid #E5E7EB' : 'none') }; };
    const poM = (m) => ({ name: m[1], rating: m[2], ph: 'f-' + PHM[m[1]], plus: m[6], promo: m[5], promoT: { 'Sabores del Puerto': '−17% hoy', 'Sushi Cavancha': '−20% hoy', 'Súper Central': 'Ofertas', 'Frutería La Vega': '−24% hoy' }[m[1]] || 'Promo', line: m[7].slice(0, 2).join(', ') + ' · ' + m[3].join('-') + ' min · ' + (m[4] ? 'Envío ' + om(cp(m[4])) : 'Envío gratis'), open: mkOpen(m[1]) });
    const poCat = st.mkCat || '', poOn = !!(poCat || st.mkD || st.mkP || mkE || mkSo), poIds = poS ? ['leche', 'aceite', 'limp', 'ens', 'platano', 'tomate', 'palta', 'papa', 'yogur', 'queso', 'mante', 'arroz', 'cafe', 'carne', 'pan', 'jugo', 'agua'] : ['alm', 'sus', 'pfa', 'pme', 'ham', 'ppa', 'pol', 'caz', 'tor', 'tna'];
    const poIn = (p) => (!poCat || p.sec === poCat || (MKM.find((m) => m[1] === p.shop)[7].includes(poCat) && !poS)) && (!st.mkD || p.offer) && (!st.mkP || MKM.find((m) => m[1] === p.shop)[6]);
    const poAds = poS ? [['Semana de frutas y verduras', 'Frutería La Vega', 'verdura', 'Ver ofertas'], ['Llena tu despensa con descuento', 'Súper Central', 'super', 'Comprar'], ['Pan recién horneado en 15 minutos', 'Minimarket Prat', 'pan', 'Pedir ahora']]
      : [['Rolls de salmón con 20 % menos', 'Sushi Cavancha', 'sushi', 'Pedir ahora'], ['La pizza familiar para compartir', 'Pizzería Don Luis', 'pizza', 'Ver menú'], ['Envío gratis todo el día', 'Pollos El Norte', 'burger', 'Pedir ahora']];
    const poTxt = (on) => 'font-size: 11.5px; line-height: 1.15; text-align: center; font-weight: ' + (on ? '900' : '700') + '; color: ' + (on ? '#0B57D0' : '#111827');
    const poOff = { mkCat: '', mkD: false, mkP: false, mkEta: 0, mkSort: 0 };
    Object.assign(v, { poFood: !poS, poSup: poS, poAll: !poOn, poSome: poOn, poSomeT: poCat || (st.mkD ? 'Con descuento' : st.mkP ? 'Express Plus' : mkSo ? mkSorts[mkSo] : 'Hasta ' + mkE + ' min'), poClear: () => set(poOff),
      poCats: [...MKC.filter((c) => mkIn(c[0])).map((c) => { const on = poCat === c[1]; return { name: c[1], on: on ? 'true' : 'false', ph: 'f-' + PHC[c[1]], pick: () => set({ mkCat: on ? '' : c[1] }), txt: poTxt(on), ring: 'padding: 2px; border-radius: 34px; border: 2.5px solid ' + (on ? '#0B57D0' : 'transparent'), box: 'width: 100%; box-sizing: border-box; padding: 2px; border-radius: 17px; border: 2px solid ' + (on ? '#0B57D0' : 'transparent') }; }), ...(poS ? [{ name: 'Ofertas', on: st.mkD ? 'true' : 'false', ph: 'f-ofertas', pick: () => set({ mkD: !st.mkD, mkCat: '' }), txt: poTxt(!!st.mkD), box: 'width: 100%; box-sizing: border-box; padding: 2px; border-radius: 17px; border: 2px solid ' + (st.mkD ? '#0B57D0' : 'transparent') }] : [])],
      poAds: poAds.map((a) => ({ title: a[0], shop: a[1], ph: 'f-' + a[2], btn: a[3], w: '304px', open: mkOpen(a[1]) })),
      poBest: MKM.filter((m) => mkIn(m[0])).sort((a, b) => b[2] - a[2]).slice(0, 4).map(poM), poList: mkList.map(poM), poListT: poOn ? (poS ? 'Tiendas' : 'Restaurantes') : poS ? 'Todos los supermercados' : 'Todos los restaurantes',
      poDeals: (poS ? ['leche', 'ens', 'aceite', 'limp'] : ['sus', 'alm', 'tor']).map(poP), poTop: (poS ? ['platano', 'arroz', 'palta', 'cafe', 'mante', 'tomate'] : ['pfa', 'ham', 'ppa', 'caz']).map(poP), poFresh: ['tomate', 'palta', 'platano', 'papa'].map(poP),
      poProds: poIds.map(oP).filter(poIn).map((p) => poP(p.id)), poHasP: poIds.map(oP).some(poIn),
      poGoBest: () => set({ mkSort: 1 }), poGoDeals: () => set({ mkD: true }), poGoFresh: () => set({ mkCat: 'Frutas y verduras' }),
      poCouponT: 'Tienes un cupón de ' + om(cp(1000)), poCouponS: poS ? 'Úsalo en tu compra del súper' : 'Úsalo en tu próximo pedido', poCoupon: () => spGo('benefits'),
      mkHits: mkN ? [...MKM.filter((m) => mkIn(m[0]) && m[1].toLowerCase().includes(mkN)).map((m) => ({ icon: 'storefront', name: m[1], sub: 'Local', open: mkOpen(m[1]) })), ...OP.filter((p) => p.sup === poS && (p.name + ' ' + p.shop).toLowerCase().includes(mkN)).slice(0, 6).map((p) => ({ icon: poS ? 'local_grocery_store' : 'fastfood', name: p.name, sub: p.shop, open: oOpenP(p.id) }))] : [] });
    v.mkNoHits = !!mkN && !v.mkHits.length;
'''
