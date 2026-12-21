"""«Vehículo y documentos» rediseñado: qué rechazó el panel, por qué, y volver a subir solo eso.

En la app es DriverVehicleDocumentsPage (lib/driver_setup.dart). La cámara y el formulario del vehículo son los de registro.py.
proto.py inserta HTML y JS en la maqueta. Aquí las llaves van normales, sin doblar.
"""
from pedidos import B, I, IF, FOR, BT, SIM, PAGE, CARD, MAIN

R, RL = '#D92D20', '#FEF2F2'
ICB = lambda ic, col, bg: f'<span style="width:42px;height:42px;flex:none;border-radius:21px;background:{bg};display:flex;align-items:center;justify-content:center"><span class="mi" style="font-size:22px;color:{col}">{ic}</span></span>'
HEAD = f'<div style="flex:none;height:56px;background:#FFFFFF;display:flex;align-items:center;gap:4px;padding:0 20px 0 6px">{BT("vdBack","width:44px;height:44px;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:center",I("arrow_back",24),"""aria-label="Volver" """)}<span style="font-size:17px;font-weight:800">Vehículo y documentos</span></div>'
BAN = '<div style="{{vdBanSt}}">' + '<span class="mi" style="font-size:28px;color:{{vdBanCo}}">{{vdBanIc}}</span><span style="flex:1;display:flex;flex-direction:column;gap:3px"><span style="font-size:17px;line-height:1.25;font-weight:800">{{vdBanT}}</span><span style="font-size:13.5px;line-height:1.4;color:#4B5563">{{vdBanS}}</span></span></div>'
FIX = FOR('vdFix', 'c', f'<div style="{CARD}padding:14px;flex:none"><div style="display:flex;align-items:center;gap:12px">' + ICB('{{c.ic}}', '{{c.co}}', '{{c.bg}}') + '<span style="flex:1;display:flex;flex-direction:column;gap:2px"><span style="font-size:16px;font-weight:800">{{c.t}}</span><span style="font-size:13px;font-weight:700;color:{{c.co}}">{{c.st}}</span></span></div><div style="margin-top:12px;padding:11px 12px;border-radius:12px;background:#F1F3F6;font-size:14px;line-height:1.4">{{c.why}}</div>'
  + BT('c.go', '{{c.btn}}', '<span class="mi" style="font-size:20px">{{c.bi}}</span>{{c.bt}}') + '</div>', 1)
ROW = FOR('vdRows', 'c', '<div style="display:flex;align-items:center;gap:12px;padding:13px 16px;border-bottom:{{c.line}}">' + ICB('{{c.ic}}', B, '#E6EEFC') + '<span style="flex:1;display:flex;flex-direction:column;gap:2px"><span style="font-size:15px;font-weight:700">{{c.t}}</span><span style="font-size:13px;line-height:1.35;color:#4B5563">{{c.s}}</span></span><span style="display:flex;flex-direction:column;align-items:flex-end">' + IF('c.has', '<span style="display:flex;align-items:center;gap:4px;font-size:13px;font-weight:700;color:{{c.co}}"><span class="mi" style="font-size:18px;color:{{c.co}}">{{c.si}}</span>{{c.st}}</span>', 'true') + IF('c.act', BT('c.go', f'min-height:44px;min-width:44px;margin:0 -8px -10px 0;padding:0 8px;border:none;background:transparent;font-size:14px;font-weight:700;color:{B}', '{{c.act}}')) + '</span></div>', 5)
H = lambda t: f'<span style="margin:22px 0 10px;font-size:16px;font-weight:800;flex:none">{t}</span>'
CHIPS = '<div style="margin-top:24px;padding:12px;border:1px dashed #9AA3B0;border-radius:16px;display:flex;flex-direction:column;gap:8px;flex:none"><span style="font-size:12px;font-weight:700;color:#4B5563">Simular: toca lo que rechaza el panel</span><div style="display:flex;flex-wrap:wrap;gap:8px">' + FOR('vdSim', 'c', BT('c.go', '{{c.sty}}', '{{c.t}}', 'aria-pressed="{{c.on}}"'), 5) + '</div></div>'
LIST = IF('vdList', f'<div style="{PAGE}">{HEAD}<div class="nosb" style="flex:1;min-height:0;overflow-y:auto;padding:16px 16px 28px;display:flex;flex-direction:column">{BAN}' + IF('vdHasFix', H('Por corregir') + '<div style="display:flex;flex-direction:column;gap:12px;flex:none">' + FIX + '</div>')
  + IF('vdHasRows', H('Tus datos') + f'<div style="{CARD}overflow:hidden;flex:none">{ROW}</div>', 'true') + CHIPS + '</div>'
  + IF('vdCan', f'<div style="flex:none;padding:12px 20px 20px;background:#FFFFFF;box-shadow:0 -4px 16px rgba(17,24,39,.06)">{BT("vdSend", MAIN, "Enviar a revisión")}</div>') + '</div>')
PUSH = IF('vdPush', f'<div style="{PAGE};background:#0B3E91;color:#FFFFFF"><div class="nosb" style="flex:1;overflow-y:auto;padding:56px 14px 24px;display:flex;flex-direction:column;gap:10px"><span style="font-size:58px;font-weight:300;text-align:center;line-height:1">9:41</span><span style="font-size:14px;text-align:center;margin:0 0 22px">Así le llega al teléfono del conductor</span>'
  + FOR('vdPu', 'c', BT('c.go', 'width:100%;border:none;border-radius:18px;background:#FFFFFF;color:#111827;padding:14px;display:flex;gap:12px;text-align:left', ICB('{{c.ic}}', B, '#E6EEFC') + '<span style="flex:1;display:flex;flex-direction:column;gap:3px"><span style="font-size:12px;color:#4B5563">Express · ahora</span><span style="font-size:15px;font-weight:800">{{c.t}}</span><span style="font-size:14px;line-height:1.4;color:#4B5563">{{c.b}}</span></span>'), 2) + '</div></div>')
HTML = PUSH + LIST
STEPS = [('vd_push','Vehículo y documentos: aviso de rechazo'),('vd_list','Corregir solo lo rechazado'),('vd_veh','Corregir el vehículo'),('vd_rev','Corrección enviada, en revisión')]

JS = r"""
    // ---- Vehículo y documentos (datos de ejemplo). Estados: ok, bad (rechazado), new (corregido sin enviar), rev (en revisión) ----
    const vdOn = st.screen === 'drvdoc', vdD = st.vd || {}, vdG = (k) => vdD[k] || 'ok', vdW = (k, x) => set({ vd: { ...vdD, [k]: x }, oToast: '' });
    const vdT = {
      idF: ['Frente del carné', 'credit_card', 'La foto está borrosa y no se lee el número.', 'el frente del carné', 'Se lee bien'],
      idB: ['Reverso del carné', 'flip', 'La foto salió cortada.', 'el reverso del carné', 'Se lee bien'],
      face: ['Foto de perfil', 'face', 'Tu cara no se ve bien. Quítate el casco y los lentes.', 'tu foto de perfil', 'La ven los pasajeros y verifica tu identidad'],
      veh: ['Vehículo', 'two_wheeler', 'En la foto no se ve la placa.', 'tu vehículo', 'Honda CB 125 · 1234ABC'],
    }, vdKs = Object.keys(vdT), vdFx = vdKs.filter((k) => ['bad', 'new'].includes(vdG(k))), vdBad = vdKs.filter((k) => vdG(k) === 'bad'), vdRev = vdKs.some((k) => vdG(k) === 'rev');
    const vdVeh = () => { const d = { sel: ['Mototaxi'], brand: 'Honda', model: 'CB 125', plate: '1234ABC', year: '2022', color: 'Azul', ph: 2 }; return { screen: 'drvreg', drS: 'veh', drEdit: true, vdEd: true, vd0: d, drD: d, drCam: '', oToast: '' }; };
    const vdOpen = (k) => k === 'veh' ? set(vdVeh()) : set({ drCam: k, drCamOk: false, oToast: '' });
    Object.assign(v, {
      vdList: vdOn && st.vdS !== 'push', vdPush: vdOn && st.vdS === 'push', vdBack: () => set({ screen: 'profile', cuSim: vdFx.length ? 3 : vdRev ? 2 : 4, oToast: '' }),
      vdWhy: vdT.veh[2], vdEdBad: !!st.vdEd && st.screen === 'drvreg' && vdFx.includes('veh'), vdEd: !!st.vdEd && st.screen === 'drvreg',
      vdHasFix: !!vdFx.length, vdHasRows: true, vdCan: vdKs.some((k) => vdG(k) === 'new'),
      vdBanT: vdBad.length ? (vdBad.length === 1 ? 'Tienes 1 cosa por corregir' : 'Tienes ' + vdBad.length + ' cosas por corregir') : vdFx.length ? 'Listo para enviar' : vdRev ? 'Tus documentos siguen en revisión' : 'Todo está aprobado',
      vdBanS: vdFx.includes('veh') || vdG('veh') === 'rev' ? 'No recibirás viajes hasta que aprobemos tu vehículo.' + (vdBad.length ? ' Lo que ya está aprobado no se vuelve a subir.' : '') : vdBad.length ? 'Corrige solo eso. Lo que ya está aprobado no se vuelve a subir.' : vdFx.length ? 'Envía la corrección para que la revisemos.' : vdRev ? 'Express te avisará si alguno necesita corrección.' : 'No tienes que hacer nada.',
      vdBanIc: vdBad.length ? 'error' : vdFx.length ? 'task_alt' : vdRev ? 'hourglass_top' : 'verified', vdBanCo: vdBad.length ? '#D92D20' : vdFx.length || vdRev ? '#0B57D0' : '#16A34A',
      vdBanSt: 'flex: none; padding: 16px; border-radius: 18px; display: flex; align-items: flex-start; gap: 12px; background: ' + (vdBad.length ? '#FEF2F2' : vdFx.length || vdRev ? '#E6EEFC' : '#ECFDF3'),
      vdFix: vdFx.map((k) => { const n = vdG(k) === 'new', c = k === 'veh'; return { t: vdT[k][0], ic: vdT[k][1], co: n ? '#0B57D0' : '#D92D20', bg: n ? '#E6EEFC' : '#FEF2F2', st: n ? (c ? 'Corregido, sin enviar' : 'Foto nueva, sin enviar') : 'Rechazado', why: 'Motivo: ' + vdT[k][2], bi: c ? 'edit' : 'photo_camera', bt: c ? 'Corregir vehículo' : n ? 'Repetir foto' : 'Tomar otra foto', go: () => vdOpen(k),
        btn: 'margin-top: 12px; width: 100%; min-height: 48px; border-radius: 14px; display: flex; align-items: center; justify-content: center; gap: 8px; font-size: 15px; font-weight: 800; border: 1px solid ' + (n ? '#A9C2F0' : '#0B57D0') + '; background: ' + (n ? '#FFFFFF' : '#0B57D0') + '; color: ' + (n ? '#0B57D0' : '#FFFFFF') }; }),
      vdRows: [...vdKs.filter((k) => !vdFx.includes(k)).map((k) => { const r = vdG(k) === 'rev'; return { t: vdT[k][0], ic: vdT[k][1], s: vdT[k][4] === 'Se lee bien' ? 'Carné de identidad' : vdT[k][4], co: r ? '#4B5563' : '#16A34A', si: r ? 'schedule' : 'check_circle', st: r ? 'En revisión' : 'Aprobado', line: '1px solid #E5E7EB', has: true, act: k === 'veh' ? 'Editar' : '', go: () => set(vdVeh()) }; }), { t: 'País y zona', ic: 'public', s: 'Trinidad · BO', co: '#111827', si: '', st: '', has: false, line: 'none', act: 'Cambiar', go: () => set(cuNote('Aquí se cambia la zona, igual que hoy. El cambio pasa a revisión.')) }],
      vdPu: vdBad.map((k) => ({ ic: vdT[k][1], t: k === 'veh' ? 'Corrige tu vehículo' : 'Corrige una fotografía', b: 'Debes actualizar ' + vdT[k][3] + '. ' + vdT[k][2], go: () => set({ vdS: 'list' }) })),
      vdSend: () => set({ vd: Object.fromEntries(vdKs.map((k) => [k, vdG(k) === 'new' ? 'rev' : vdG(k)])), ...oToast('Corrección enviada a revisión.') }),
      vdSim: [...vdKs.map((k) => { const on = vdG(k) === 'bad'; return { t: vdT[k][0], on: on ? 'true' : 'false', go: () => vdW(k, on ? 'ok' : 'bad') }; }), { t: 'Aprobar todo', on: 'false', go: () => set({ vd: {}, oToast: '' }) }].map((c) => ({ ...c, sty: 'min-height: 40px; padding: 0 13px; border-radius: 20px; font-size: 13px; font-weight: 700; border: 1px solid ' + (c.on === 'true' ? '#D92D20' : '#D1D5DB') + '; background: ' + (c.on === 'true' ? '#FEF2F2' : '#FFFFFF') + '; color: ' + (c.on === 'true' ? '#D92D20' : '#111827') })),
    });
    if (vdOn && st.drCam) Object.assign(v, { drCam: true, drUse: () => set({ drCam: '', vd: { ...vdD, [st.drCam]: 'new' } }) });
    if (v.vdEd) Object.assign(v, { drTitle: v.vdEdBad ? 'Corregir vehículo' : 'Editar vehículo', drOf: '', drBar: false, drNextTx: 'Guardar', drBack: () => set({ screen: 'drvdoc', vdEd: false, drEdit: false, oToast: '' }),
      drNext: () => { const e = st.drD === st.vd0 ? 'Corrige los datos o las fotos del vehículo.' : drErr('veh'); if (e) return drSay(e); set({ screen: 'drvdoc', vdS: 'list', vdEd: false, drEdit: false, vd: { ...vdD, veh: 'new' }, oToast: '' }); } });
    const vdZ = { ...cuJ, screen: 'drvdoc', vdS: 'list', vdEd: false, drCam: '', oToast: '' };
    Object.assign(jumps, { vd_push: { ...vdZ, vdS: 'push', vd: { idF: 'bad', veh: 'bad' } }, vd_list: { ...vdZ, vd: { idF: 'bad', face: 'bad', veh: 'bad' } }, vd_veh: { ...vdZ, vd: { veh: 'bad' }, ...vdVeh() }, vd_rev: { ...vdZ, vd: { idF: 'rev', veh: 'rev' } } });
    if (vdOn) current = v.vdPush ? 'vd_push' : vdFx.length ? 'vd_list' : 'vd_rev'; if (v.vdEd) current = 'vd_veh';
"""
