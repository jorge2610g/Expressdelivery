"""Lugares guardados: Casa, Trabajo y otros lugares.

proto.py inserta HTML y JS en la maqueta. Aquí las llaves van normales, sin doblar.
"""
from pedidos import B, I, IF, FOR, BT, MAIN, FIELD, PAGE, SCRIM, ELL, bar, dialog, TX, OK
from soporte import BODY, LIST, H2, sim, err

ROW = ('<div style="{{p.style}}">' + BT('p.go', 'flex:1;min-width:0;min-height:64px;border:none;background:transparent;padding:0 0 0 14px;display:flex;align-items:center;gap:12px;text-align:left;color:#111827',
  f'<span style="width:40px;height:40px;flex:none;border-radius:20px;background:#E6EEFC;display:flex;align-items:center;justify-content:center"><span class="mi" style="font-size:22px;color:{B}">{{{{p.icon}}}}</span></span><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:15px;font-weight:800;{ELL}">{{{{p.label}}}}</span><span style="{{{{p.sub}}}}">{{{{p.addr}}}}</span></span>', 'aria-label="{{p.aria}}"')
  + IF('p.has', BT('p.more','width:48px;height:48px;flex:none;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:center', I('more_vert',24,'#4B5563'), 'aria-label="Opciones de {{p.label}}"'))
  + IF('p.free', f'<span style="width:48px;flex:none;display:flex;align-items:center;justify-content:center">{I("add",24,B)}</span>') + '</div>')
PLACES = IF('plIs', f'''<div style="{PAGE}">{bar('spBack','Lugares guardados', sim('plSim','{{plSimLabel}}'))}
{BODY}{err('plErr','No se pudieron cargar tus lugares.','plRetry')}{IF('plOk', f'<div style="{LIST}">' + FOR('plMain','p',ROW,2) + '</div>' + H2('Otros lugares') + IF('plHasO', f'<div style="{LIST}">' + FOR('plOther','p',ROW,2) + '</div>') + IF('plNoO', '<span style="padding:18px;border:1px solid #E5E7EB;border-radius:18px;background:#FFFFFF;font-size:13px;line-height:1.45;color:#4B5563;text-align:center;flex:none">Todavía no tienes otros lugares guardados.</span>'))}</div>
{IF('plOk', '<div style="flex:none;padding:8px 16px 18px">' + BT('plAdd', MAIN, I('add_location_alt',20,'#FFFFFF') + 'Agregar lugar') + '</div>')}</div>
{IF('plMenu', f'<div onClick="{{{{plClose}}}}" style="{SCRIM}align-items:flex-end;z-index:9"><div role="dialog" aria-label="Opciones del lugar" onClick="{{{{mkStop}}}}" style="width:100%;box-sizing:border-box;background:#FFFFFF;border-radius:26px 26px 0 0;padding:10px 12px 24px;display:flex;flex-direction:column"><span style="width:36px;height:4px;border-radius:2px;background:#D1D5DB;align-self:center;margin-bottom:12px"></span><span style="padding:0 10px;font-size:18px;font-weight:900">{{{{plCur.label}}}}</span><span style="padding:2px 10px 8px;font-size:13px;color:#4B5563">{{{{plCur.addr}}}}</span>' + FOR('plOpts','o',BT('o.pick','{{o.style}}','<span class="mi" style="font-size:24px">{{o.icon}}</span>{{o.name}}'),4) + '</div></div>')}''')
DLG = (dialog('plName','{{plNameT}}', f'<input value="{{{{plTxt}}}}" onInput="{{{{plType}}}}" onChange="{{{{plType}}}}" placeholder="Ej. Casa, Trabajo" aria-label="Nombre del lugar" style="{FIELD}height:50px;font-family:inherit"><span style="font-size:13px;color:#4B5563">{{{{plAddr}}}}</span>', TX('plNo','Cancelar') + OK('plSave','Guardar'))
  + dialog('plDel','Eliminar lugar','<span style="font-size:14px;color:#4B5563">¿Eliminar {{plCur.label}}?</span>', TX('plNo','Cancelar') + BT('plDelYes','min-height:44px;border:none;border-radius:22px;background:#D92D20;color:#FFFFFF;padding:0 22px;font-size:14px;font-weight:800','Eliminar')))
HTML = PLACES + '\n' + DLG
STEPS = [('places','Lugares guardados')]

JS = r'''
    // ---- Lugares guardados (datos de ejemplo) ----
    const plS = st.plSim || 0, PL0 = [{ id: 1, label: 'Casa', addr: 'Bolívar 471, Iquique' }, { id: 2, label: 'Trabajo', addr: 'Av. Arturo Prat 1050, Iquique' }, { id: 3, label: 'Casa de mamá', addr: 'Vivar 830, Iquique' }];
    const PL = st.pl || PL0, plOf = (l) => PL.find((p) => p.label.trim().toLowerCase() === l.toLowerCase());
    // plFor: '' = lugar nuevo, 'Casa' o 'Trabajo' = ese espacio, número = cambiar la ubicación de ese lugar
    const plMap = (f) => set({ screen: 'map', back: 'places', plFor: f, plMn: 0, focus: 'dest', dest: '', query: '', plan: false, pinMoved: false, mx: 0, my: 0, service: 'ride', oToast: '' });
    const plPut = (addr) => { const f = st.plFor, base = { screen: 'places', back: null, plan: false, query: '' }; if (!f) return set({ ...base, plNew: addr, plTxt: '' });
      set({ ...base, ...oToast('Lugar guardado.'), pl: typeof f === 'number' ? PL.map((p) => p.id === f ? { ...p, addr } : p) : [...PL, { id: Date.now(), label: f, addr }] }); };
    const plGo = (p) => set({ dest: p.label + ' · ' + p.addr.split(',')[0], screen: 'route', plan: false, query: '', service: 'ride', back: null });
    const plRow = (icon, l) => (p, n) => ({ label: p ? p.label : l, addr: p ? p.addr : 'Agregar', icon, has: !!p, free: !p, aria: p ? 'Ir a ' + p.label : 'Agregar ' + l, go: () => p ? plGo(p) : plMap(l), more: () => set({ plMn: p.id }),
      style: 'display: flex; align-items: center; border-top: ' + (n ? '1px solid #E5E7EB' : 'none'), sub: 'font-size: 13px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; ' + (p ? 'color: #4B5563' : 'font-weight: 700; color: #0B57D0') });
    const plH = plOf('Casa'), plW = plOf('Trabajo'), plO = PL.filter((p) => p !== plH && p !== plW), plCur = PL.find((p) => p.id === st.plMn) || PL0[0];
    const plFix = plCur === plH || plCur === plW, plOn = st.screen === 'places';
    Object.assign(v, {
      plIs: plOn, plGoList: () => spGo('places'), plSim: () => set({ plSim: (plS + 1) % 3, pl: plS === 0 ? [] : PL0 }), plSimLabel: ['Simular: normal ›', 'Simular: vacío ›', 'Simular: error ›'][plS], plErr: plS === 2, plOk: plS !== 2, plRetry: () => set({ plSim: 0, pl: PL0 }),
      plMain: [plRow('home', 'Casa')(plH, 0), plRow('work', 'Trabajo')(plW, 1)], plOther: plO.map(plRow('location_on')), plHasO: plO.length > 0, plNoO: !plO.length, plAdd: () => plMap(''),
      plMenu: plOn && !!st.plMn && !st.plRen && !st.plRm, plClose: () => set({ plMn: 0 }), plCur,
      plOpts: [['Ir a este lugar', 'near_me', () => { this.setState({ plMn: 0 }); plGo(plCur); }], ...(plFix ? [] : [['Cambiar nombre', 'edit', () => set({ plRen: true, plTxt: plCur.label })]]), ['Cambiar ubicación', 'map', () => plMap(plCur.id)], ['Eliminar', 'delete', () => set({ plRm: true })]].map(([name, icon, pick]) => ({ name, icon, pick, style: 'display: flex; align-items: center; gap: 14px; min-height: 54px; padding: 0 12px; border: none; border-radius: 16px; background: transparent; font-family: inherit; font-size: 16px; font-weight: 700; text-align: left; cursor: pointer; color: ' + (icon === 'delete' ? '#D92D20' : '#111827') })),
      plName: plOn && (!!st.plNew || !!st.plRen), plNameT: st.plRen ? 'Cambiar nombre' : 'Nombre del lugar', plTxt: st.plTxt || '', plType: (e) => set({ plTxt: e.target.value }), plAddr: st.plRen ? plCur.addr : st.plNew || '', plNo: () => set({ plNew: '', plRen: false, plRm: false, plMn: 0 }),
      plSave: () => { const label = (st.plTxt || '').trim(); if (label) set({ plNew: '', plRen: false, plMn: 0, ...oToast('Lugar guardado.'), pl: st.plRen ? PL.map((p) => p.id === plCur.id ? { ...p, label } : p) : [...PL, { id: Date.now(), label, addr: st.plNew }] }); },
      plDel: plOn && !!st.plRm, plDelYes: () => set({ plRm: false, plMn: 0, pl: PL.filter((p) => p.id !== plCur.id), ...oToast('Lugar eliminado.') }),
      plHome: plH ? plH.addr : 'Agregar', plWork: plW ? plW.addr : 'Agregar', pickCasa: () => plH ? plGo(plH) : plMap('Casa'), pickTrabajo: () => plW ? plGo(plW) : plMap('Trabajo'),
    });
    if (st.back === 'places' && st.screen === 'map') {
      Object.assign(v, { planTitle: 'Guardar lugar', pinTitle: 'Fija el lugar', pinButton: st.pinMoved ? 'Guardar este lugar' : 'Buscar dirección', pinFieldText: st.pinMoved ? 'Calle Ernesto Riquelme 1360' : 'Buscar dirección o lugar', editingLabel: 'Buscando el lugar que quieres guardar', destPlaceholder: 'Buscar dirección o lugar',
        pinAction: () => st.pinMoved ? plPut('Calle Ernesto Riquelme 1360, Iquique') : set({ plan: true, query: '' }), results: results.map((r) => ({ ...r, pick: () => plPut(r.addr.startsWith('Tu ubicación') ? r.name + ', Iquique' : r.name + ', ' + r.addr) })) });
      current = 'places';
    }
    jumps.places = { ...spZ, screen: 'places', back: null, pl: PL0, plSim: 0, plMn: 0, plNew: '', plRen: false, plRm: false };
'''
