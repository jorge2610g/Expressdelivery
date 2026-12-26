"""Restaurante y Súper: local, producto, carrito, pago y seguimiento.

proto.py inserta HTML y JS en la maqueta. Aquí las llaves van normales, sin doblar.
"""
B = '#0B57D0'

def I(n, s=20, c='#111827', x=''):
    return f'<span class="mi" style="font-size:{s}px;color:{c};flex:none;{x}">{n}</span>'

def IF(k, body, v='false'):
    return '<sc-if value="{{' + k + '}}" hint-placeholder-val="{{' + v + '}}">' + body + '</sc-if>'

def FOR(l, a, body, n=3):
    return '<sc-for list="{{' + l + '}}" as="' + a + f'" hint-placeholder-count="{n}">' + body + '</sc-for>'

def BT(h, style, body, extra=''):
    return '<button type="button" onClick="{{' + h + '}}" ' + extra + ' style="font-family:inherit;cursor:pointer;' + style + '">' + body + '</button>'

CARD = 'background:#FFFFFF;border:1px solid #E5E7EB;border-radius:18px;box-sizing:border-box;'
MAIN = f'width:100%;min-height:52px;border:none;border-radius:14px;background:{B};color:#FFFFFF;font-size:15px;font-weight:900;display:flex;align-items:center;justify-content:center;gap:8px;'
LINE = f'width:100%;min-height:48px;border-radius:14px;border:1px solid #D1D5DB;background:#FFFFFF;color:{B};font-size:14px;font-weight:700;display:flex;align-items:center;justify-content:center;gap:8px;'
SIM = 'min-height:36px;padding:0 12px;border-radius:18px;border:1px dashed #6B7280;background:#FFFFFF;font-size:11.5px;font-weight:700;color:#374151;'
FIELD = 'width:100%;box-sizing:border-box;height:46px;border:1px solid #D1D5DB;border-radius:14px;background:#FFFFFF;padding:0 12px;font-size:14px;color:#111827;'
ELL = 'white-space:nowrap;overflow:hidden;text-overflow:ellipsis;'
PAGE = 'position:absolute;inset:0;background:#F1F3F6;font-family:Roboto,sans-serif;color:#111827;display:flex;flex-direction:column;z-index:3'
FOOT = 'flex:none;padding:8px 14px 16px;background:#F1F3F6;display:flex;flex-direction:column;gap:8px'
SCRIM = 'position:absolute;inset:0;background:rgba(17,24,39,0.45);display:flex;font-family:Roboto,sans-serif;color:#111827;'

def round_btn(h, icon, label, badge=False):
    b = IF('oHasCart', f'<span style="position:absolute;right:-3px;top:-3px;min-width:18px;height:18px;box-sizing:border-box;padding:0 4px;border-radius:9px;background:#D92D20;color:#FFFFFF;font-size:11px;font-weight:900;display:flex;align-items:center;justify-content:center">{{{{oCount}}}}</span>') if badge else ''
    return BT(h, 'position:relative;width:44px;height:44px;flex:none;border:1px solid #E5E7EB;border-radius:22px;background:#FFFFFF;padding:0;display:flex;align-items:center;justify-content:center', I(icon, 22) + b, f'aria-label="{label}"' + (' data-carrito="icono"' if badge else '') + (' data-volver="local"' if h == 'oShopBack' else ''))

def bar(h, title, right=''):
    return ('<div style="height:56px;flex:none;background:#FFFFFF;display:flex;align-items:center;gap:4px;padding:0 10px 0 6px">'
            + BT(h, 'width:44px;height:44px;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:center', I('arrow_back', 24), 'aria-label="Volver"')
            + f'<span style="flex:1;font-size:20px;font-weight:900">{title}</span>{right}</div>')

def pic(item, size):
    """Foto de relleno: en la app va la foto real del producto."""
    return IF(item + '.food', I('fastfood', size, B), 'true') + IF(item + '.sup', I('shopping_basket', size, B))

def cover(h):
    return f'<span data-cover="1" style="height:{h}px;background:#E6EEFC;display:flex;align-items:center;justify-content:center;width:100%">' + IF('oShop.food', I('restaurant', 64, '#A9C2F0'), 'true') + IF('oShop.sup', I('local_grocery_store', 64, '#A9C2F0')) + '</span>'

LOGO = f'<span style="width:80px;height:80px;border-radius:20px;border:3px solid #FFFFFF;box-sizing:border-box;background:{B};color:#FFFFFF;font-size:32px;font-weight:900;display:flex;align-items:center;justify-content:center">{{{{oShop.ini}}}}</span>'

def pill(icon, text, hi=False):
    return f'<span style="display:flex;align-items:center;gap:4px;padding:6px 9px;border-radius:99px;background:{"#E6EEFC" if hi else "#F1F3F6"};color:{B if hi else "#111827"};font-size:11.5px;font-weight:800">{I(icon, 14, B if hi else "#4B5563")}{text}</span>'

OFF = lambda i: IF(i + '.off', f'<span style="padding:2px 6px;border-radius:7px;background:#FEF2F2;color:#D92D20;font-size:11px;font-weight:900">{{{{{i}.off}}}}</span>')
OLD = lambda i, s=12: IF(i + '.old', f'<span style="font-size:{s}px;color:#4B5563;text-decoration:line-through">{{{{{i}.old}}}}</span>')

# ---- Carrito en la portada: botón arriba y barra flotante sobre el menú inferior ----
CART_TOP = round_btn('oGoCart','shopping_bag','Carrito',True)
CART_FLOAT = IF('oHasCart','<div style="position:absolute;left:16px;right:16px;bottom:100px;z-index:4;transition:transform .24s cubic-bezier(.22,.61,.36,1);transform:{{cartMove}}">' + BT('oGoCart', MAIN + 'box-shadow:0 6px 18px rgba(0,0,0,0.25);', I('shopping_bag',20,'#FFFFFF') + 'Ver carrito · {{oCount}} · {{oSub}}', 'data-carrito="barra"') + '</div>')

# ---- Menú del restaurante ----
SHOP_R = IF('oIsMenu', f'''<div style="{PAGE}"><div class="nosb" style="flex:1;overflow-y:auto;padding-bottom:24px">
<div style="position:relative">{cover(200)}<div style="position:absolute;left:16px;right:16px;top:14px;display:flex;justify-content:space-between">{round_btn('oShopBack','arrow_back','Volver')}{round_btn('oGoCart','shopping_bag','Carrito',True)}</div></div>
<div style="position:relative;{CARD}border-radius:22px;margin:-26px 16px 0;padding:50px 16px 16px;box-shadow:0 7px 18px rgba(0,0,0,0.08);display:flex;flex-direction:column;gap:5px"><span style="position:absolute;left:16px;top:-40px">{LOGO}</span>
<span style="font-size:20px;font-weight:900">{{{{oShop.name}}}}</span><span style="font-size:14px;color:#4B5563">{{{{oShop.desc}}}}</span>
<span style="display:flex;flex-wrap:wrap;gap:7px;margin-top:5px">{pill('star','{{oShop.rating}}')}{pill('schedule','{{oShop.eta}}')}{pill('delivery_dining','{{oShop.fee}}')}{IF('oShop.plus', pill('bolt','Express Plus',True))}</span></div>
<div style="margin:12px 16px 0;border-bottom:1px solid #E5E7EB;display:flex">{FOR('oTabs','t', BT('t.pick','{{t.style}}','{{t.name}}','aria-pressed="{{t.on}}"'))}</div>
{IF('oTab0', f'<div class="nosb" style="display:flex;gap:7px;overflow-x:auto;padding:14px 16px 4px">{FOR("oSecs","s",BT("s.pick","{{s.style}}","{{s.name}}",chr(97)+"ria-pressed=" + chr(34) + "{{s.on}}" + chr(34)))}</div>' + FOR('oMenu','g', '<div style="padding:12px 16px 2px;display:flex;flex-direction:column;gap:9px"><span style="font-size:18px;font-weight:900">{{g.name}}</span>' + FOR('g.items','p', BT('p.open', CARD + 'padding:12px;display:flex;gap:12px;align-items:center;text-align:left;color:#111827;width:100%', '<span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:3px"><span style="font-size:15px;font-weight:800">{{p.name}}</span>' + IF('p.desc','<span style="font-size:12.5px;line-height:1.35;color:#4B5563">{{p.desc}}</span>') + '<span style="display:flex;align-items:center;gap:6px;margin-top:5px"><span style="font-size:15px;font-weight:900">{{p.price}}</span>' + OLD('p') + OFF('p') + '</span></span><span style="position:relative;width:88px;height:88px;flex:none;border-radius:16px;background:#E6EEFC;display:flex;align-items:center;justify-content:center">' + pic('p',34) + f'<span style="position:absolute;right:-6px;bottom:-6px;width:32px;height:32px;box-sizing:border-box;border-radius:11px;border:2px solid #FFFFFF;background:{B};display:flex;align-items:center;justify-content:center">' + I('add',20,'#FFFFFF') + '</span></span>', 'aria-label="{{p.name}}"')) + '</div>'), 'true')}
{IF('oTab1', '<div style="padding:14px 16px;display:flex;flex-direction:column;gap:9px">' + FOR('oRevs','r', f'<div style="{CARD}padding:14px;display:flex;flex-direction:column;gap:6px"><span style="display:flex;align-items:center;gap:2px">' + FOR('r.stars','x', I('star',17,'#F59E0B'),5) + '<span style="flex:1;text-align:right;font-size:12px;color:#4B5563">{{r.date}}</span></span><span style="font-size:14px;line-height:1.4">{{r.text}}</span></div>') + '</div>')}
{IF('oTab2', f'<div style="margin:14px 16px;{CARD}">' + FOR('oInfo','r', '<div style="{{r.style}}">' + '<span class="mi" style="font-size:22px;color:#4B5563">{{r.icon}}</span><span style="display:flex;flex-direction:column;gap:2px"><span style="font-size:15px">{{r.name}}</span><span style="font-size:13px;color:#4B5563">{{r.text}}</span></span></div>') + '</div>')}
</div>{IF('oHasCart', f'<div style="{FOOT}">' + BT('oGoCart', MAIN, I('shopping_bag',20,'#FFFFFF') + 'Ver carrito · {{oCount}}', 'data-carrito="barra"') + '</div>')}</div>''')

# ---- Tienda del súper ----
PCARD = (f'<div style="{CARD}border-radius:16px;overflow:hidden;display:flex;flex-direction:column;height:236px;width:100%">'
 + BT('p.open','flex:1;min-height:0;border:none;padding:0;background:#E6EEFC;position:relative;display:flex;align-items:center;justify-content:center;width:100%', I('shopping_basket',40,B) + IF('p.off','<span style="position:absolute;left:8px;top:8px;padding:3px 7px;border-radius:8px;background:#D92D20;color:#FFFFFF;font-size:11px;font-weight:900">{{p.off}}</span>'), 'aria-label="{{p.name}}"')
 + '<span style="padding:8px 10px 6px;font-size:13px;font-weight:800;line-height:1.2;height:31px">{{p.name}}</span>'
 + '<span style="padding:0 8px 10px 10px;display:flex;align-items:flex-end;min-height:36px"><span style="flex:1;min-width:0;display:flex;flex-direction:column">' + OLD('p',11.5) + '<span style="{{p.priceSt}}">{{p.price}}</span></span>'
 + IF('p.none', BT('p.add', f'width:36px;height:36px;border:none;border-radius:12px;background:{B};padding:0;display:flex;align-items:center;justify-content:center', I('add',22,'#FFFFFF'), 'aria-label="Agregar {{p.name}}" data-agrega="1"'), 'true')
 + IF('p.some', '<span style="display:flex;align-items:center;background:#E6EEFC;border-radius:12px">' + BT('p.sub','width:30px;height:36px;border:none;background:transparent;padding:0', I('remove',18,B), 'aria-label="Quitar {{p.name}}"') + '<span style="font-size:13px;font-weight:900">{{p.qty}}</span>' + BT('p.add','width:30px;height:36px;border:none;background:transparent;padding:0', I('add',18,B), 'aria-label="Agregar {{p.name}}" data-agrega="1"') + '</span>')
 + '</span></div>')
GRID = '<div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;padding:0 12px 20px">'
SHOP_M = IF('oIsStore', f'''<div style="{PAGE}"><div style="flex:none;background:#FFFFFF;padding:8px 12px;display:flex;align-items:center;gap:10px">{round_btn('oShopBack','arrow_back','Volver')}<div style="flex:1;min-width:0;position:relative;display:flex;align-items:center"><span style="position:absolute;left:11px;display:flex">{I('search',20,'#4B5563')}</span><input value="{{{{oQ}}}}" onChange="{{{{oType}}}}" placeholder="Buscar en la tienda" aria-label="Buscar en la tienda" style="{FIELD}height:44px;padding-left:38px"></div>{round_btn('oGoCart','shopping_bag','Carrito',True)}</div>
<div class="nosb" style="flex:1;overflow-y:auto;padding-bottom:20px">
{IF('oHomeView', f"""{cover(170)}<div style="position:relative;padding:48px 16px 4px;display:flex;flex-direction:column;gap:5px"><span style="position:absolute;left:16px;top:-40px">{LOGO}</span><span style="font-size:22px;font-weight:900">{{{{oShop.name}}}}</span><span style="display:flex;align-items:center;gap:10px;font-size:13px;color:#4B5563"><span style="display:flex;align-items:center;gap:2px">{I('location_on',15,'#4B5563')}{{{{oCity}}}}</span><span style="padding:3px 9px;border-radius:99px;background:#ECFDF3;color:#16A34A;font-size:12px;font-weight:800">Abierto hasta 22:00</span></span></div>
<div style="margin:10px 16px 6px;{CARD}padding:12px 8px;display:flex">{FOR('oFacts','f','<span style="flex:1;display:flex;flex-direction:column;align-items:center;gap:2px">' + f'<span class="mi" style="font-size:20px;color:{B}">' + '{{f.icon}}</span><span style="font-size:13.5px;font-weight:900">{{f.value}}</span><span style="font-size:11.5px;color:#4B5563">{{f.name}}</span></span>')}</div>
<p style="margin:0;padding:14px 16px 8px;font-size:18px;font-weight:900">Categorías</p><div style="display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:6px;padding:0 12px">{FOR('oCats','c',BT('c.pick','border:none;background:transparent;padding:0;display:flex;flex-direction:column;align-items:center;gap:4px;color:#111827',f'<span style="width:100%;aspect-ratio:1;border-radius:14px;background:#E6EEFC;color:{B};font-size:24px;font-weight:900;display:flex;align-items:center;justify-content:center">' + '{{c.ini}}</span><span style="font-size:11.5px;font-weight:700;line-height:1.15">{{c.name}}</span>'),4)}</div>
{BT('oDeals',f'margin:14px 16px 0;width:338px;height:118px;border:none;border-radius:18px;background:linear-gradient(90deg,{B},#0B3E91);color:#FFFFFF;padding:16px;display:flex;flex-direction:column;justify-content:center;gap:4px;text-align:left','<span style="font-size:20px;font-weight:900">Ofertas de la semana</span><span style="font-size:13px">Precios rebajados en lácteos y abarrotes</span>')}
{FOR('oRows','r','<div style="display:flex;align-items:center;padding:12px 8px 2px 16px"><span style="flex:1;font-size:18px;font-weight:900">{{r.name}}</span>' + BT('r.all',f'border:none;background:transparent;min-height:44px;padding:0 10px;font-size:14px;font-weight:700;color:{B}','Ver todo','aria-label="Ver todo: {{r.name}}"') + '</div><div class="nosb" style="display:flex;gap:8px;overflow-x:auto;padding:0 16px 4px">' + FOR('r.items','p','<div style="width:156px;flex:none">' + PCARD + '</div>') + '</div>')}""", 'true')}
{IF('oCatView', '<div class="nosb" style="display:flex;gap:7px;overflow-x:auto;padding:10px 12px 6px">' + FOR('oViews','s',BT('s.pick','{{s.style}}','{{s.name}}','aria-pressed="{{s.on}}"')) + '</div>')}
{IF('oListView', '<p style="{{oListSt}}">{{oListTitle}}</p>' + GRID + FOR('oList','p',PCARD) + '</div>')}
</div>{IF('oHasCart', f'<div style="{FOOT}">' + BT('oGoCart', MAIN, I('shopping_bag',20,'#FFFFFF') + 'Ver carrito · {{oCount}} · {{oSub}}', 'data-carrito="barra"') + '</div>')}</div>''')

# ---- Producto (hoja que sube al 92 %) ----
QTY = lambda d, n, u: f'<span style="display:flex;align-items:center;{CARD}border-radius:14px;padding:0 4px">' + BT(d,'width:40px;height:48px;border:none;background:transparent;padding:0',I('remove',20,B),'aria-label="Quitar uno"') + '<span style="width:26px;text-align:center;font-size:15px;font-weight:900">{{' + n + '}}</span>' + BT(u,'width:40px;height:48px;border:none;background:transparent;padding:0',I('add',20,B),'aria-label="Agregar uno"') + '</span>'
PROD = IF('oProdOpen', f'''<div onClick="{{{{opClose}}}}" style="{SCRIM}align-items:flex-end;z-index:9"><div role="dialog" aria-label="{{{{op.name}}}}" onClick="{{{{mkStop}}}}" style="width:100%;height:92%;background:#F1F3F6;border-radius:26px 26px 0 0;overflow:hidden;display:flex;flex-direction:column">
<div class="nosb" style="flex:1;overflow-y:auto"><div data-prodfoto="1" style="position:relative;height:210px;background:#E6EEFC;display:flex;align-items:center;justify-content:center">{pic('op',80)}<span style="position:absolute;right:14px;top:14px">{round_btn('opClose','close','Cerrar')}</span></div>
<div style="padding:12px 14px 20px;display:flex;flex-direction:column">{IF('op.off','<span style="align-self:flex-start;padding:5px 9px;border-radius:99px;background:#ECFDF3;color:#16A34A;font-size:11px;font-weight:900;margin-bottom:8px">Promoción</span>')}<span style="font-size:21px;font-weight:900">{{{{op.name}}}}</span><span style="margin-top:5px;font-size:14px;line-height:1.35;color:#4B5563">{{{{op.desc}}}}</span>
<span style="margin-top:10px;display:flex;align-items:center;gap:8px"><span style="font-size:20px;font-weight:900">{{{{op.price}}}}</span>{OLD('op',14)}<span style="flex:1"></span>{I('star',18,'#F59E0B')}<span style="font-size:14px;font-weight:800;margin-left:-4px">{{{{op.rating}}}}</span></span>
{FOR('opGroups','g',f'<div style="margin-top:14px;{CARD}padding:14px;display:flex;flex-direction:column">' + '<span style="display:flex;align-items:center"><span style="flex:1;font-size:15px;font-weight:900">{{g.name}}</span><span style="font-size:11px;font-weight:700;color:#4B5563">{{g.rule}}</span></span>' + FOR('g.opts','x',BT('x.pick','{{x.style}}','<span style="{{x.box}}">' + IF('x.on',I('check',14,'#FFFFFF')) + '</span><span style="flex:1;font-size:14px;font-weight:600">{{x.name}}</span><span style="font-size:13px;font-weight:700;color:#4B5563">{{x.extra}}</span>','aria-pressed="{{x.onTxt}}"')) + '</div>',2)}
<label style="margin-top:16px;font-size:12px;font-weight:700;color:#4B5563;display:flex;flex-direction:column;gap:5px">Nota del producto<input value="{{{{opNote}}}}" onChange="{{{{opSetNote}}}}" placeholder="Ej. sin cebolla" style="{FIELD}"></label>
{IF('opHasRec','<p style="margin:20px 0 10px;font-size:18px;font-weight:900">Otras personas lo combinaron con</p><div class="nosb" style="display:flex;gap:10px;overflow-x:auto">' + FOR('opRec','p',BT('p.open',CARD+'width:150px;flex:none;padding:0;overflow:hidden;text-align:left;color:#111827;display:flex;flex-direction:column','<span style="height:84px;background:#E6EEFC;display:flex;align-items:center;justify-content:center;width:100%">' + pic('p',34) + '</span><span style="padding:9px 10px;display:flex;flex-direction:column;gap:4px;width:130px"><span style="font-size:13px;font-weight:800;'+ELL+'">{{p.name}}</span><span style="font-size:14px;font-weight:900">{{p.price}}</span></span>')) + '</div>')}
</div></div>
<div style="{FOOT};flex-direction:row;gap:12px;padding-top:10px">{QTY('opLess','opQty','opMore')}{BT('opAdd',MAIN+'flex:1;width:auto;','Agregar · {{opTotal}}', 'data-agrega="1"')}</div></div></div>''')

# ---- Carrito ----
CART = IF('oIsCart', f'''<div style="{PAGE}">{bar('oCartBack','Carrito',f'<span style="position:relative;margin-right:8px;display:flex">{I("shopping_bag",24)}' + IF('oHasCart','<span style="position:absolute;right:-8px;top:-6px;min-width:17px;height:17px;box-sizing:border-box;padding:0 4px;border-radius:9px;background:#D92D20;color:#FFFFFF;font-size:10.5px;font-weight:900;display:flex;align-items:center;justify-content:center">{{oCount}}</span>') + '</span>')}
{IF('oNoCart', '<div style="flex:1;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:8px;padding:30px;text-align:center">' + I('shopping_bag',52,'#6B7280') + '<span style="font-size:18px;font-weight:900">Tu carrito está vacío</span><span style="font-size:14px;color:#4B5563">Agrega productos para continuar.</span></div>')}
{IF('oHasCart', f"""<div class="nosb" style="flex:1;overflow-y:auto;padding:10px 14px 18px;display:flex;flex-direction:column">
<div style="{CARD}border-radius:16px;padding:10px 12px;display:flex;align-items:center;gap:10px"><span style="width:38px;height:38px;border-radius:12px;background:#E6EEFC;display:flex;align-items:center;justify-content:center;flex:none">{I('storefront',21,B)}</span><span style="flex:1;min-width:0;display:flex;flex-direction:column"><span style="font-size:14px;font-weight:900">{{{{oShop.name}}}}</span><span style="font-size:11px;color:#4B5563">{{{{oCountTxt}}}}</span></span><span style="font-size:14px;font-weight:900;color:{B}">{{{{oSub}}}}</span></div>
<div style="margin-top:10px;display:flex;flex-direction:column;gap:9px">{FOR('oItems','p',f'<div style="{CARD}border-radius:20px;padding:10px;display:flex;gap:10px"><span style="width:64px;height:64px;border-radius:11px;background:#E6EEFC;display:flex;align-items:center;justify-content:center;flex:none">' + pic('p',28) + '</span><span style="flex:1;min-width:0;display:flex;flex-direction:column;align-items:flex-start;gap:4px"><span style="font-size:14px;font-weight:900;line-height:1.1">{{p.name}}</span><span style="font-size:10.5px;font-weight:700;color:#4B5563">{{p.unit}}</span>' + IF('p.hasMods','<span style="display:flex;flex-wrap:wrap;gap:4px">' + FOR('p.mods','m','<span style="padding:3px 6px;border-radius:8px;background:#F1F3F6;font-size:10px;font-weight:700;color:#4B5563">{{m.name}}</span>') + '</span>') + IF('p.note','<span style="display:flex;align-items:center;gap:4px;font-size:10.5px;color:#4B5563">' + I('notes',13,B) + '{{p.note}}</span>') + f'<span style="font-size:14px;font-weight:900;color:{B}">' + '{{p.total}}</span></span><span style="align-self:flex-start;display:flex;flex-direction:column;align-items:center;background:#F1F3F6;border-radius:99px">' + BT('p.more','width:36px;height:34px;border:none;background:transparent;padding:0',I('add',18,B),'aria-label="Agregar uno: {{p.name}}"') + '<span style="font-size:12px;font-weight:900">{{p.qty}}</span>' + BT('p.less','width:36px;height:34px;border:none;background:transparent;padding:0',I('remove',18,B),'aria-label="Quitar uno: {{p.name}}"') + '</span></div>')}</div>
{IF('oHasSug','<p style="margin:18px 0 2px;font-size:18px;font-weight:900">Productos sugeridos</p><p style="margin:0 0 8px;font-size:12.5px;color:#4B5563">Puedes agregar algo más del mismo local.</p><div class="nosb" style="display:flex;gap:9px;overflow-x:auto;flex:none">' + FOR('oSug','p',BT('p.open',CARD+'width:154px;flex:none;padding:0;overflow:hidden;text-align:left;color:#111827;display:flex;flex-direction:column','<span style="height:96px;background:#E6EEFC;display:flex;align-items:center;justify-content:center;width:100%">' + pic('p',38) + '</span><span style="padding:9px 10px;display:flex;flex-direction:column;gap:4px;width:134px"><span style="font-size:13px;font-weight:800;'+ELL+'">{{p.name}}</span><span style="font-size:14px;font-weight:900">{{p.price}}</span></span>')) + '</div>')}
<div style="margin-top:14px">{BT('oToShop',LINE,I('restaurant_menu',19,B)+'Volver al local y agregar más')}</div>
<div style="margin-top:8px;{CARD}border-radius:16px;padding:12px;display:flex;font-size:14px"><span style="flex:1;font-weight:800">Subtotal</span><span style="font-weight:900;color:{B}">{{{{oSub}}}}</span></div></div>
<div style="{FOOT}">{IF('oMiss', '<span style="display:block;margin-bottom:8px;text-align:center;font-size:13px;font-weight:800;color:#B54708">{{oMissTx}}</span>')}{BT('oGoPay','{{oGoSt}}','Ir a pagar · {{oSub}}')}</div>""", 'true')}</div>''')

# ---- Último paso ----
def block(icon, title, body):
    return f'<div style="{CARD}padding:12px;display:flex;flex-direction:column;gap:9px;flex:none"><span style="display:flex;align-items:center;gap:7px;font-size:14px;font-weight:900">{I(icon,18,B)}{title}</span>{body}</div>'

def chips(l):
    return '<div class="nosb" style="display:flex;gap:6px;overflow-x:auto">' + FOR(l,'s',BT('s.pick','{{s.style}}','{{s.name}}','aria-pressed="{{s.on}}"'),4) + '</div>'

MINI = f'''<span style="position:relative;height:150px;border-radius:14px;overflow:hidden;background:#ECEEF1;display:block"><svg aria-hidden="true" width="316" height="150" viewBox="0 0 316 150" style="position:absolute;left:50%;top:0;margin-left:-158px;overflow:visible"><path d="M-40 40L360 14M-40 118L360 92M66 -10L92 160M206 -10L190 160M276 -10L292 160" stroke="#FFFFFF" stroke-width="9" fill="none"></path><path d="M66 111L86 110L75 33L200 24L195 60L250 56" stroke="{B}" stroke-width="4" fill="none" stroke-linejoin="round" stroke-linecap="round"></path></svg><span style="position:absolute;left:50%;top:98px;margin-left:-105px;width:26px;height:26px;border-radius:13px;background:{B};border:2px solid #FFFFFF;box-sizing:border-box;display:flex;align-items:center;justify-content:center">{I('storefront',14,'#FFFFFF')}</span><span style="position:absolute;left:50%;top:43px;margin-left:79px;width:26px;height:26px;border-radius:13px;background:#16A34A;border:2px solid #FFFFFF;box-sizing:border-box;display:flex;align-items:center;justify-content:center">{I('home',14,'#FFFFFF')}</span></span>'''
ACT = lambda h, icon, t: BT(h, CARD + 'flex:1;min-height:50px;border-radius:16px;display:flex;align-items:center;justify-content:center;gap:7px;font-size:13px;font-weight:800;color:#111827', I(icon,18,B) + t)
CHECK = IF('oIsCheck', f'''<div style="{PAGE}">{bar('ocBack','Último paso',BT('ocCity',SIM,'{{ocCityTxt}}'))}
<div class="nosb" style="flex:1;overflow-y:auto;padding:10px 14px 18px;display:flex;flex-direction:column;gap:8px">
{block('location_on','Entrega',MINI + f'<span style="display:flex;align-items:center;gap:7px">{I("home_work",17,B)}<span style="flex:1;min-width:0;display:flex;flex-direction:column"><span style="font-size:13px;font-weight:900">{{{{ocAddr.name}}}}</span><span style="font-size:11.5px;color:#4B5563">{{{{ocAddr.addr}}}}</span></span>' + BT('ocOpenAddr',f'border:none;background:transparent;min-height:44px;padding:0 6px;font-size:14px;font-weight:700;color:{B}','Cambiar') + '</span>')}
{block('door_front','Cómo entregar',chips('ocHow') + f'<input value="{{{{ocInstr}}}}" onChange="{{{{ocSetInstr}}}}" placeholder="Indicaciones al repartidor" aria-label="Indicaciones al repartidor" style="{FIELD}">')}
{block('storefront','Nota para el local',f'<input value="{{{{ocNote}}}}" onChange="{{{{ocSetNote}}}}" placeholder="Ej. no enviar cubiertos" aria-label="Nota para el local" style="{FIELD}">')}
{block('volunteer_activism','Propina',chips('ocTips'))}
{block('bolt','Express Plus',BT('ocPrio','border:none;background:transparent;padding:0;min-height:44px;display:flex;align-items:center;text-align:left;color:#111827','<span style="flex:1;display:flex;flex-direction:column"><span style="font-size:13px;font-weight:900">Entrega prioritaria</span><span style="font-size:11.5px;color:#4B5563">Prioriza la asignación.</span></span><span style="{{ocPrioTr}}"><span style="{{ocPrioKn}}"></span></span>','role="switch" aria-checked="{{ocPrioOn}}" aria-label="Entrega prioritaria"'))}
{block('local_offer','Cupón',f'<span style="display:flex;gap:7px"><input value="{{{{ocCode}}}}" onChange="{{{{ocSetCode}}}}" placeholder="Código promocional" aria-label="Código promocional" style="{FIELD}flex:1;width:auto;min-width:0">' + BT('ocApply',f'border:none;border-radius:14px;padding:0 16px;background:#E6EEFC;color:{B};font-size:14px;font-weight:800','Aplicar') + '</span>' + BT('ocCoupon',SIM+'align-self:flex-start;','Simular: cupón válido ›'))}
{block('payments','Método de pago','<div class="nosb" style="display:flex;gap:8px;overflow-x:auto">' + FOR('ocPays','s',BT('s.pick','{{s.style}}','<span class="mi" style="{{s.ico}}">{{s.icon}}</span><span style="font-size:13px;font-weight:900">{{s.name}}</span><span style="font-size:10.5px;color:#4B5563">{{s.sub}}</span>','aria-pressed="{{s.on}}"')) + '</div>')}
<div style="display:flex;gap:8px;flex:none">{ACT('ocBill','receipt_long','{{ocBillTxt}}')}{ACT('ocDon','favorite_border','{{ocDonTxt}}')}</div>
{block('receipt','Resumen',FOR('ocSum','r','<span style="{{r.style}}"><span style="flex:1">{{r.name}}</span><span style="{{r.val}}">{{r.amount}}</span></span>',4))}
</div><div style="{FOOT}">{BT('ocPlace',MAIN+'min-height:54px;border-radius:16px;','{{ocBtn}}')}</div></div>''')

SHEETS = IF('ocSheetAddr', f'''<div onClick="{{{{ocClose}}}}" style="{SCRIM}align-items:flex-end;z-index:9"><div role="dialog" aria-label="Selecciona la dirección de entrega" onClick="{{{{mkStop}}}}" style="width:100%;box-sizing:border-box;background:#FFFFFF;border-radius:26px 26px 0 0;padding:10px 12px 24px;display:flex;flex-direction:column"><span style="width:36px;height:4px;border-radius:2px;background:#D1D5DB;align-self:center;margin-bottom:12px"></span><span style="padding:0 8px 8px;font-size:17px;font-weight:900">¿Dónde quieres recibir?</span>
{FOR('ocAddrs','a',BT('a.pick','min-height:60px;border:none;border-radius:14px;background:transparent;padding:6px 10px;display:flex;align-items:center;gap:14px;text-align:left;color:#111827',f'<span class="mi" style="font-size:23px;color:{B}">' + '{{a.icon}}</span><span style="flex:1;display:flex;flex-direction:column;gap:2px"><span style="font-size:15px;font-weight:700">{{a.name}}</span><span style="font-size:13px;color:#4B5563">{{a.addr}}</span></span>' + IF('a.on',I('check_circle',22,B))))}
<span style="height:1px;background:#E5E7EB;margin:6px 8px"></span>{BT('ocNewAddr','min-height:56px;border:none;background:transparent;padding:6px 10px;display:flex;align-items:center;gap:14px;font-size:15px;font-weight:900;color:#111827',I('add_location_alt',23,B)+'Agregar nueva dirección')}{IF('ocZoneOn',BT('ocZoneGo','min-height:56px;border:none;border-top:1px solid #E5E7EB;background:transparent;padding:6px 10px;display:flex;align-items:center;gap:14px;text-align:left;color:#111827',I('public',23,B)+'<span style="flex:1;display:flex;flex-direction:column;gap:2px"><span style="font-size:15px;font-weight:700">{{ocZone}}</span><span style="font-size:13px;color:#4B5563">Ciudad de entrega</span></span><span style="font-size:14px;font-weight:800;color:'+B+'">Cambiar</span>'))}</div></div>''') + IF('ocSheetDon', f'''<div onClick="{{{{ocClose}}}}" style="{SCRIM}align-items:flex-end;z-index:9"><div role="dialog" aria-label="Donación" onClick="{{{{mkStop}}}}" style="width:100%;box-sizing:border-box;background:#FFFFFF;border-radius:26px 26px 0 0;padding:22px 16px 28px;display:flex;gap:8px;flex-wrap:wrap">{FOR('ocDons','s',BT('s.pick','{{s.style}}','{{s.name}}','aria-pressed="{{s.on}}"'))}</div></div>''')

def dialog(k, title, body, acts, z=10):
    return IF(k, f'<div style="{SCRIM}align-items:center;justify-content:center;padding:24px;z-index:{z}"><div role="dialog" aria-label="{title}" style="width:100%;box-sizing:border-box;background:#FFFFFF;border-radius:26px;padding:22px;display:flex;flex-direction:column;gap:12px"><span style="font-size:21px;font-weight:900">{title}</span>{body}<span style="display:flex;justify-content:flex-end;gap:8px;margin-top:4px">{acts}</span></div></div>')
TX = lambda h, t: BT(h, f'min-height:44px;border:none;background:transparent;padding:0 14px;font-size:14px;font-weight:700;color:{B}', t)
OK = lambda h, t: BT(h, f'min-height:44px;border:none;border-radius:22px;background:{B};color:#FFFFFF;padding:0 20px;font-size:14px;font-weight:800', t)
BILL = dialog('ocBillOpen','Datos de facturación',''.join(f'<input placeholder="{p}" aria-label="{p}" style="{FIELD}">' for p in ('Nombre / razón social','RUT / NIT','Correo','Dirección de facturación')), TX('ocBillNo','Cancelar') + OK('ocBillYes','Guardar'))

# ---- Paga con QR (Bolivia) ----
def steps3(n):
    return '<div style="display:flex;gap:6px">' + ''.join(f'<span style="flex:1;display:flex;flex-direction:column;gap:4px;align-items:center"><span style="width:100%;height:5px;border-radius:4px;background:{B if i < n else "#D1D5DB"}"></span><span style="font-size:11px;color:#4B5563;font-weight:{900 if i + 1 == n else 500}">{t}</span></span>' for i, t in enumerate(('Pedido','Pago','Seguimiento'))) + '</div>'

def qr():
    """Dibujo de un QR (no es un código real)."""
    def eye(x, y):
        return f'<rect x="{x}" y="{y}" width="7" height="7"></rect><rect x="{x+1}" y="{y+1}" width="5" height="5" fill="#FFFFFF"></rect><rect x="{x+2}" y="{y+2}" width="3" height="3"></rect>'
    dots = ''.join(f'<rect x="{x}" y="{y}" width="1" height="1"></rect>' for y in range(25) for x in range(25)
                   if not ((x < 8 and y < 8) or (x > 16 and y < 8) or (x < 8 and y > 16)) and (x * 7 + y * 13 + x * y * 3 + (x ^ y)) % 5 < 2)
    return f'<svg role="img" aria-label="Código QR de ejemplo" width="240" height="240" viewBox="-1 -1 27 27" fill="#111827" shape-rendering="crispEdges">{eye(0,0)}{eye(18,0)}{eye(0,18)}{dots}</svg>'

QRP = IF('oIsQr', f'''<div style="{PAGE};background:#FFFFFF">{bar('oqBack','Paga con QR')}<div class="nosb" style="flex:1;overflow-y:auto;padding:12px 16px 18px;display:flex;flex-direction:column">{steps3(2)}<span style="margin-top:10px;text-align:center;font-size:14px;color:#4B5563">Tu pedido aún no se envía al local</span><span style="align-self:center;margin-top:12px;padding:8px;border:1px solid #E5E7EB;border-radius:14px;display:flex">{qr()}</span><span style="margin-top:12px;text-align:center;font-size:26px;font-weight:900">{{{{oqTotal}}}}</span><span style="text-align:center;font-size:14px;font-weight:700;color:#4B5563">Vence en 09:42</span>
<span style="margin:14px 0 0;display:flex;align-items:center;justify-content:center;gap:10px;font-size:13px;line-height:1.35;color:#4B5563"><span class="hspin" style="flex:none"></span>Esperando tu pago… Lo detectamos solo, no cierres esta pantalla.</span>{IF('oqInfo','<span style="margin-top:8px;text-align:center;font-size:13px;color:#4B5563">Todavía no recibimos tu pago.</span>')}
<span style="margin-top:16px;display:flex;flex-direction:column;gap:8px">{BT('oqCheck',MAIN,'Ya pagué')}{BT('oqAsk',LINE,'Cancelar')}</span><span style="margin-top:12px;display:flex;gap:8px;justify-content:center">{BT('oqPaid',SIM,'Simular: pago recibido ›')}{BT('oqExp',SIM,'Simular: el QR venció ›')}</span></div></div>''') + dialog('oqAsking','¿Cancelar el pago?','<span style="font-size:14px;line-height:1.4;color:#4B5563">No enviaremos tu pedido al local. No pagues con este QR.</span>',TX('oqNo','Volver')+OK('oqYes','Cancelar pago'))
PAID = lambda shop, total, by, see: f'''<div style="{PAGE};background:#FFFFFF;padding:24px;box-sizing:border-box">{steps3(3)}<span style="flex:1"></span><span style="align-self:center;width:88px;height:88px;border-radius:44px;background:#16A34A;display:flex;align-items:center;justify-content:center">{I('check',56,'#FFFFFF')}</span><span style="margin-top:20px;text-align:center;font-size:26px;font-weight:900">¡Pago recibido!</span><span style="margin-top:10px;text-align:center;font-size:15px;line-height:1.4;color:#4B5563">Tu pedido ya se envió a {{{{{shop}}}}}. Te avisamos cuando lo empiecen a preparar.</span><span style="margin-top:18px;padding:14px;border-radius:14px;background:#F1F3F6;display:flex;font-size:14px"><span style="flex:1">Pagado con {by}</span><span style="font-weight:900">{{{{{total}}}}}</span></span><span style="flex:1"></span>{BT(see,MAIN,'Ver mi pedido')}</div>'''
QROK = IF('oIsQrOk', PAID('oShop.name', 'oqTotal', 'QR Veripagos', 'oqSee'))
# ---- Paga con Mercado Pago (Chile): lib/market_mp_payment_page.dart ----
MPP = IF('oIsMp', f'''<div style="{PAGE};background:#FFFFFF">{bar('ompSee','Paga con Mercado Pago')}<div class="nosb" style="flex:1;overflow-y:auto;padding:16px;display:flex;flex-direction:column">{steps3(2)}<span style="margin-top:36px;align-self:center;display:flex">{I('credit_card',64,B)}</span><span style="margin-top:16px;text-align:center;font-size:26px;font-weight:900">{{{{otTotal}}}}</span>
{IF('ompWait','<span role="status" style="margin-top:14px;display:flex;align-items:center;justify-content:center;gap:10px;font-size:14px;line-height:1.35;color:#4B5563"><span class="hspin" style="flex:none"></span>Esperando tu pago… Lo confirmamos solo.</span>')}{IF('ompErr','<span role="alert" style="margin-top:14px;text-align:center;font-size:14px;line-height:1.35;color:#D92D20">No pudimos abrir Mercado Pago. Inténtalo de nuevo.</span>')}
<span style="margin-top:28px;display:flex;flex-direction:column;gap:8px">{BT('ompOpen',MAIN,'Abrir Mercado Pago')}{BT('ompSee',LINE,'Ver mi pedido')}</span><span style="margin-top:12px;display:flex;flex-wrap:wrap;gap:8px;justify-content:center">{BT('ompPaid',SIM,'Simular: pago confirmado ›')}{IF('ompWait',BT('ompFail',SIM,'Simular: no abrió ›'))}</span></div></div>''')
# La ventana es de Mercado Pago: aquí solo se marca su lugar, no se dibuja su contenido.
MPT = IF('oIsMpTab', f'''<div style="{PAGE};background:#FFFFFF"><div style="height:56px;flex:none;border-bottom:1px solid #E5E7EB;display:flex;align-items:center;gap:6px;padding:0 10px 0 6px">{BT('ompClose','width:44px;height:44px;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:center',I('close',24),'aria-label="Cerrar Mercado Pago"')}<span style="flex:1;min-width:0;display:flex;flex-direction:column"><span style="font-size:15px;font-weight:700">Mercado Pago</span><span style="font-size:12px;color:#4B5563">mercadopago.cl</span></span></div><div style="flex:1;padding:24px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:12px;text-align:center"><span style="font-size:20px;font-weight:900">Página de Mercado Pago</span><span style="font-size:14px;line-height:1.45;color:#4B5563">Se abre encima de Express y su contenido es de Mercado Pago. Al confirmarse el pago, se cierra sola.</span><span style="margin-top:8px;display:flex">{BT('ompPaid',SIM,'Simular: pago aprobado ›')}</span></div></div>''')
MPOK = IF('oIsMpOk', PAID('ot.shop', 'otTotal', 'Mercado Pago', 'ompSee'))
QRNO = IF('oIsQrNo', f'''<div style="{PAGE};background:#FFFFFF">{bar('oqRetry','{{oqNoTitle}}')}<div style="flex:1;padding:24px;display:flex;flex-direction:column;box-sizing:border-box"><span style="flex:1"></span><span class="mi" style="align-self:center;font-size:72px;color:#D92D20">{{{{oqNoIcon}}}}</span><span style="margin-top:18px;text-align:center;font-size:24px;font-weight:900">{{{{oqNoTitle}}}}</span><span style="margin-top:10px;text-align:center;font-size:15px;line-height:1.4;color:#4B5563">No recibimos el pago, así que no enviamos tu pedido al local. No se te cobró nada.</span><span style="flex:1"></span>{BT('oqRetry',MAIN,'Volver a intentar')}<span style="height:8px"></span>{BT('oqRetry',LINE,'Cambiar forma de pago')}</div></div>''')

# ---- Seguimiento ----
BUB = lambda x, y, icon, c, s=42, x_="": f'<span aria-hidden="true" {x_} style="position:absolute;left:{x}px;top:{y}px;width:{s}px;height:{s}px;border-radius:{s//2}px;box-sizing:border-box;background:{c};border:2px solid #FFFFFF;box-shadow:0 0 7px rgba(0,0,0,0.25);display:flex;align-items:center;justify-content:center">{I(icon,22,"#FFFFFF")}</span>'
STRIP = '<div data-etapas="1" style="display:flex;margin-top:12px">' + FOR('otStages','s','<span style="flex:1;min-width:0;display:flex;flex-direction:column;align-items:center;gap:6px"><span style="display:flex;align-items:center;width:100%"><span style="{{s.l}}"></span><span style="{{s.dot}}">' + IF('s.done',I('check',14,'#FFFFFF')) + IF('s.now','<span style="width:8px;height:8px;border-radius:4px;background:#FFFFFF"></span>') + '</span><span style="{{s.r}}"></span></span><span style="{{s.txt}}">{{s.name}}</span></span>',5) + '</div>'
HEADC = '<div style="display:flex;align-items:center;gap:12px"><span style="width:50px;height:50px;border-radius:25px;background:#E6EEFC;display:flex;align-items:center;justify-content:center;flex:none">' + f'<span class="mi" style="font-size:26px;color:{B}">' + '{{otIcon}}</span></span><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:16px;font-weight:900;line-height:1.15">{{otTitle}}</span><span style="font-size:12.5px;font-weight:600;color:#4B5563;' + ELL + '">{{otSub}}</span></span></div>'
OTACT = lambda h, ic, t, bg, c: BT(h, 'height:46px;border:none;border-radius:14px;background:' + bg + ';color:' + c + ';padding:0;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:2px', f'<span class="mio" style="font-size:19px">{ic}</span><span style="font-size:10.5px;font-weight:800">{t}</span>', f'aria-label="{t}"')
# «Llamar» solo desde «Pedido en camino»: antes, chat.
ACTS = IF('otDrv', '<div style="display:grid;grid-template-columns:repeat({{otCols}},minmax(0,1fr));gap:7px;margin-top:10px">' + OTACT('hNoop','chat_bubble_outline','Chat','#F1F3F6','#111827') + IF('otCall', OTACT('hNoop','phone','Llamar','#F1F3F6','#111827')) + OTACT('hNoop','storefront','Chat local','#F1F3F6','#111827') + OTACT('otCode','pin','Código','#E6EEFC',B) + '</div>')
ROW = lambda n, k: f'<span style="display:flex;padding:3px 0;font-size:13px"><span style="flex:1;color:#4B5563">{n}</span><span style="font-weight:700">{{{{{k}}}}}</span></span>'
INFO = f'''<div style="margin-top:10px;{CARD}padding:4px 13px;flex:none"><span style="display:flex;align-items:center;gap:14px;padding:10px 0">{I('storefront',23,B)}<span style="display:flex;flex-direction:column;gap:2px"><span style="font-size:14px;font-weight:900">{{{{ot.shop}}}}</span><span style="font-size:11.5px;color:#4B5563">{{{{ot.shopAddr}}}}</span></span></span><span style="display:block;height:1px;background:#E5E7EB"></span><span style="display:flex;align-items:center;gap:14px;padding:10px 0">{I('location_on',23,B)}<span style="display:flex;flex-direction:column;gap:2px"><span style="font-size:14px">Dirección de entrega</span><span style="font-size:12.5px;color:#4B5563">{{{{ot.addr}}}}</span></span></span></div>
<div style="margin-top:10px;{CARD}padding:13px;flex:none;display:flex;flex-direction:column;gap:8px"><span style="font-size:14px;font-weight:900">Tu pedido</span>{FOR('otLines','l',f'<span style="display:flex;gap:7px;font-size:13.5px"><span style="font-weight:900;color:{B}">' + '{{l.q}}×</span><span style="flex:1;font-weight:700">{{l.name}}</span><span style="font-weight:800">{{l.total}}</span></span>')}</div>
<div style="margin-top:10px;{CARD}padding:13px;flex:none">{ROW('Pago','otPay')}{ROW('Estado de pago','otPs')}<span style="display:block;height:1px;background:#E5E7EB;margin:7px 0"></span><span style="display:flex;font-size:14px"><span style="flex:1;color:#4B5563">Total</span><span style="font-weight:900;color:{B}">{{{{otTotal}}}}</span></span></div>'''
TOT = '<span style="display:flex;align-items:center"><span style="flex:1;font-size:14px;font-weight:700;color:#4B5563">Total a transferir</span><span style="font-size:18px;font-weight:900">{{otTotal}}</span></span>'
PAYC = f'margin-top:10px;{CARD}padding:14px;display:flex;flex-direction:column;gap:8px'
PAYS = (IF('otT1', f'<div style="{PAYC}"><span style="padding:11px;border-radius:12px;background:#E6EEFC;color:#0B3E91;font-size:13px;font-weight:800">Todavía no transfieras</span><span style="font-size:14px;line-height:1.3">{{{{ot.shop}}}} revisa tu pedido y te enviará su cuenta aquí mismo.</span>{TOT}</div>')
 + IF('otT2', f'<div style="{PAYC}"><span style="font-size:16px;font-weight:900">Transfiere y sube tu comprobante</span>' + IF('otRej','<span style="padding:11px;border-radius:12px;background:#FEF2F2;color:#D92D20;font-size:13px;font-weight:800">Tu comprobante no fue aprobado. Revisa el monto y sube otro comprobante.</span>') + f'<span style="padding:12px;border-radius:14px;background:#F1F3F6;display:flex;flex-direction:column;gap:7px"><span style="display:flex;align-items:center;gap:8px;font-size:14px;font-weight:900">{I("account_balance",19)}Datos para transferir</span><span style="font-size:12.5px;line-height:1.45;white-space:pre-line">Banco: Banco Estado\nTipo de cuenta: Cuenta vista\nN.º de cuenta: 000123456\nTitular: {{{{ot.shop}}}}</span><span style="display:flex;gap:8px">{BT("otCopy",f"min-height:44px;border:none;border-radius:22px;background:{B};color:#FFFFFF;padding:0 14px;font-size:12.5px;font-weight:800;display:flex;align-items:center;gap:6px",I("content_copy",16,"#FFFFFF")+"Copiar")}{BT("otCopyN",f"min-height:44px;border:1px solid #D1D5DB;border-radius:22px;background:#FFFFFF;color:{B};padding:0 12px;font-size:12.5px;font-weight:800;display:flex;align-items:center;gap:6px",I("numbers",16,B)+"Copiar N.º de cuenta")}</span></span>{TOT}{BT("otUpload",MAIN,I("photo_camera",20,"#FFFFFF")+"Subir foto del comprobante")}</div>')
 + IF('otT3', f'<div style="{PAYC}"><span style="font-size:16px;font-weight:900">Verificando tu pago</span><span style="font-size:14px;color:#4B5563">El restaurante revisa tu comprobante</span><span style="align-self:center;width:110px;height:110px;border-radius:14px;background:#F1F3F6;display:flex;align-items:center;justify-content:center">{I("receipt_long",44,"#6B7280")}</span><span style="font-size:13.5px;font-weight:800">Enviado ✓ · Te avisamos cuando lo aprueben.</span></div>')
 + IF('otMp', f'<div style="{PAYC}">{BT("otMpPay",MAIN,I("credit_card",20,"#FFFFFF")+"Pagar con Mercado Pago")}<span style="text-align:center;font-size:13px;color:#4B5563">¿Ya pagaste? Se confirma solo en unos segundos.</span></div>'))
TBAR = bar('otBack','Seguimiento del pedido',BT('hNoop','width:44px;height:44px;border:none;background:transparent;padding:0',I('refresh',24),'aria-label="Actualizar"'))
MBTN = lambda h, ic, l: BT(h,'width:44px;height:44px;border:none;border-radius:14px;background:#FFFFFF;box-shadow:0 2px 8px rgba(0,0,0,0.2);padding:0;display:flex;align-items:center;justify-content:center',ic,f'aria-label="{l}"')
TRACK = (IF('otLive', f'''<div data-seg="1" style="position:absolute;inset:0;font-family:Roboto,sans-serif;color:#111827;z-index:2;display:flex;flex-direction:column">{TBAR}<div style="position:relative;flex:1;min-height:0">
<svg aria-hidden="true" width="370" height="420" viewBox="0 0 370 420" style="position:absolute;left:0;top:0"><path data-ruta="1" d="{{{{otPath}}}}" fill="none" stroke="{B}" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"></path></svg>{BUB(69,199,'storefront',B)}{BUB(259,69,'home','#16A34A',x_='data-casa="1"')}{IF('otDrv','<span data-moto="1" style="{{otMoto}}">' + BUB(0,0,'two_wheeler','#F79009',46) + '</span>')}
<span style="position:absolute;right:12px;top:12px;display:flex;flex-direction:column;gap:8px">{MBTN('otFull','<span class="mi" style="font-size:22px;color:#111827">{{otFullIc}}</span>','Mapa a pantalla completa')}{MBTN('hNoop',I('my_location',22),'Centrar ruta')}</span>
<span style="position:absolute;left:12px;top:12px;display:flex;flex-direction:column;align-items:flex-start;gap:8px">{BT('otNext',SIM,'Simular siguiente paso ›')}{IF('otCanNo',BT('otNo',SIM,'Simular: el local cancela ›'))}{IF('otT3',BT('otReject',SIM,'Simular: comprobante rechazado ›'))}</span>
{IF('otPanel', f"""<div class="nosb" style="position:absolute;left:0;right:0;bottom:0;max-height:92%;overflow-y:auto;padding:0 12px 14px;box-sizing:border-box"><div onPointerDown="{{{{sheetDown}}}}" onPointerUp="{{{{sheetUp}}}}" style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:24px;padding:14px;box-shadow:0 8px 24px rgba(0,0,0,0.18);touch-action:none;user-select:none;-webkit-user-select:none"><div role="button" tabindex="0" aria-expanded="{{{{tripOpenAria}}}}" data-hint="1" aria-label="{{{{tripToggleLabel}}}}" onClick="{{{{tripToggleTap}}}}" style="height:34px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:3px;cursor:pointer"><span style="width:38px;height:4px;border-radius:9px;background:#E5E7EB"></span><span style="display:flex;align-items:center;gap:3px;color:#4B5563;font-size:11px;font-weight:600"><span class="mi" style="font-size:15px">{{{{sheetHintIcon}}}}</span>{{{{sheetHint}}}}</span></div>{HEADC}{ACTS}{STRIP}
{IF('tripOpen', '<div onPointerDown="{{mkStop}}" class="nosb" style="max-height:340px;overflow-y:auto;touch-action:pan-y">' + IF('otText','<p style="margin:12px 0 0;font-size:12px;font-weight:600;color:#4B5563">{{otText}}</p>') + IF('otDrv', '<div style="margin-top:12px;padding:12px;border-radius:18px;background:#F1F3F6;border:1px solid #E5E7EB;display:flex;flex-direction:column;gap:2px"><span style="font-size:16px;font-weight:900">Carlos Rojas</span><span style="font-size:11px;color:#4B5563">★ 4.9 · 320 entregas · Honda CB 125 · ABCD-12</span></div>') + INFO + '</div>')}</div>{PAYS}{IF('otCanCancel', BT('otAskCancel','margin-top:10px;width:100%;min-height:48px;border:1.2px solid #D92D20;border-radius:24px;background:#FFFFFF;color:#D92D20;font-size:14px;font-weight:800','Cancelar pedido'))}</div>""", 'true')}</div></div>''')
 + IF('otEnd', f'''<div data-seg="1" style="{PAGE}">{TBAR}<div class="nosb" style="flex:1;overflow-y:auto;padding:10px 14px 22px;display:flex;flex-direction:column"><div style="{CARD}border-radius:24px;padding:14px;flex:none">{HEADC}{STRIP}<p style="margin:12px 0 0;font-size:12px;font-weight:600;color:#4B5563">{{{{otText}}}}</p></div>{IF('otPhoto', f'<div style="margin-top:10px;{CARD}padding:12px;display:flex;flex-direction:column;gap:8px;flex:none"><span style="font-size:14px;font-weight:800">Foto de la entrega · 11:36</span><div role="img" aria-label="Foto de la entrega (ejemplo)" style="height:120px;border-radius:12px;background:#E5E7EB;display:flex;align-items:center;justify-content:center">{I("photo_camera",40,"#6B7280")}</div></div>')}{IF('otCanRate', f'<div style="margin-top:10px;flex:none">{BT("orOpen",MAIN,I("star",20,"#FFFFFF")+"Calificar pedido")}</div>')}{INFO}</div></div>'''))
CODE = dialog('otCodeOpen','Código de entrega','<span style="text-align:center;font-size:14px;line-height:1.4;color:#4B5563">Entrégalo únicamente al repartidor cuando recibas el pedido.</span><span style="text-align:center;font-size:34px;font-weight:900;letter-spacing:6px">4826</span>',OK('otCodeNo','Listo'))
RATE = dialog('orIs','Califica tu pedido',f'<label style="font-size:12px;font-weight:700;color:#4B5563;display:flex;flex-direction:column;gap:5px">¿Qué quieres calificar?<select onChange="{{{{orWhat}}}}" style="{FIELD}font-family:inherit"><option value="">El comercio en general</option>{FOR("otLines","l","<option>{{l.name}}</option>")}</select></label><span style="display:flex;justify-content:center">' + FOR('orStars','s',BT('s.pick','width:44px;height:44px;border:none;background:transparent;padding:0','<span class="mi" style="font-size:32px;color:#F59E0B">{{s.icon}}</span>','aria-label="{{s.name}}"'),5) + f'</span><textarea rows="3" placeholder="{{{{orHint}}}}" aria-label="{{{{orHint}}}}" style="{FIELD}height:84px;padding:12px;resize:none;font-family:inherit"></textarea>',TX('orNo','Cancelar')+OK('orYes','Enviar'))
OCX = dialog('otCxIs','¿Cancelar pedido?','<span style="font-size:14px;line-height:1.4;color:#4B5563">El local todavía no lo aceptó.</span>',TX('otCxNo','Volver') + OK('otCxYes','Cancelar pedido'))
TOAST = IF('oToast','<div role="status" style="{{oToastSt}}">{{oToast}}</div>')

HTML = '\n'.join((SHOP_R, SHOP_M, CART, CHECK, QRP, QROK, QRNO, MPP, MPT, MPOK, TRACK, PROD, SHEETS, BILL, CODE, RATE, OCX, TOAST))

STEPS = [('market','Restaurante 1. Portada'),('r_shop','Restaurante 2. Menú del local'),('r_prod','Restaurante 3. Producto'),('market2','Súper 1. Portada'),('s_shop','Súper 2. Tienda'),('s_cat','Súper 3. Categoría'),
 ('o_cart','Pedido 1. Carrito'),('o_check','Pedido 2. Último paso y pago'),('o_qr','Pedido 2b. Paga con QR (Trinidad)'),('o_trans','Pedido 2c. Pago por transferencia'),('o_mp','Pedido 2d. Paga con Mercado Pago (Chile)'),('o_wait','Pedido 3. Esperando al local'),('o_prep','Pedido 4. Preparando'),('o_find','Pedido 5. Buscando repartidor'),('o_drv','Pedido 6. Repartidor camino al local'),('o_way','Pedido 7. Pedido en camino'),('o_done','Pedido 8. Entregado y calificar')]

JS = r'''
    // ---- Pedidos de Restaurante y Súper (datos de ejemplo) ----
    const oTr = !!st.oTr;
    const oFmt = (n, tr) => tr ? 'Bs ' + n : money(n);
    const om = (n) => oFmt(n, oTr);
    const cp = (n) => oTr ? Math.round(n / 140) : n;
    // local: [descripción, dirección, compra mínima, envío que se cobra]
    const OSH = {
      'Sabores del Puerto': ['Comida casera chilena', 'Bolívar 520, Iquique', 4000, 1500],
      'Pizzería Don Luis': ['Pizzas y pastas', 'Vivar 830, Iquique', 5000, 1500],
      'Pollos El Norte': ['Pollo y hamburguesas', 'Thompson 1120, Iquique', 4000, 1500],
      'Súper Central': ['Supermercado', 'Tarapacá 900, Iquique', 5000, 2000],
      'Sushi Cavancha': ['Rolls y sashimi', 'Av. Arturo Prat 1890, Iquique', 6000, 2000],
      'Dulce Norte': ['Tortas y postres', 'Baquedano 740, Iquique', 3000, 1000],
      'Frutería La Vega': ['Frutas y verduras', 'Barros Arana 610, Iquique', 3000, 1500],
      'Minimarket Prat': ['Minimarket', 'Plaza Prat 25, Iquique', 2000, 1000],
    };
    const OGR = [
      { id: 'f', name: 'Elige tu plato de fondo', min: 1, max: 1, opts: [['f1', 'Pollo asado', 0], ['f2', 'Cazuela', 0], ['f3', 'Lasaña', 1000]] },
      { id: 'a', name: 'Agregados', min: 0, max: 2, opts: [['a1', 'Papas fritas', 1500], ['a2', 'Palta', 1000]] },
    ];
    // producto: [id, local, sección, nombre, precio, oferta, descripción]
    const OP = [
      ['alm', 'Sabores del Puerto', 'Almuerzos', 'Almuerzo del día', 5900, 4900, 'Plato de fondo, ensalada y pan'],
      ['pol', 'Sabores del Puerto', 'Almuerzos', 'Pollo asado con arroz', 5500, 0, 'Un cuarto de pollo con arroz'],
      ['caz', 'Sabores del Puerto', 'Almuerzos', 'Cazuela de pollo', 3800, 0, 'Con papa, choclo y zapallo'],
      ['emp', 'Sabores del Puerto', 'Para compartir', 'Empanadas de queso (3 un.)', 3400, 0, 'Fritas, recién hechas'],
      ['jug', 'Sabores del Puerto', 'Bebidas y postres', 'Jugo natural', 1500, 0, 'Vaso de 400 ml'],
      ['lea', 'Sabores del Puerto', 'Bebidas y postres', 'Leche asada', 2300, 0, 'Porción individual'],
      ['pfa', 'Pizzería Don Luis', 'Pizzas', 'Pizza familiar', 9900, 0, 'Masa tradicional, 8 trozos'],
      ['pme', 'Pizzería Don Luis', 'Pizzas', 'Pizza mediana', 7400, 0, 'Masa tradicional, 6 trozos'],
      ['las', 'Pizzería Don Luis', 'Pastas', 'Lasaña de carne', 6700, 0, 'Porción individual'],
      ['ham', 'Pollos El Norte', 'Combos', 'Hamburguesa con papas', 4500, 0, 'Con queso y papas fritas'],
      ['ppa', 'Pollos El Norte', 'Combos', 'Pollo con papas', 6900, 0, 'Medio pollo con papas fritas'],
      ['pap', 'Pollos El Norte', 'Agregados', 'Papas fritas', 2500, 0, 'Porción mediana'],
      ['leche', 'Súper Central', 'Lácteos', 'Leche entera 1 L', 1190, 990, ''],
      ['yogur', 'Súper Central', 'Lácteos', 'Yogur 4 unidades', 1800, 0, ''],
      ['queso', 'Súper Central', 'Lácteos', 'Queso laminado 250 g', 2900, 0, ''],
      ['mante', 'Súper Central', 'Lácteos', 'Mantequilla 250 g', 1900, 0, ''],
      ['platano', 'Súper Central', 'Frutas y verduras', 'Plátanos 1 kg', 1390, 0, ''],
      ['tomate', 'Súper Central', 'Frutas y verduras', 'Tomates 1 kg', 1500, 0, ''],
      ['palta', 'Súper Central', 'Frutas y verduras', 'Paltas 1 kg', 3900, 0, ''],
      ['papa', 'Súper Central', 'Frutas y verduras', 'Papas 2 kg', 2200, 0, ''],
      ['arroz', 'Súper Central', 'Abarrotes', 'Arroz 1 kg', 1500, 0, ''],
      ['fideo', 'Súper Central', 'Abarrotes', 'Fideos 400 g', 1000, 0, ''],
      ['aceite', 'Súper Central', 'Abarrotes', 'Aceite 900 ml', 2700, 2300, ''],
      ['cafe', 'Súper Central', 'Abarrotes', 'Café 170 g', 4600, 0, ''],
      ['bebida', 'Súper Central', 'Bebidas', 'Bebida cola 1,5 L', 1900, 0, ''],
      ['agua', 'Súper Central', 'Bebidas', 'Agua mineral 1,6 L', 900, 0, ''],
      ['jugo', 'Súper Central', 'Bebidas', 'Jugo de naranja 1 L', 1300, 0, ''],
      ['carne', 'Súper Central', 'Carnes', 'Carne para asado 1 kg', 8900, 0, ''],
      ['limp', 'Súper Central', 'Limpieza', 'Limpiador 900 ml', 2490, 1990, ''],
      ['ens', 'Frutería La Vega', 'Frutas y verduras', 'Mix de ensalada 500 g', 2500, 1900, ''],
      ['pan', 'Minimarket Prat', 'Panadería', 'Pan integral 500 g', 2100, 0, ''],
      ['sus', 'Sushi Cavancha', 'Rolls', 'Roll de salmón 8 piezas', 7900, 6300, 'Salmón, palta y queso crema'],
      ['tor', 'Dulce Norte', 'Tortas', 'Torta de chocolate', 3200, 2700, 'Trozo individual'],
      ['tna', 'Dulce Norte', 'Tortas', 'Torta de naranja', 3000, 0, 'Trozo individual'],
    ].map((a) => ({ id: a[0], shop: a[1], sec: a[2], name: a[3], full: a[4], now: a[5] || a[4], offer: !!a[5], desc: a[6], groups: a[0] === 'alm' ? OGR : [], sup: MKM.find((m) => m[1] === a[1])[0] === 'markets', food: MKM.find((m) => m[1] === a[1])[0] !== 'markets' }));
    const oP = (id) => OP.find((p) => p.id === id);
    const oOpts = OGR.reduce((l, g) => l.concat(g.opts), []);
    const oUnit = (it) => cp(oP(it.id).now) + (it.mods || []).reduce((n, m) => n + cp(oOpts.find((x) => x[0] === m)[2]), 0);
    const oCart = st.oCart || [];
    const oSum = (l) => l.reduce((n, it) => n + oUnit(it) * it.q, 0);
    const oKey = (it) => it.id + '|' + [...(it.mods || [])].sort().join() + '|' + (it.note || '');
    const oCount = oCart.reduce((n, it) => n + it.q, 0);
    const oShopN = st.oShop || 'Sabores del Puerto';
    const oToast = (t) => { clearTimeout(this.ot); this.ot = setTimeout(() => this.setState({ oToast: '' }), 2200); return { oToast: t }; };
    // Como en la app: el carrito es de un solo local; al agregar de otro local se vacía.
    const oPlus = (it) => { const c = oCart.length && oP(oCart[0].id).shop !== oP(it.id).shop ? [] : oCart; const i = c.findIndex((x) => oKey(x) === oKey(it)); return i < 0 ? [...c, it] : c.map((x, n) => n === i ? { ...x, q: x.q + it.q } : x); };
    const oLess = (i) => oCart.map((x, n) => n === i ? { ...x, q: x.q - 1 } : x).filter((x) => x.q > 0);
    const oOpenP = (id) => () => set({ oPr: id, opN: 1, opM: [], opNo: '', oToast: '' });
    const oView = (p) => { const i = oCart.map((x) => x.id).lastIndexOf(p.id), q = oCart.filter((x) => x.id === p.id).reduce((n, x) => n + x.q, 0); return { ...p, price: om(cp(p.now)), old: p.offer ? om(cp(p.full)) : '', off: p.offer ? '-' + Math.round((1 - p.now / p.full) * 100) + '%' : '', rating: '4.8', open: oOpenP(p.id), qty: q, none: !q, some: !!q,
      priceSt: 'font-size: 15px; font-weight: 900; color: ' + (p.offer ? '#D92D20' : '#111827'),
      add: () => p.groups.length ? oOpenP(p.id)() : set({ oCart: oPlus({ id: p.id, q: 1, mods: [], note: '' }) }), sub: () => set({ oCart: oLess(i) }) }; };
    const oChip = (on) => 'flex: none; min-height: 40px; padding: 0 13px; border-radius: 10px; font-family: inherit; font-size: 13px; font-weight: 700; cursor: pointer; white-space: nowrap; border: 1px solid ' + (on ? '#A9C2F0' : '#D1D5DB') + '; background: ' + (on ? '#E6EEFC' : '#FFFFFF') + '; color: ' + (on ? '#0B57D0' : '#111827');
    const oScr = st.screen, oM = MKM.find((m) => m[1] === oShopN), oD = OSH[oShopN], oSup = oM[0] === 'markets';
    const oMin = cp(oD[2]);
    const MAINST = (off) => 'width:100%;min-height:50px;border:none;border-radius:25px;font-size:15px;font-weight:800;color:#FFFFFF;background:' + (off ? '#9CA3AF' : '#0B57D0');
    const oAll = OP.filter((p) => p.shop === oShopN), oSecN = [...new Set(oAll.map((p) => p.sec))], oFee = cp(oD[3]);
    const oGo = (name) => ({ screen: 'shop', oShop: name, oTab: 0, oSec: '', oVw: '', oQ: '', oPr: '', oFrom: '' });
    const oQn = (st.oQ || '').trim().toLowerCase(), oVw = st.oVw || '';
    const oOff = oAll.filter((p) => p.offer), oBest = ['leche', 'palta', 'cafe', 'bebida', 'arroz'].map(oP);
    const oBy = (k) => k === 'Ofertas del día' ? oOff : k === 'Los más vendidos' ? oBest : oAll.filter((p) => p.sec === k);
    const oLs = oQn ? oAll.filter((p) => p.name.toLowerCase().includes(oQn)) : oVw ? oBy(oVw) : [];
    const op = st.oPr ? oP(st.oPr) : null, opM = st.opM || [], opN = st.opN || 1;
    const opU = op ? oUnit({ id: op.id, mods: opM }) : 0;
    Object.assign(v, {
      oCount, oHasCart: oCount > 0, oNoCart: !oCount, oSub: om(oSum(oCart)), oCountTxt: oCount + (oCount === 1 ? ' producto' : ' productos'), oToast: st.oToast || '', oMkPad: 'padding: 12px 16px ' + (oCount ? 180 : 112) + 'px',
      oToastSt: 'position: absolute; left: 14px; right: 14px; bottom: ' + (oScr === 'market' && !op ? 164 : 92) + 'px; padding: 13px 16px; border-radius: 14px; background: #111827; color: #FFFFFF; font-family: Roboto, sans-serif; font-size: 14px; z-index: 12',
      oShop: { name: oShopN, ini: oShopN[0], desc: oD[0], rating: oM[2], eta: oM[3].join('-') + ' min', fee: om(oFee), plus: oM[6], food: !oSup, sup: oSup }, oCity: oTr ? 'Trinidad' : 'Iquique',
      oIsMenu: oScr === 'shop' && !oSup, oIsStore: oScr === 'shop' && oSup, oIsCart: oScr === 'cart', oIsCheck: oScr === 'checkout', oIsQr: oScr === 'oqr', oIsQrOk: oScr === 'oqrok', oIsQrNo: oScr === 'oqrno', oIsMp: oScr === 'omp', oIsMpTab: oScr === 'omptab', oIsMpOk: oScr === 'ompok',
      oShopBack: () => set(oQn || oVw ? { oQ: '', oVw: '' } : { screen: 'market', mkSvc: oM[0] }), oGoCart: () => oCount ? set({ screen: 'cart', oShop: oP(oCart[0].id).shop, oFrom: oScr, oToast: '' }) : null,
      oTabs: ['Menú', 'Opiniones', 'Información'].map((name, n) => { const on = (st.oTab || 0) === n; return { name, on: on ? 'true' : 'false', pick: () => set({ oTab: n }), style: 'min-height: 46px; padding: 0 14px; border: none; border-bottom: 3px solid ' + (on ? '#0B57D0' : 'transparent') + '; background: transparent; font-family: inherit; font-size: 14px; font-weight: 700; cursor: pointer; color: ' + (on ? '#0B57D0' : '#4B5563') }; }),
      oTab0: !st.oTab, oTab1: st.oTab === 1, oTab2: st.oTab === 2,
      oSecs: ['', ...oSecN].map((k) => { const on = (st.oSec || '') === k; return { name: k || 'Todo', on: on ? 'true' : 'false', style: oChip(on), pick: () => set({ oSec: k }) }; }),
      oMenu: oSecN.filter((k) => !st.oSec || k === st.oSec).map((k) => ({ name: k, items: oAll.filter((p) => p.sec === k).map(oView) })),
      oRevs: [[5, '18/12/2026', 'Muy buena presentación y entrega rápida.'], [4, '12/12/2026', 'Producto recibido correctamente.']].map((r) => ({ stars: Array(r[0]).fill(0), date: r[1], text: r[2] })),
      oInfo: [['location_on', 'Dirección', oD[1]], ['schedule', 'Horario', 'Lun–Dom 10:00–22:00'], ['shopping_bag', 'Pedido mínimo', om(cp(oD[2]))]].map((r, n) => ({ icon: r[0], name: r[1], text: r[2], style: 'display: flex; align-items: center; gap: 16px; padding: 13px 16px; border-top: ' + (n ? '1px solid #E5E7EB' : 'none') })),
      oQ: st.oQ || '', oType: (e) => set({ oQ: e.target.value }), oHomeView: !oQn && !oVw, oCatView: !oQn && !!oVw, oListView: !!oQn || !!oVw,
      oFacts: [['schedule', 'Tiempo', oM[3].join('-') + ' min'], ['delivery_dining', 'Envío', om(oFee)], ['shopping_bag', 'Compra mínima', om(cp(oD[2]))]].map((f) => ({ icon: f[0], name: f[1], value: f[2] })),
      oCats: oSecN.map((k) => ({ name: k, ini: k[0], pick: () => set({ oVw: k }) })), oDeals: () => set({ oVw: 'Ofertas del día' }),
      oRows: (oSup ? ['Ofertas del día', 'Los más vendidos', ...oSecN] : []).map((k) => ({ name: k, all: () => set({ oVw: k }), items: oBy(k).map(oView) })),
      oViews: ['Ofertas del día', ...oSecN].map((k) => ({ name: k, on: k === oVw ? 'true' : 'false', style: oChip(k === oVw), pick: () => set({ oVw: k }) })),
      oList: oLs.map(oView), oListTitle: oQn ? (oLs.length ? oLs.length + ' resultado' + (oLs.length === 1 ? '' : 's') : 'Sin resultados para «' + (st.oQ || '').trim() + '»') : oVw + ' · ' + oLs.length,
      oListSt: 'margin: 0; padding: 10px 16px 8px; ' + (oQn ? 'font-size: 14px; font-weight: 700; color: #4B5563' : 'font-size: 17px; font-weight: 900; color: #111827'),
      oProdOpen: !!op, op: op ? oView(op) : {}, opClose: () => set({ oPr: '' }), opQty: String(opN), opLess: () => set({ opN: Math.max(1, opN - 1) }), opMore: () => set({ opN: opN + 1 }), opTotal: om(opU * opN),
      opNote: st.opNo || '', opSetNote: (e) => set({ opNo: e.target.value }),
      opGroups: (op ? op.groups : []).map((g) => ({ name: g.name, rule: g.min ? 'Elige ' + g.min : 'Opcional', opts: g.opts.map((x) => { const on = opM.includes(x[0]), ids = g.opts.map((y) => y[0]); return { name: x[1], extra: x[2] ? '+ ' + om(cp(x[2])) : 'Incluido', on, onTxt: on ? 'true' : 'false',
        pick: () => { if (on) return set({ opM: opM.filter((y) => y !== x[0]) }); if (g.max === 1) return set({ opM: [...opM.filter((y) => !ids.includes(y)), x[0]] }); if (opM.filter((y) => ids.includes(y)).length < g.max) set({ opM: [...opM, x[0]] }); },
        style: 'margin-top: 8px; min-height: 46px; box-sizing: border-box; padding: 0 12px; border-radius: 14px; display: flex; align-items: center; gap: 12px; font-family: inherit; color: #111827; text-align: left; cursor: pointer; border: 1px solid ' + (on ? '#0B57D0' : '#E5E7EB') + '; background: ' + (on ? '#E6EEFC' : '#FFFFFF'),
        box: 'width: 20px; height: 20px; box-sizing: border-box; flex: none; display: flex; align-items: center; justify-content: center; border-radius: ' + (g.max === 1 ? '10px' : '6px') + '; border: 2px solid ' + (on ? '#0B57D0' : '#4B5563') + '; background: ' + (on ? '#0B57D0' : 'transparent') }; }) })),
      opRec: op ? OP.filter((p) => p.shop === op.shop && p.id !== op.id && p.sec !== op.sec).slice(0, 4).map(oView) : [], opHasRec: !!op,
      opAdd: () => { const g = op.groups.find((x) => x.opts.filter((y) => opM.includes(y[0])).length < x.min); if (g) return set(oToast('Completa la opción: ' + g.name)); set({ oCart: oPlus({ id: op.id, q: opN, mods: opM, note: (st.opNo || '').trim() }), oPr: '', ...oToast('Producto agregado al carrito.') }); },
      oCartBack: () => set(st.oFrom === 'market' || st.oFrom === 'market2' ? { screen: 'market' } : { ...oGo(oShopN), oVw }), oToShop: () => set(oGo(oShopN)), oGoPay: () => { if (oMin <= oSum(oCart)) set({ screen: 'checkout', oPr: '', oToast: '' }); },
      oMiss: oMin > oSum(oCart), oMissTx: 'Te faltan ' + om(oMin - oSum(oCart)) + ' para la compra mínima', oGoSt: MAINST(oMin > oSum(oCart)),
      oItems: oCart.map((it, i) => ({ ...oView(oP(it.id)), qty: it.q, unit: om(oUnit(it)) + ' × ' + it.q, total: om(oUnit(it) * it.q), note: it.note || '', hasMods: !!(it.mods || []).length, mods: (it.mods || []).map((m) => ({ name: oOpts.find((x) => x[0] === m)[1] })), more: () => set({ oCart: oCart.map((x, n) => n === i ? { ...x, q: x.q + 1 } : x) }), less: () => set({ oCart: oLess(i) }) })),
    });
    const oSug = OP.filter((p) => p.shop === oShopN && !oCart.some((x) => x.id === p.id)).slice(0, 8);
    v.oSug = oSug.map(oView); v.oHasSug = oSug.length > 0;
    // Último paso
    const OAD = [['Ubicación actual', oTr ? 'Av. Cipriano Barace 310, Trinidad' : 'Calle Arturo Pérez Canto 2062, Iquique'], ...(oTr ? [['Casa', 'Calle Bolívar 120, Trinidad'], ['Trabajo', 'Av. 6 de Agosto 245, Trinidad']] : [['Casa', 'Bolívar 471, Iquique'], ['Trabajo', 'Av. Arturo Prat 1050, Iquique']]), ...(st.ocNew ? [['Dirección', st.ocNew]] : [])];
    const oA = OAD[Math.min(st.ocA || 0, OAD.length - 1)];
    const oSubT = oSum(oCart), oDisc = st.ocCup ? Math.round(oSubT * 0.1) : 0, oTip = st.ocTip || 0, oDon = st.ocDo || 0, oPrF = st.ocPr ? cp(1000) : 0;
    const oTot = oSubT - oDisc + oFee + oPrF + oTip + oDon;
    const oPm = oTr ? (st.ocPay === 'transfer' ? 'transfer' : 'cash') : st.ocPay || 'cash', oQr = oTr && oPm === 'transfer';
    const oZero = { ocTip: 0, ocDo: 0, ocPay: 'cash', ocA: 0, ocNew: '' };
    const oPlace = (pay, ps, status) => ({ screen: 'order', oFrom: '', ord: { shop: oShopN, addr: oA[1], lines: oCart.map((it) => ({ q: it.q, name: oP(it.id).name, total: om(oUnit(it) * it.q) })), total: om(oTot), pay, ps, s: status }, oCart: [], tripOpen: false, otFu: false, orDone: false, ocCup: false, ocCd: '', ...oZero });
    const oLbl = (list, cur, key, zero) => list.map((n) => ({ name: n ? om(n) : zero, on: cur === n ? 'true' : 'false', style: oChip(cur === n), pick: () => set({ [key]: n, ocSh: '' }) }));
    Object.assign(v, {
      ocBack: () => set({ screen: 'cart' }), ocCity: () => set({ oTr: !oTr, ...oZero }), ocCityTxt: oTr ? 'Simular: Iquique ›' : 'Simular: Trinidad ›',
      ocAddr: { name: oA[0], addr: oA[1] }, mkAddr: (st.ocA ? oA[0] + ' · ' : '') + oA[1].split(',')[0].replace(/^Calle /, ''), mkAddrIc: st.ocA ? 'location_on' : 'my_location', ocZoneOn: st.screen === 'market', ocZone: oTr ? 'Trinidad, Bolivia' : 'Iquique, Chile', ocZoneGo: () => set({ oTr: !oTr, ocA: 0, ocNew: '' }), ocOpenAddr: () => set({ ocSh: 'addr' }), ocClose: () => set({ ocSh: '' }), ocSheetAddr: st.ocSh === 'addr', ocSheetDon: st.ocSh === 'don', ocBillOpen: st.ocSh === 'bill',
      ocAddrs: OAD.map((a, n) => ({ name: a[0], addr: a[1], icon: ['my_location', 'home', 'work'][n] || 'location_on', on: a === oA, pick: () => set({ ocA: n, ocSh: '' }) })), ocNewAddr: () => set({ ocSh: '', oPick: true, screen: 'map', focus: 'dest', plan: false, back: st.screen, pinMoved: false, mx: 0, my: 0 }),
      ocHow: ['En puerta', 'Llamarme', 'Conserjería', 'Dejar afuera'].map((name, n) => ({ name, on: (st.ocH || 0) === n ? 'true' : 'false', style: oChip((st.ocH || 0) === n), pick: () => set({ ocH: n }) })),
      ocInstr: st.ocI || '', ocSetInstr: (e) => set({ ocI: e.target.value }), ocNote: st.ocN || '', ocSetNote: (e) => set({ ocN: e.target.value }),
      ocTips: oLbl(oTr ? [0, 2, 5, 10] : [0, 500, 1000, 2000], oTip, 'ocTip', 'Sin propina'), ocDons: oLbl(oTr ? [0, 1, 2] : [0, 500, 1000], oDon, 'ocDo', 'No ahora'),
      ocPrio: () => set({ ocPr: !st.ocPr }), ocPrioOn: st.ocPr ? 'true' : 'false', ocPrioTr: 'width: 46px; height: 28px; border-radius: 14px; padding: 3px; box-sizing: border-box; display: flex; background: ' + (st.ocPr ? '#0B57D0; justify-content: flex-end' : '#D1D5DB; justify-content: flex-start'), ocPrioKn: 'width: 22px; height: 22px; border-radius: 11px; background: #FFFFFF',
      ocCode: st.ocCd || '', ocSetCode: (e) => set({ ocCd: e.target.value.toUpperCase() }), ocApply: () => set({ ocCup: (st.ocCd || '').trim() === 'EXPRESS10' }), ocCoupon: () => set({ ocCd: 'EXPRESS10', ocCup: true }),
      ocPays: (oTr ? [['cash', 'Efectivo', 'Paga al recibir', 'payments'], ['transfer', 'QR', 'Pago automático con QR', 'qr_code_2']] : [['cash', 'Efectivo', 'Paga al recibir', 'payments'], ['transfer', 'Transferencia', 'Al local · Banco', 'qr_code_2'], ['mercado_pago', 'Mercado Pago', 'Paga directo al local', 'credit_card']]).map((p) => { const on = oPm === p[0]; return { name: p[1], sub: p[2], icon: p[3], on: on ? 'true' : 'false', pick: () => set({ ocPay: p[0] }), ico: 'font-size: 23px; color: ' + (on ? '#0B57D0' : '#4B5563'),
        style: 'width: 142px; height: 92px; box-sizing: border-box; flex: none; padding: 11px; border-radius: 16px; display: flex; flex-direction: column; align-items: flex-start; gap: 3px; font-family: inherit; color: #111827; text-align: left; cursor: pointer; border: ' + (on ? '2px solid #0B57D0; background: #E6EEFC' : '1px solid #E5E7EB; background: #FFFFFF') }; }),
      ocBill: () => set({ ocSh: 'bill' }), ocBillNo: () => set({ ocSh: '' }), ocBillYes: () => set({ ocSh: '', ocBi: true }), ocBillTxt: st.ocBi ? 'Facturación ✓' : 'Facturación', ocDon: () => set({ ocSh: 'don' }), ocDonTxt: oDon ? 'Donación ' + om(oDon) : 'Donación',
      ocSum: [['Productos', oSubT], ['Descuentos', -oDisc], ['Envío', oFee], ['Prioridad', oPrF], ['Propina', oTip], ['Donación', oDon], ['Total', oTot]].filter((r) => r[1] || r[0] === 'Productos' || r[0] === 'Total').map((r) => { const t = r[0] === 'Total'; return { name: r[0], amount: (r[1] < 0 ? '- ' : '') + om(Math.abs(r[1])), style: 'display: flex; font-size: 14px; font-weight: ' + (t ? '900; border-top: 1px solid #E5E7EB; padding-top: 9px' : '600'), val: 'font-weight: ' + (t ? '900; color: #0B57D0' : '700') }; }),
      ocBtn: (oQr ? 'Pagar con QR · ' : 'Confirmar · ') + om(oTot), ocPlace: () => oMin > oSum(oCart) ? null : set(oQr ? { screen: 'oqr', oqI: false, oqA: false } : oPm === 'transfer' ? oPlace('Transferencia', 'Esperando restaurante', 'awaiting_merchant') : oPm === 'cash' ? oPlace('Efectivo', 'Pendiente', 'pending') : { ...oPlace('Mercado Pago', 'Pendiente', 'pending'), screen: 'omptab', ompE: false }),
      oqTotal: om(oTot), oqBack: () => set({ screen: 'checkout' }), oqInfo: !!st.oqI, oqCheck: () => set({ oqI: true }), oqAsking: oScr === 'oqr' && !!st.oqA, oqAsk: () => set({ oqA: true }), oqNo: () => set({ oqA: false }), oqYes: () => set({ screen: 'oqrno', oqW: 'c', oqA: false }), oqExp: () => set({ screen: 'oqrno', oqW: 'v' }), oqPaid: () => set({ screen: 'oqrok' }),
      oqSee: () => set(oPlace('QR Global · VeriPagos', 'Pagado', 'pending')), oqRetry: () => set({ screen: 'checkout' }), oqNoTitle: st.oqW === 'v' ? 'El QR venció' : 'Pago cancelado', oqNoIcon: st.oqW === 'v' ? 'timer_off' : 'cancel',
    });
    // Agregar dirección nueva: usa «Fija tu destino» con los textos de la entrega
    if (st.oPick && oScr === 'map') {
      const back = (x) => set({ oPick: false, plan: false, query: '', screen: st.back || 'checkout', back: null, ...x });
      Object.assign(v, { pinTitle: 'Fija la dirección de entrega', pinButton: st.pinMoved ? 'Confirmar entrega' : 'Buscar dirección', pinFieldText: st.pinMoved ? 'Calle Ernesto Riquelme 1360' : '¿A dónde enviamos?', planTitle: 'Dirección de entrega', editingLabel: 'Cambiando dónde entregamos', destPlaceholder: '¿A dónde enviamos?',
        mapBack: () => back({}), confirmPin: () => back({ ocNew: 'Calle Ernesto Riquelme 1360', ocA: 3 }), results: v.results.map((r) => ({ ...r, pick: () => back({ ocNew: r.name, ocA: 3 }) })) });
    }
    // Seguimiento
    const ORD0 = { shop: 'Sabores del Puerto', addr: 'Bolívar 471, Iquique', lines: [{ q: 1, name: 'Almuerzo del día', total: money(6400) }, { q: 2, name: 'Jugo natural', total: money(3000) }], total: money(10900), pay: 'Efectivo', ps: 'Pendiente', s: 'pending' };
    const ot = st.ord || ORD0, oS = ot.s, oIn = (...l) => l.includes(oS), oMpDue = oS === 'pending' && ot.pay === 'Mercado Pago' && ot.ps !== 'Pagado';
    const oEnd = oIn('delivered', 'cancelled'), oDv = oIn('driver_assigned', 'delivering'), oPaidNow = ot.pay === 'Efectivo' ? 'Pendiente' : 'Pagado';
    const oTo = (s, ps) => set({ ord: { ...ot, s, ps: ps || ot.ps, rej: false } });
    const oNx = { pending: ['preparing', oPaidNow], awaiting_merchant: ['awaiting_transfer', 'Esperando comprobante'], awaiting_transfer: ['payment_review', 'En revisión'], payment_review: ['preparing', 'Pagado'], preparing: ['searching_driver'], searching_driver: ['driver_assigned'], driver_assigned: ['delivering'], delivering: ['delivered', 'Pagado'] };
    const oSt = oS === 'delivered' ? 4 : oS === 'cancelled' ? -1 : oS === 'delivering' ? 3 : oIn('searching_driver', 'driver_assigned') ? 2 : oS === 'preparing' ? 1 : 0;
    const oOnMap = oScr === 'order' && !oEnd;
    if (oOnMap) v.showMap = true;
    Object.assign(v, {
      ot: { ...ot, shopAddr: OSH[ot.shop][1] }, otLive: oOnMap, otEnd: oScr === 'order' && oEnd, otPanel: !st.otFu, otFull: () => set({ otFu: !st.otFu }), otFullIc: st.otFu ? 'fullscreen_exit' : 'fullscreen',
      otBack: () => set({ screen: st.oFrom === 'history' ? 'history' : duo ? 'market' : 'home', oFrom: '', tripOpen: false }), otNext: () => oTo(...oNx[oS]), otNo: () => oTo('cancelled'), otCanNo: oIn('pending', 'awaiting_merchant'),
      otCanCancel: oIn('pending', 'awaiting_merchant') && ot.ps !== 'Pagado', otAskCancel: () => set({ otCx: true }), otCxIs: oScr === 'order' && !!st.otCx, otCxNo: () => set({ otCx: false }),
      otCxYes: () => set({ otCx: false, ord: { ...ot, s: 'cancelled', mine: true } }),
      otTitle: oMpDue ? 'Falta pagar tu pedido' : { preparing: 'El local está preparando tu pedido', searching_driver: 'Buscando repartidor…', driver_assigned: 'Repartidor camino al local', delivering: 'Pedido en camino', delivered: 'Pedido entregado', cancelled: 'Pedido cancelado' }[oS] || 'Esperando al local',
      otText: { awaiting_merchant: 'Esperando datos bancarios', awaiting_transfer: 'Sube tu comprobante', payment_review: 'Verificando tu pago', preparing: 'Te avisaremos cuando salga', searching_driver: 'Buscando un repartidor cerca del local', cancelled: ot.mine ? 'Cancelaste el pedido' : 'El pedido fue cancelado', delivered: 'Entrega completada' }[oS] || (oDv ? '' : 'Recibimos tu pedido'),
      otSub: oMpDue ? ot.shop + ' · Esperando tu pago con Mercado Pago' : oDv ? 'Honda CB 125 · ABCD-12' : ot.shop + (ot.pay === 'Transferencia' ? ' · ' + ot.ps : ''), otIcon: oDv ? 'person' : oS === 'delivered' ? 'check' : oS === 'cancelled' ? 'close' : 'storefront', otDrv: oDv, otCall: oS === 'delivering', otCols: oS === 'delivering' ? 4 : 3,
      otStages: oSt < 0 ? [] : ['Pedido', 'Preparando', 'Repartidor', 'En camino', 'Entregado'].map((name, n) => { const c = (on) => 'flex: 1; height: 3px; background: ' + on; const on = n <= oSt; return { name, done: n < oSt, now: n === oSt, l: c(n ? (on ? '#0B57D0' : '#E5E7EB') : 'transparent'), r: c(n === 4 ? 'transparent' : n < oSt ? '#0B57D0' : '#E5E7EB'),
        dot: 'width: 20px; height: 20px; border-radius: 10px; flex: none; display: flex; align-items: center; justify-content: center; background: ' + (on ? '#0B57D0' : '#E5E7EB'), txt: 'font-size: 11px; white-space: nowrap; color: ' + (on ? '#111827' : '#4B5563') + '; font-weight: ' + (n === oSt ? '900' : '600') }; }),
      otPath: oS === 'driver_assigned' ? 'M190 262 L150 268 L142 214 L90 220' : oS === 'delivering' ? 'M134 150 L132 136 L236 122 L230 96 L280 90' : 'M90 220 L142 214 L132 136 L236 122 L230 96 L280 90',
      otMoto: 'position: absolute; width: 46px; height: 46px; ' + (oS === 'driver_assigned' ? 'left: 167px; top: 239px;' : 'left: 111px; top: 132px;'),
      otLines: ot.lines, otPay: ot.pay, otPs: ot.ps, otTotal: ot.total, otT1: oOnMap && oS === 'awaiting_merchant', otT2: oOnMap && oS === 'awaiting_transfer', otT3: oOnMap && oS === 'payment_review', otRej: !!ot.rej, otMp: ot.pay === 'Mercado Pago' && ot.ps !== 'Pagado',
      otMpPay: () => set({ screen: 'omptab', ompE: false }), ompWait: !st.ompE, ompErr: !!st.ompE, ompOpen: () => set({ screen: 'omptab', ompE: false }), ompClose: () => set({ screen: 'omp' }), ompFail: () => set({ ompE: true }),
      ompPaid: () => set({ screen: 'ompok', ord: { ...ot, ps: 'Pagado' } }), ompSee: () => set({ screen: 'order' }), otUpload: () => oTo('payment_review', 'En revisión'), otReject: () => set({ ord: { ...ot, s: 'awaiting_transfer', ps: 'Rechazado', rej: true } }), otCopy: () => set(oToast('Datos copiados')), otCopyN: () => set(oToast('N.º de cuenta copiado')),
      otCode: () => set({ otC: true }), otCodeNo: () => set({ otC: false }), otCodeOpen: oOnMap && !!st.otC, otPhoto: oS === 'delivered', otCanRate: oS === 'delivered' && !st.orDone,
      orOpen: () => set({ orO: true, orN: 5, orW: '' }), orIs: oScr === 'order' && !!st.orO, orNo: () => set({ orO: false }), orWhat: (e) => set({ orW: e.target.value === 'El comercio en general' ? '' : e.target.value }), orHint: st.orW ? 'Opinión del producto' : 'Opinión del comercio',
      orStars: [1, 2, 3, 4, 5].map((n) => ({ name: n + ' estrellas', icon: n <= (st.orN || 5) ? 'star' : 'star_border', pick: () => set({ orN: n }) })), orYes: () => set({ orO: false, orDone: true, ...oToast(st.orW ? 'Gracias por calificar el producto.' : 'Gracias por calificar el comercio.') }),
    });
    // Un pedido del historial abre su seguimiento: [local, total] → productos
    const OHI = { 'Sabores del Puerto9800': 'alm emp', 'Sabores del Puerto11900': 'alm pol', 'Sabores del Puerto14200': 'alm pol lea', 'Sabores del Puerto10800': 'pol caz', 'Pizzería Don Luis8900': 'pme', 'Pizzería Don Luis15600': 'pme las', 'Pollos El Norte0': 'ham pap',
      'Súper Central24300': 'yogur:2 queso mante tomate palta:2 cafe', 'Súper Central15700': 'yogur mante tomate palta cafe', 'Súper Central31400': 'yogur queso mante tomate palta:4 papa arroz fideo:2' };
    oHist = (h) => { const raw = Number(h.fare.replace(/\D/g, '')), ls = OHI[h.title + raw].split(' ').map((x) => { const [id, q] = x.split(':'); return { q: Number(q || 1), p: oP(id) }; });
      const total = raw || ls.reduce((n, l) => n + l.p.now * l.q, OSH[h.title][3]);
      return { screen: 'order', oFrom: 'history', tripOpen: false, otFu: false, orDone: false, ord: { shop: h.title, addr: 'Bolívar 471, Iquique', lines: ls.map((l) => ({ q: l.q, name: l.p.name, total: money(l.p.now * l.q) })), total: money(total), pay: 'Efectivo', ps: h.st ? (h.st === 'Cancelado' ? 'Cancelado' : 'Pendiente') : 'Pagado', s: h.st === 'Cancelado' ? 'cancelled' : h.st ? 'delivering' : 'delivered' } }; };
    // Saltos de la lista
    const oBase = { plan: false, sched: false, homeSet: 0, oPr: '', ocSh: '', oToast: '', tripOpen: false, otFu: false, otC: false, orO: false, orDone: false, oPick: false, oFrom: '' };
    const oFull = oCart.length ? {} : { oCart: [{ id: 'alm', q: 1, mods: ['f1', 'a1'], note: 'Sin cebolla' }, { id: 'jug', q: 2, mods: [], note: '' }], oShop: 'Sabores del Puerto' };
    const oAt = (s, x) => ({ ...oBase, screen: 'order', ord: { ...ORD0, s, ...x } });
    for (const k of ['market', 'market2']) jumps[k] = { ...oBase, ...jumps[k] };
    Object.assign(jumps, {
      r_shop: { ...oBase, ...oGo('Sabores del Puerto') }, r_prod: { ...oBase, ...oGo('Sabores del Puerto'), oPr: 'alm', opN: 1, opM: [], opNo: '' },
      s_shop: { ...oBase, ...oGo('Súper Central') }, s_cat: { ...oBase, ...oGo('Súper Central'), oVw: 'Lácteos' },
      o_cart: { ...oBase, screen: 'cart', ...oFull }, o_check: { ...oBase, screen: 'checkout', oTr: false, ...oZero, ...oFull }, o_qr: { ...oBase, screen: 'oqr', oTr: true, ...oZero, ...oFull, ocPay: 'transfer', oqI: false, oqA: false },
      o_trans: oAt('awaiting_merchant', { pay: 'Transferencia', ps: 'Esperando restaurante' }), o_mp: { ...oAt('pending', { pay: 'Mercado Pago', ps: 'Pendiente' }), screen: 'omp', ompE: false }, o_wait: oAt('pending'), o_prep: oAt('preparing'), o_find: oAt('searching_driver'), o_drv: oAt('driver_assigned'), o_way: oAt('delivering'), o_done: oAt('delivered', { ps: 'Pagado' }),
    });
    if (oScr === 'shop') current = oSup ? (oVw ? 's_cat' : 's_shop') : op ? 'r_prod' : 'r_shop';
    if (oScr === 'cart') current = 'o_cart';
    if (oScr === 'checkout') current = 'o_check';
    if (oScr.startsWith('oqr')) current = 'o_qr';
    if (oScr.startsWith('omp')) current = 'o_mp';
    if (oScr === 'order') current = { pending: 'o_wait', preparing: 'o_prep', searching_driver: 'o_find', driver_assigned: 'o_drv', delivering: 'o_way', delivered: 'o_done', cancelled: 'o_done' }[oS] || 'o_trans';
'''
