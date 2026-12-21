"""Editar perfil y verificación por WhatsApp, tal como están hoy en la app.

proto.py inserta HTML y JS en la maqueta. Aquí las llaves van normales, sin doblar.
"""
from pedidos import B, I, IF, FOR, BT, SIM, SCRIM

def flag(k, w=24, h=17):
    """Banderas dibujadas igual que _ExpressFlag de la app."""
    s = f'width:{w}px;height:{h}px;flex:none;border-radius:3px;overflow:hidden;display:block;'
    return (IF(k + '.cl', f'<span aria-hidden="true" style="{s}background:linear-gradient(#0039A6,#0039A6) left top / 42% 50% no-repeat,linear-gradient(#FFFFFF 50%,#D52B1E 50%)"></span>')
          + IF(k + '.bo', f'<span aria-hidden="true" style="{s}background:linear-gradient(#D52B1E 33.3%,#F9E300 33.3% 66.6%,#007934 66.6%)"></span>'))

BARE = 'width:100%;min-width:0;border:none;outline:none;background:transparent;padding:0;height:24px;font-family:inherit;font-size:17px;color:#111827'
LAB = 'font-size:12px;color:#4B5563'
BOX = 'min-height:60px;box-sizing:border-box;border:1px solid #D1D5DB;border-radius:14px;flex:none;'
PILL = 'flex:1;height:48px;border-radius:24px;font-size:16px;font-weight:500;'
EDIT = IF('peIs', f'''<div style="{SCRIM}align-items:center;justify-content:center;padding:24px 12px;z-index:10"><div style="position:absolute;left:12px;right:12px;top:24px;display:flex;justify-content:center">{BT('peSim', SIM, '{{peSimLabel}}')}</div>
<div role="dialog" aria-label="Editar perfil" style="width:100%;box-sizing:border-box;background:#FFFFFF;border-radius:28px;padding:24px 20px 20px;display:flex;flex-direction:column"><span style="font-size:24px;font-weight:500">Editar perfil</span>
<label style="{BOX}margin-top:16px;padding:8px 16px;display:flex;flex-direction:column;justify-content:center;gap:2px"><span style="{LAB}">Nombre completo</span><input value="{{{{peN}}}}" onInput="{{{{peTN}}}}" onChange="{{{{peTN}}}}" aria-label="Nombre completo" style="{BARE}"></label>
<div style="{BOX}margin-top:16px;display:flex;overflow:hidden">{BT('peTog', f'flex:none;border:none;background:#E6EEFC;padding:0 12px 0 14px;display:flex;align-items:center;gap:8px;font-size:17px;font-weight:500;color:{B}', flag('peCo') + '{{peCo.dial}}<span class="mi" style="font-size:18px">{{peArrow}}</span>', 'aria-label="Código de país"')}
<label style="flex:1;min-width:0;padding:8px 16px;display:flex;flex-direction:column;justify-content:center;gap:2px"><span style="{LAB}">Número de teléfono</span><input inputmode="tel" value="{{{{peP}}}}" onInput="{{{{peTP}}}}" onChange="{{{{peTP}}}}" aria-label="Número de teléfono" style="{BARE}"></label></div>
{IF('peCs', '<div style="margin-top:6px;width:236px;box-sizing:border-box;padding:6px;border:1px solid #D1D5DB;border-radius:16px;display:flex;flex-direction:column">' + FOR('peList','c', BT('c.pick','{{c.style}}', flag('c',26,18) + '<span style="flex:1;font-size:16px;color:#111827">{{c.name}}</span><span style="font-size:16px;color:#4B5563">{{c.dial}}</span>'),2) + '</div>')}
<div style="margin-top:20px;display:flex;gap:12px">{BT('peNo', PILL + f'border:1px solid #D1D5DB;background:#FFFFFF;color:{B}', 'Cancelar')}{BT('peYes', PILL + f'border:none;background:{B};color:#FFFFFF', 'Guardar')}</div></div></div>''')

WBTN = f'width:100%;min-height:48px;border:none;border-radius:24px;background:{B};color:#FFFFFF;font-size:15px;font-weight:700;display:flex;align-items:center;justify-content:center;gap:8px;'
WTX = f'min-height:44px;border:none;background:transparent;font-size:14px;font-weight:700;color:{B};display:flex;align-items:center;justify-content:center;gap:8px;'
VERIFY = IF('wvIs', f'''<div style="position:absolute;inset:0;background:#FFFFFF;font-family:Roboto,sans-serif;color:#111827;z-index:3;overflow-y:auto;display:flex;flex-direction:column;justify-content:center;padding:24px;box-sizing:border-box"><div style="position:absolute;left:0;right:0;top:24px;display:flex;justify-content:center">{BT('wvSim', SIM, '{{wvSimLabel}}')}</div>
<span class="mi" style="font-size:56px;color:#16A34A;text-align:center">verified_user</span><span style="margin-top:16px;font-size:24px;font-weight:900;text-align:center">{{{{wvTitle}}}}</span><span style="margin:10px 0 20px;font-size:14px;line-height:1.45;text-align:center">{{{{wvText}}}}</span>
{IF('wvAsk', BT('wvSend', WBTN, I('chat',20,'#FFFFFF') + 'Enviar código por WhatsApp'), 'true')}
{IF('wvSent', f'<input inputmode="numeric" maxlength="6" value="{{{{wvCode}}}}" onInput="{{{{wvType}}}}" onChange="{{{{wvType}}}}" placeholder="000000" aria-label="Código de 6 dígitos" style="width:100%;box-sizing:border-box;height:60px;border:1px solid #D1D5DB;border-radius:14px;text-align:center;font-family:inherit;font-size:28px;font-weight:900;letter-spacing:8px;color:#111827"><span style="height:10px"></span>' + BT('wvOk', WBTN, 'Verificar') + BT('wvPaste', WTX + 'margin-top:4px;', I('content_paste',18,B) + 'Pegar código copiado') + BT('wvAgain', '{{wvAgainSt}}', '{{wvAgainTx}}'))}
{IF('wvErr', '<span role="alert" style="margin-top:10px;font-size:14px;color:#D92D20;text-align:center">{{wvErr}}</span>')}
{IF('wvClose', BT('wvBack', WTX + 'margin-top:8px;', 'Cerrar'))}</div>''')

CHIP = (IF('wpOk', '<span style="align-self:center;margin-top:8px;display:flex;align-items:center;gap:6px;padding:6px 12px;border-radius:99px;background:#ECFDF3;border:1px solid #B5E1C8;color:#16A34A;font-size:13px;font-weight:700"><span class="mi" style="font-size:18px">verified</span>WhatsApp verificado</span>', 'true')
  + IF('wpNo', BT('wpGo', 'align-self:center;margin-top:8px;display:flex;align-items:center;gap:6px;min-height:34px;padding:6px 12px;border-radius:99px;background:#FDF6EC;border:1px solid #E0BE8C;color:#B26A00;font-size:13px;font-weight:700', '<span class="mi" style="font-size:18px">error_outline</span>WhatsApp sin verificar · toca para verificar')))
HTML = VERIFY + '\n' + EDIT
STEPS = [('pedit','Editar perfil'),('pverify','Verificar el número nuevo'),('pnover','Perfil con WhatsApp sin verificar')]

JS = r'''
    // ---- Editar perfil y verificación por WhatsApp (datos de ejemplo) ----
    const PEC = [{ code: 'BO', name: 'Bolivia', dial: '+591', bo: true }, { code: 'CL', name: 'Chile', dial: '+56', cl: true }];
    const pr = st.pr || { name: 'Juan Soto', dial: '+56', phone: '912345678', ok: true };
    const peD = st.peD || pr.dial, peN = st.peN === undefined ? pr.name : st.peN, peP = st.peP === undefined ? pr.phone : st.peP, peS = st.peSim || 0;
    const peShut = { peO: false, peCs: false, peN: undefined, peP: undefined, peD: '' };
    const wvS = st.wvSim || 0, wv = st.wv || { to: '+56987654321', change: true, name: pr.name, dial: '+56', phone: '987654321' };
    const wvTick = (n) => { clearTimeout(this.wvt); this.setState({ wvCd: n }); if (n > 0) this.wvt = setTimeout(() => wvTick(n - 1), 1000); };
    const wvDone = (code) => {
      if (code.length !== 6) return set({ wvEr: 'Escribe los 6 dígitos del código.' });
      if (wvS) return set({ wvEr: wvS === 1 ? 'Ese código no es correcto. Revísalo e inténtalo de nuevo.' : 'El código venció. Pide uno nuevo.' });
      clearTimeout(this.wvt); set({ screen: 'profile', wvEr: '', wvSn: false, pr: wv.change ? { name: wv.name, dial: wv.dial, phone: wv.phone, ok: true } : { ...pr, ok: true } });
    };
    Object.assign(v, {
      prName: pr.name, wpOk: pr.ok, wpNo: !pr.ok, wpGo: () => set({ screen: 'verify', wvSn: false, wvEr: '', wvC: '', wvCd: 0, wv: { to: pr.dial + pr.phone, change: false } }),
      peOpen: () => set({ ...peShut, peO: true, oToast: '' }), peIs: st.screen === 'profile' && !!st.peO, peN, peP, peTN: (e) => set({ peN: e.target.value }), peTP: (e) => set({ peP: e.target.value }),
      peCo: PEC.find((c) => c.dial === peD), peTog: () => set({ peCs: !st.peCs }), peCs: !!st.peCs, peArrow: st.peCs ? 'keyboard_arrow_up' : 'keyboard_arrow_down',
      peList: PEC.map((c) => ({ ...c, pick: () => set({ peD: c.dial, peCs: false }), style: 'height: 52px; border: none; border-radius: 12px; padding: 0 12px; display: flex; align-items: center; gap: 12px; text-align: left; font-family: inherit; cursor: pointer; background: ' + (c.dial === peD ? '#E6EEFC' : 'transparent') })),
      peSim: () => set({ peSim: peS ? 0 : 1 }), peSimLabel: peS ? 'Simular: número ya usado ›' : 'Simular: número libre ›', peNo: () => set(peShut),
      // Igual que la app: la ventana se cierra al guardar y los errores salen abajo.
      peYes: () => { const name = peN.trim(), phone = peP.replace(/[\s()-]/g, '').replace(/^0+/, ''), all = peD + phone;
        if (!name || !/^\+[0-9]{7,15}$/.test(all)) return set({ ...peShut, ...oToast('Escribe un nombre y un teléfono válidos.') });
        if (all === pr.dial + pr.phone) return set({ ...peShut, pr: { ...pr, name } });
        if (peS) return set({ ...peShut, ...oToast('Este número de teléfono ya está registrado en otra cuenta. Usa otro número o entra con tu cuenta existente.') });
        set({ ...peShut, screen: 'verify', wvSn: false, wvEr: '', wvC: '', wvCd: 0, wv: { to: all, change: true, name, dial: peD, phone } }); },
      wvIs: st.screen === 'verify', wvTitle: wv.change ? 'Verifica tu nuevo número' : 'Verifica tu WhatsApp', wvAsk: !st.wvSn, wvSent: !!st.wvSn, wvErr: st.wvEr || '', wvCode: st.wvC || '',
      wvText: st.wvSn ? 'Te enviamos un código de 6 dígitos por WhatsApp al ' + wv.to + '.' : wv.change ? 'Para cambiar tu número, confirma que ' + wv.to + ' es tu WhatsApp. Te enviaremos un código.' : 'Para tu seguridad y la de tus viajes, confirma que ' + wv.to + ' es tu número de WhatsApp. Te enviaremos un código.',
      wvSend: () => { set({ wvSn: true, wvEr: '', wvC: '' }); wvTick(45); }, wvType: (e) => { const c = e.target.value.replace(/\D/g, '').slice(0, 6); if (c === (st.wvC || '')) return; set({ wvC: c, wvEr: '' }); if (c.length === 6) wvDone(c); }, wvOk: () => wvDone(st.wvC || ''), wvPaste: () => { set({ wvC: '482913' }); wvDone('482913'); },
      wvAgain: () => { if (!st.wvCd) { set({ wvEr: '', wvC: '' }); wvTick(45); } }, wvAgainTx: st.wvCd ? 'Pedir otro código en ' + st.wvCd + ' s' : 'Pedir otro código', wvAgainSt: 'min-height: 44px; border: none; background: transparent; font-family: inherit; font-size: 14px; font-weight: 700; cursor: pointer; color: ' + (st.wvCd ? '#6B7280' : '#0B57D0'),
      wvClose: wv.change, wvBack: () => { clearTimeout(this.wvt); set({ screen: 'profile', wvSn: false, wvEr: '' }); }, wvSim: () => set({ wvSim: (wvS + 1) % 3, wvEr: '' }), wvSimLabel: ['Simular: código correcto ›', 'Simular: código incorrecto ›', 'Simular: código vencido ›'][wvS],
    });
    jumps.profile = { ...jumps.profile, ...peShut, oToast: '', pr: undefined };
    Object.assign(jumps, { pedit: { ...spZ, ...peShut, screen: 'profile', peO: true, peSim: 0, pr: undefined }, pverify: { ...spZ, ...peShut, screen: 'verify', wv: undefined, wvSn: false, wvEr: '', wvC: '', wvSim: 0, pr: undefined }, pnover: { ...spZ, ...peShut, screen: 'profile', pr: { ...pr, ok: false } } });
    if (st.screen === 'profile') current = st.peO ? 'pedit' : pr.ok ? 'profile' : 'pnover';
    if (st.screen === 'verify') current = 'pverify';
'''
