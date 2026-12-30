"""Conductor lejos (3 km o más): aviso al pasajero y al conductor y cuenta suspendida (propietario).

La usan las dos maquetas: STEPS_P/JS_P en la del pasajero y STEPS_D/JS_D en la del conductor; HTML es común.
En la app: lib/far_driver_dialogs.dart. Los datos (nombres, distancia y hora) son de ejemplo.
"""
BLUE = '#0B57D0'

def IF(k, body): return '<sc-if value="{{' + k + '}}" hint-placeholder-val="{{false}}">' + body + '</sc-if>'
def circle(icon, back, color, px=60): return f'<span class="mi" aria-hidden="true" style="width:{px}px;height:{px}px;border-radius:{px//2}px;background:{back};color:{color};font-size:{px//2}px;display:flex;align-items:center;justify-content:center;align-self:center">{icon}</span>'
def title(t, px=22): return f'<h2 style="margin:0;font-size:{px}px;line-height:1.25;font-weight:800">{t}</h2>'
def par(t): return f'<p style="margin:0;font-size:15px;line-height:1.45;color:#4B5563">{t}</p>'
def box(t, back, color): return f'<p style="margin:0;border-radius:14px;padding:14px;font-size:14px;line-height:1.45;font-weight:600;background:{back};color:{color}">{t}</p>'
def btn(t, k, kind='p'):
    st = {'p': f'border:none;background:{BLUE};color:#FFFFFF;min-height:52px',
          's': 'border:1.5px solid #9CA3AF;background:#FFFFFF;color:#111827;min-height:52px',
          'r': 'border:none;background:transparent;color:#D92D20;min-height:44px',
          'l': f'border:none;background:transparent;color:{BLUE};min-height:44px'}[kind]
    return '<button type="button" onClick="{{' + k + '}}" style="border-radius:26px;font-size:16px;font-weight:700;cursor:pointer;' + st + '">' + t + '</button>'
def nums(label): return ('<div style="display:flex">' + '</div>'.join(
    f'<div style="flex:1;display:flex;flex-direction:column;{"border-left:1px solid #E5E7EB;" if i else ""}"><b style="font-size:36px;font-weight:800">{a}</b><span style="font-size:13px;color:#4B5563">{b}</span>'
    for i, (a, b) in enumerate((('3.4 km', label), ('10 min', 'en llegar, aprox.')))) + '</div></div>')
def dialog(k, body, low=False): return IF(k, f'<div style="position:absolute;inset:0;z-index:40;background:rgba(17,24,39,.58);display:flex;align-items:{"flex-end" if low else "center"};justify-content:center;padding:0 20px 18px"><div role="dialog" style="width:100%;background:#FFFFFF;color:#111827;border-radius:24px;padding:24px 20px 20px;display:flex;flex-direction:column;gap:14px;text-align:center">' + ''.join(body) + '</div></div>')
def full(k, body): return IF(k, '<div style="position:absolute;inset:0;z-index:40;background:#FFFFFF;color:#111827;display:flex;flex-direction:column;justify-content:center;gap:14px;padding:0 28px;text-align:center">' + ''.join(body) + btn('Escribir a soporte', 'ljOff') + btn('Cerrar sesión', 'ljOff', 'l') + '</div>')

HTML = (
    dialog('ljAsk', [circle('schedule', '#FEF3C7', '#B45309'), title('Este conductor está lejos'), nums('de tu ubicación'),
        '<b style="font-size:16px">¿Puedes esperarlo?</b>',
        box('Si lo aceptas y después cancelas por la espera, tu cuenta se suspende por 1 día.', '#FFF7E0', '#7C4A03'),
        btn('Buscar otro conductor', 'ljOff'), btn('Sí, lo espero', 'ljWait', 's')], low=True)
    + dialog('ljCancel', [title('¿Cancelar el viaje?'), par('Te avisamos que Carlos estaba a 10 minutos y aceptaste esperarlo. Ya va en camino.'),
        box('Si cancelas ahora, tu cuenta se suspende por 1 día.', '#FEF2F2', '#9F1D14'),
        btn('Seguir esperando', 'ljOff'), btn('Cancelar de todos modos', 'ljDay', 'r')])
    + full('ljDayScr', [circle('schedule', '#FEF3C7', '#B45309', 96), title('Cuenta suspendida por 1 día', 26),
        par('Cancelaste un viaje después de aceptar esperar al conductor.'),
        '<div style="background:#F1F3F6;border-radius:16px;padding:18px;display:flex;flex-direction:column;gap:6px"><span style="font-size:14px;color:#4B5563;font-weight:600">Podrás volver a pedir</span><b style="font-size:28px">Mañana a las 15:40</b></div>'])
    + full('ljAdmScr', [circle('lock', '#FEE2E2', '#D92D20', 96), title('Cuenta suspendida', 26),
        par('Cancelaste varios viajes después de aceptar esperar al conductor. Un administrador va a revisar tu cuenta.')])
    + dialog('ljDrv', [circle('schedule', '#FEF3C7', '#B45309'), title('Estás lejos del pasajero'), nums('hasta la recogida'),
        par('Si ofertas, el pasajero verá que tardas unos 10 minutos.'),
        box('Oferta solo si vas a ir directo a recogerlo.', '#FFF7E0', '#7C4A03'),
        btn('Sí, voy a ir', 'ljOff'), btn('Dejar pasar', 'ljOff', 's')], low=True)
    + dialog('ljOk', [circle('check_circle', '#DCFCE7', '#15803D'), title('María aceptó esperarte'),
        par('Ya sabe que estás a 10 minutos. Sal ahora para llegar a tiempo.'), btn('Ir a la recogida', 'ljOff')])
)

# Precio fijo lejos (solo maqueta del conductor): el aviso es solo del conductor.
HTML_D = dialog('ljFix', [circle('schedule', '#FEF3C7', '#B45309'), title('Este pasajero está muy lejos'), nums('hasta la recogida'),
    '<b style="font-size:16px">¿Quieres aceptar el viaje?</b>',
    box('Si cancelas, o si el pasajero cancela por la espera, quedas inactivo por 1 día.', '#FFF7E0', '#7C4A03'),
    btn('Sí, voy a ir', 'ljGo'), btn('Dejar pasar', 'ljPass', 's')], low=True)

STEPS_P = [('lj_ask', 'Lejos 1. Al tocar Aceptar'), ('lj_cancel', 'Lejos 2. Si quiere cancelar'),
           ('lj_day', 'Lejos 3. Suspendido 1 día'), ('lj_adm', 'Lejos 4. Tercera vez')]
STEPS_D = [('lj_drv', '2x. Estás lejos del pasajero'), ('lj_ok', '2y. Aceptó esperarte'),
           ('lj_fix1', 'Precio fijo lejos 1. Al aceptar'), ('lj_fix2', 'Precio fijo lejos 2. Si quiere cancelar'),
           ('lj_fix3', 'Precio fijo lejos 3. Inactivo 1 día'), ('lj_fix4', 'Precio fijo lejos 4. Tercera vez')]

# Cada maqueta define antes: st, set, v y jumps.
_VALS = r"""
    Object.assign(v, { ljAsk: st.lj === 'ask', ljCancel: st.lj === 'cancel', ljDayScr: st.lj === 'day', ljAdmScr: st.lj === 'adm', ljDrv: st.lj === 'drv', ljOk: st.lj === 'ok',
      ljOff: () => set({ lj: null }), ljWait: () => set({ lj: null }), ljDay: () => set({ lj: 'day' }) });
    for (const k of Object.keys(jumps)) jumps[k] = { lj: null, ...jumps[k] };
"""
JS_P = _VALS + r"""    Object.assign(jumps, { lj_ask: { ...jumps.offers, lj: 'ask' }, lj_cancel: { ...jumps.assigned, lj: 'cancel' }, lj_day: { ...jumps.home, lj: 'day' }, lj_adm: { ...jumps.home, lj: 'adm' } });
    if (st.lj) current = 'lj_' + st.lj;
"""
JS_D = _VALS + r"""    base.lj = null; base.far = null;
    Object.assign(jumps, { lj_drv: { ...jumps.list, lj: 'drv' }, lj_ok: { ...jumps.list, lj: 'ok' },
      lj_fix1: { ...jumps.fixed, lj: 'fix1' }, lj_fix2: { ...jumps.ride_go, far: 'trip', dl: 'cancel' },
      lj_fix3: { ...jumps.w_susp, bl: 'lej' }, lj_fix4: { ...jumps.w_susp, bl: 'lejn' } });
    // precio fijo lejos: «Sí, voy a ir» abre el viaje; si después lo cancela, queda inactivo
    v.ljFix = st.lj === 'fix1'; v.ljGo = () => set({ ...base, ...jumps.ride_go, far: 'trip' }); v.ljPass = () => set({ ...base, ...jumps.list });
    if (st.lj === 'fix1' && v.j) v.j = { ...v.j, pick: '3,4 km' };
    if (st.far === 'trip' && st.dl === 'cancel') { v.d = { ...v.d, red: 'Si cancelas ahora, quedas inactivo por 1 día.' }; v.dlgOk = () => set({ ...base, ...jumps.off, far: 'day' }); }
    if (st.far === 'day') v.toggle = () => set({ sh: 'bl', bl: 'lej' });
"""
