"""Esqueletos de carga: formas grises con brillo en lugar del círculo que gira.

proto.py inserta HTML, CSS y JS en la maqueta. Aquí las llaves van normales, sin doblar.
En la app: lib/design/express_skeleton.dart (ExpressSkeleton).
"""
from pedidos import IF, SIM, BT

CSS = '''@keyframes skel{from{background-position:180% 0}to{background-position:-80% 0}}
.sk{display:block;flex:none;box-sizing:border-box;background:linear-gradient(90deg,#E5E7EB 30%,#EDEFF3 50%,#E5E7EB 70%);background-size:200% 100%;animation:skel 1.3s linear infinite}
@media (prefers-reduced-motion:reduce){.sk{animation:none;background:#E5E7EB}}'''

def b(w, h, r=6, x=''):
    w = f'{w}px' if isinstance(w, int) else w
    return f'<span class="sk" style="width:{w};height:{h}px;border-radius:{r}px;max-width:100%;{x}"></span>'

BOX = 'background:#FFFFFF;border:1px solid #E5E7EB;border-radius:18px;box-sizing:border-box;padding:2px 14px;display:flex;flex-direction:column;flex:none'

def row(big=False, end=True, line=False):
    s = 72 if big else 42
    return (f'<div style="display:flex;align-items:center;gap:12px;padding:12px 0;{"border-top:1px solid #E5E7EB" if line else ""}">' + b(s, s, 12)
            + '<span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:8px">' + b(120, 13) + b(170, 11) + '</span>' + (b(48, 13) if end else '') + '</div>')

def rows(n, big=False):
    return f'<div style="{BOX}">' + ''.join(row(big, True, i > 0) for i in range(n)) + '</div>'

def card():
    return f'<div style="{BOX};padding:16px 14px;gap:9px">' + b(150, 15) + b(230, 11) + b(180, 11) + b('100%', 36, 12, 'margin-top:5px') + '</div>'

def page(k, body, top=56, bg='#F1F3F6', gap=12):
    return IF('sk_' + k, f'<div role="status" aria-label="Cargando" style="position:absolute;left:0;right:0;top:{top}px;bottom:0;background:{bg};padding:16px;box-sizing:border-box;display:flex;flex-direction:column;gap:{gap}px;overflow:hidden;z-index:3;pointer-events:none">{body}</div>')

TWO = '<div style="display:flex;gap:10px;flex:none">' + b('calc(50% - 5px)', 92, 18) * 2 + '</div>'
KINDS = {
    'home': page('home', b(120, 24, 6, 'margin-top:8px') + b('100%', 58, 29, 'margin-top:6px') + '<div style="flex:none">' + row(end=False) * 3 + '</div>' + b(96, 16) + TWO * 2 + b('100%', 170, 18, 'margin-top:4px'), 0, '#FFFFFF'),
    'shops': page('shops', b('100%', 50, 16) + b('100%', 120, 18) + '<div style="display:flex;justify-content:space-between;flex:none">' + b(58, 58, 29) * 4 + '</div>' + b(180, 16) + (b('100%', 130, 18) + b(150, 14) + b(210, 11)) * 2, 56, '#FFFFFF'),
    'shop': page('shop', b('100%', 170, 18) + b(180, 20) + b(230, 12) + rows(5, True)),
    'list': page('list', rows(7)),
    'cards': page('cards', card() * 4),
    'wallet': page('wallet', b('100%', 150, 24) + b(130, 14, 6, 'margin-top:6px') + rows(5)),
    'profile': page('profile', b(96, 96, 48, 'align-self:center;margin-top:44px') + b(150, 18, 6, 'align-self:center') + b(190, 12, 6, 'align-self:center;margin-bottom:12px') + rows(6), 0, '#FFFFFF'),
    'chat': page('chat', b(210, 44, 16) + b(150, 44, 16, 'align-self:flex-end') + b(240, 62, 16) + b(190, 44, 16, 'align-self:flex-end') + b(120, 44, 16)),
    'form': page('form', card() + b(130, 14, 6, 'margin-top:6px') + rows(4) + b('100%', 52, 26)),
    'qr': page('qr', b(150, 14, 6, 'align-self:center') + b(110, 26, 6, 'align-self:center') + b(240, 240, 18, 'align-self:center') + b('100%', 52, 26)),
}
HTML = ''.join(KINDS.values()) + IF('skHold', '<div style="position:absolute;right:12px;top:12px;z-index:5">' + BT('skNext', SIM, '{{skLabel}}') + '</div>')
STEPS = [('skel', 'Esqueletos de carga (en vez del círculo)')]

JS = r'''
    // ---- Esqueletos de carga: se ven un momento al entrar a una pantalla que trae datos ----
    const SKS = { home: 'home', market: 'shops', shop: 'shop', history: 'list', wallet: 'wallet', profile: 'profile', avisos: 'list', chat: 'chat', ratings: 'cards', contacts: 'list', places: 'list', benefits: 'cards', checkout: 'form', oqr: 'qr' };
    const SKL = [['home', 'home', 'Inicio'], ['market', 'shops', 'Restaurante'], ['shop', 'shop', 'Menú del local'], ['history', 'list', 'Historial'], ['wallet', 'wallet', 'Billetera'], ['profile', 'profile', 'Perfil'], ['ratings', 'cards', 'Calificaciones'], ['chat', 'chat', 'Chat'], ['checkout', 'form', 'Último paso'], ['oqr', 'qr', 'Pago con QR']];
    if (this.skScr === undefined) this.skScr = st.screen;
    if (this.skScr !== st.screen) {
      // Volver a una pantalla ya cargada no la vuelve a cargar.
      this.skSeen = this.skSeen || { [this.skScr]: 1 };
      const seen = this.skSeen[st.screen]; this.skScr = st.screen; this.skSeen[st.screen] = 1;
      clearTimeout(this.skT); this.skOn = !!SKS[st.screen] && !seen;
      if (this.skOn) this.skT = setTimeout(() => { this.skOn = false; this.setState({ skN: Date.now() }); }, 900);
    }
    const skH = st.skHold === undefined || st.skHold === null || st.screen !== SKL[st.skHold][0] ? null : SKL[st.skHold];
    const skK = skH ? skH[1] : this.skOn ? SKS[st.screen] : '';
    for (const k of ['home', 'shops', 'shop', 'list', 'cards', 'wallet', 'profile', 'chat', 'form', 'qr']) v['sk_' + k] = skK === k;
    Object.assign(v, { skHold: !!skH, skLabel: skH ? 'Ver: ' + skH[2] + ' ›' : '', skNext: () => { const n = st.skHold + 1; set(n < SKL.length ? { skHold: n, screen: SKL[n][0] } : { skHold: null, screen: 'home' }); } });
    for (const k of Object.keys(jumps)) jumps[k] = { skHold: null, ...jumps[k] };
    jumps.skel = { ...jumps.home, skHold: 0 };
    if (skH) current = 'skel';
'''
