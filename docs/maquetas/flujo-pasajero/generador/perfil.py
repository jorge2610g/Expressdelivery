"""Editar perfil, foto y verificación por WhatsApp (con las mejoras aprobadas en D17).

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
{IF('peErr', '<span role="alert" style="margin-top:12px;font-size:14px;line-height:1.4;color:#D92D20">{{peErr}}</span>')}<div style="margin-top:20px;display:flex;gap:12px">{BT('peNo', PILL + f'border:1px solid #D1D5DB;background:#FFFFFF;color:{B}', 'Cancelar')}{BT('peYes', PILL + f'border:none;background:{B};color:#FFFFFF', 'Guardar')}</div></div></div>''')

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
# Foto de ejemplo dibujada: en la app es la foto real del pasajero.
FACE = '<svg viewBox="0 0 86 86" width="100%" height="100%" preserveAspectRatio="xMidYMid slice" role="img" aria-label="Foto de Juan Soto" style="display:block"><rect width="86" height="86" fill="#A9C2F0"/><path d="M10 86c2-20 16-26 33-26s31 6 33 26z" fill="#0B3E91"/><rect x="36" y="48" width="14" height="17" rx="7" fill="#D9A07A"/><ellipse cx="43" cy="37" rx="16" ry="19" fill="#E8B48F"/><path d="M26 35c-2-17 8-23 18-23s18 7 16 23c-3-8-8-11-17-11s-14 3-17 11z" fill="#3B2A20"/><circle cx="37" cy="38" r="1.8" fill="#111827"/><circle cx="49" cy="38" r="1.8" fill="#111827"/><path d="M37 46q6 5 12 0" stroke="#111827" stroke-width="1.8" fill="none" stroke-linecap="round"/></svg>'
AVATAR = BT('phOpen', 'position:relative;align-self:center;width:86px;height:86px;border:none;background:transparent;padding:0;flex:none',
  '<span style="width:86px;height:86px;border-radius:43px;overflow:hidden;background:#E6EEFC;display:flex;align-items:center;justify-content:center">' + IF('phHas', FACE) + IF('phNone', f'<span class="mi" style="font-size:46px;color:{B}">person</span>', 'true')
  + f'</span><span style="position:absolute;right:-2px;bottom:-2px;width:28px;height:28px;border-radius:14px;background:{B};border:2px solid #FFFFFF;box-sizing:content-box;display:flex;align-items:center;justify-content:center"><span class="mi" style="font-size:16px;color:#FFFFFF">photo_camera</span></span>', 'aria-label="Cambiar foto de perfil"')
# Cara dibujada: lo que se debe rechazar.
DRAW = '<svg viewBox="0 0 86 86" width="100%" height="100%" preserveAspectRatio="xMidYMid slice" role="img" aria-label="Un dibujo" style="display:block"><rect width="86" height="86" fill="#FFFFFF"/><g fill="none" stroke="#111827" stroke-width="2" stroke-linecap="round"><circle cx="43" cy="40" r="19"/><path d="M34 46q9 9 18 0M43 59v27M43 70l-16 9M43 70l16 9"/></g><circle cx="36" cy="36" r="2.4" fill="#111827"/><circle cx="50" cy="36" r="2.4" fill="#111827"/></svg>'
# Otra persona real: en la selfie del día no coincide con la foto de perfil.
OTHER = FACE.replace('#3B2A20', '#B45309').replace('#A9C2F0', '#D1D5DB').replace('#0B3E91', '#16A34A').replace('Foto de Juan Soto', 'Otra persona')
WHO = IF('phReal', FACE) + IF('phDraw', DRAW) + IF('phOther', OTHER)
PSIM = '<div style="position:absolute;left:0;right:0;top:12px;display:flex;justify-content:center;z-index:2">' + BT('phSim', SIM, '{{phSimLabel}}') + '</div>'
def head(color, title='Foto de perfil'):
    return f'<div style="display:flex;align-items:center;flex:none;height:52px;margin-top:42px;padding:0 4px">' + BT('phBack', 'width:48px;height:48px;border:none;background:transparent;display:flex;align-items:center;justify-content:center', I('arrow_back',24,color), 'aria-label="Volver"') + f'<span style="flex:1;text-align:center;font-size:20px;font-weight:700;color:{color}">{title}</span><span style="width:48px"></span></div>'
def tip(icon, tx): return f'<div style="display:flex;align-items:center;gap:16px;padding:9px 0"><span class="mio" style="font-size:26px;color:{B}">{icon}</span><span style="font-size:17px">{tx}</span></div>'
def ctip(icon, tx): return f'<span style="display:flex;align-items:center;gap:8px;font-size:15px;color:#FFFFFF"><span class="mio" style="font-size:20px">{icon}</span>{tx}</span>'
FULL = 'position:absolute;inset:0;font-family:Roboto,sans-serif;z-index:3;display:flex;flex-direction:column;box-sizing:border-box;'
OUTL = f'border:1px solid #D1D5DB;background:#FFFFFF;color:{B};height:52px;border-radius:26px;font-size:17px;font-weight:700;'
FILL = f'border:none;background:{B};color:#FFFFFF;height:52px;border-radius:26px;font-size:17px;font-weight:700;'
def result(icon, color, title, text, yes):
    return f'<div style="flex:1;display:flex;flex-direction:column;justify-content:center;padding:24px"><span class="mi" style="font-size:56px;color:{color};text-align:center">{icon}</span><span role="alert" style="margin-top:16px;font-size:24px;line-height:1.2;font-weight:900;text-align:center">{title}</span><span style="margin:10px 0 24px;font-size:16px;line-height:1.45;text-align:center;color:#4B5563">{text}</span>{yes}' + BT('phClose', WTX + 'margin-top:8px;font-size:15px;', 'Cerrar') + '</div>'
ASK = IF('phAsk', f'''<div style="{FULL}background:#FFFFFF;color:#111827">{head('#111827','')}<div style="flex:1;display:flex;flex-direction:column;justify-content:center;padding:0 24px"><span style="align-self:center;width:112px;height:112px;border-radius:56px;background:#E6EEFC;display:flex;align-items:center;justify-content:center"><span class="mi" style="font-size:56px;color:{B}">{{{{vfIcon}}}}</span></span>
<span style="margin-top:22px;font-size:24px;line-height:1.2;font-weight:900;text-align:center">{{{{vfTitle}}}}</span><span style="margin-top:10px;font-size:16.5px;line-height:1.45;color:#4B5563;text-align:center">{{{{vfText}}}}</span></div>
<div style="padding:0 24px 24px;display:flex;flex-direction:column;gap:6px">{IF('vfTerms', '<span style="margin-bottom:8px;font-size:13px;line-height:1.4;color:#6B7280;text-align:center">Al continuar aceptas los términos y condiciones y el uso de tu foto para esta verificación.</span>')}{BT('vfGo', FILL, 'Tomar selfie')}{BT('phClose', WTX + 'font-size:15px;', 'Ahora no')}</div></div>''')
PHOTO = (ASK + IF('phPrep', f'''<div style="{FULL}background:#FFFFFF;color:#111827">{head('#111827','')}<div style="flex:1;overflow-y:auto;padding:8px 24px 16px;display:flex;flex-direction:column;align-items:center">
<svg viewBox="0 0 150 170" width="150" height="170" aria-hidden="true" style="flex:none"><rect x="30" y="4" width="90" height="162" rx="16" fill="#F1F3F6" stroke="{B}" stroke-width="3"/><ellipse cx="75" cy="82" rx="31" ry="41" fill="#FFFFFF" stroke="#16A34A" stroke-width="4"/><circle cx="75" cy="72" r="12" fill="#A9C2F0"/><path d="M54 108c2-14 11-19 21-19s19 5 21 19c-6 9-13 14-21 14s-15-5-21-14z" fill="#A9C2F0"/><circle cx="75" cy="148" r="7" fill="{B}"/></svg>
<span style="margin-top:14px;font-size:24px;font-weight:800;text-align:center">Prepárate para la cámara</span><span style="margin:8px 0 24px;font-size:16.5px;color:#4B5563;text-align:center">Vas a tomarte una foto de frente.</span><div style="width:100%">{tip('wb_sunny','Busca un lugar con buena luz')}{tip('face_retouching_off','Quítate gafas y gorra')}{tip('sentiment_satisfied_alt','No cubras tu cara')}</div></div>
<div style="padding:0 24px 24px;display:flex">{BT('phCam', 'flex:1;' + FILL, 'Continuar')}</div></div>''')
 + IF('phShoot', f'''<div style="{FULL}background:#000000;color:#FFFFFF">{PSIM}{head('#FFFFFF')}
<div style="flex:1;min-height:0;position:relative;overflow:hidden;background:#15151A"><div style="position:absolute;inset:0;display:flex;justify-content:center"><div style="width:100%;height:100%">{WHO}</div></div>
<div style="position:absolute;left:50%;top:50%;width:248px;height:322px;transform:translate(-50%,-50%);border-radius:50%;box-sizing:border-box;border:4px solid {{{{phRing}}}};box-shadow:0 0 0 900px rgba(0,0,0,.55)"></div>
<div style="position:absolute;top:8px;left:12px;right:12px;display:flex;justify-content:center"><div style="padding:8px 14px;border-radius:14px;background:rgba(20,20,26,.7);display:flex;flex-wrap:wrap;justify-content:center;gap:4px 18px">{ctip('wb_sunny','Buena luz')}{ctip('face_retouching_off','Sin gafas ni gorra')}</div></div>
<div style="position:absolute;bottom:8px;left:12px;right:12px;display:flex;justify-content:center"><span role="status" style="padding:8px 14px;border-radius:14px;background:rgba(20,20,26,.8);font-size:18px;font-weight:700;text-align:center">{{{{phMsg}}}}</span></div></div>
<div style="flex:none;padding:10px 20px 24px;display:flex;justify-content:center">{BT('phSnap', '{{phSnapSt}}', '<span class="mi" style="font-size:30px;color:{{phSnapIc}}">photo_camera</span>', 'aria-label="Tomar foto"')}</div></div>''')
 + IF('phRev', f'''<div style="{FULL}background:#FFFFFF;color:#111827">{head('#111827')}<div style="flex:1;min-height:0;padding:4px 16px 24px;display:flex;flex-direction:column"><span style="font-size:22px;font-weight:800;text-align:center">¿Se ve bien tu cara?</span>
<div style="margin-top:12px;flex:1;min-height:0;box-sizing:border-box;border:1px solid #D1D5DB;border-radius:18px;background:#F1F3F6;display:flex;align-items:center;justify-content:center"><div style="width:270px;height:350px;border-radius:50%;overflow:hidden">{WHO}</div></div>
<div style="margin-top:14px;display:flex;gap:10px">{BT('phCam', 'flex:10;' + OUTL, 'Repetir')}{BT('phUse', 'flex:14;' + FILL, 'Usar esta foto')}</div></div></div>''')
 + IF('phCheck', f'''<div style="{FULL}background:#FFFFFF;color:#111827;align-items:center;justify-content:center;padding:24px"><div style="position:relative;width:152px;height:152px;display:flex;align-items:center;justify-content:center"><svg viewBox="0 0 152 152" width="152" height="152" aria-hidden="true" style="position:absolute;inset:0"><circle cx="76" cy="76" r="72" fill="none" stroke="#E6EEFC" stroke-width="6"/><circle cx="76" cy="76" r="72" fill="none" stroke="{B}" stroke-width="6" stroke-linecap="round" stroke-dasharray="110 343"><animateTransform attributeName="transform" type="rotate" from="0 76 76" to="360 76 76" dur="1s" repeatCount="indefinite"/></circle></svg><div style="width:128px;height:128px;border-radius:64px;overflow:hidden">{WHO}</div></div>
<span role="status" style="margin-top:24px;font-size:24px;font-weight:900;text-align:center">Comprobando tu foto…</span><span style="margin-top:10px;font-size:16px;line-height:1.45;text-align:center;color:#4B5563">{{{{phChkTx}}}}</span></div>''')
 + IF('phNo', f'''<div style="{FULL}background:#FFFFFF;color:#111827">{result('no_accounts','#D92D20','{{phNoTitle}}','{{phWhy}}{{phKeep}}', BT('phCam', FILL, 'Tomar otra foto'))}</div>''')
 + IF('phFail', f'''<div style="{FULL}background:#FFFFFF;color:#111827">{result('cloud_off','#F79009','No pudimos comprobar tu foto','{{phFailTx}}', BT('phUse', FILL, 'Reintentar') + IF('vfFirst', BT('vfSkip', OUTL + 'margin-top:10px;', 'Pedir mi viaje sin foto')))}</div>''')
 + IF('phWait', f'''<div role="status" style="{FULL}background:#FFFFFF;color:#111827;justify-content:center;padding:24px"><span class="mi" style="font-size:56px;color:{B};text-align:center">hourglass_top</span><span style="margin-top:16px;font-size:24px;line-height:1.2;font-weight:900;text-align:center">Tu foto quedó en revisión</span><span style="margin:10px 0 24px;font-size:16px;line-height:1.45;text-align:center;color:#4B5563">No se parece a tu foto anterior, así que la revisa una persona de Express. Mientras tanto sigue tu foto de siempre.</span>{BT('phClose', FILL, 'Entendido')}</div>'''))
HTML = VERIFY + '\n' + EDIT + '\n' + PHOTO
STEPS = [('pedit','Editar perfil'),('pverify','Verificar el número nuevo'),('pphoto','Poner la foto de perfil'),('pphotono','Foto rechazada: no es una persona real'),('pphotorev','La foto nueva no se parece a la anterior: queda en revisión'),('pnover','Perfil con WhatsApp sin verificar'),('vfirst','Primer viaje sin foto: la selfie queda de foto de perfil'),('vdaily','Selfie del día: se compara con la foto de perfil'),('vdailyno','Selfie del día: no es la misma persona')]

JS = r'''
    // ---- Editar perfil y verificación por WhatsApp (datos de ejemplo) ----
    const PEC = [{ code: 'BO', name: 'Bolivia', dial: '+591', bo: true }, { code: 'CL', name: 'Chile', dial: '+56', cl: true }];
    const pr = st.pr || { name: 'Juan Soto', dial: '+56', phone: '912345678', ok: true };
    const peD = st.peD || pr.dial, peN = st.peN === undefined ? pr.name : st.peN, peP = st.peP === undefined ? pr.phone : st.peP, peS = st.peSim || 0;
    const peShut = { peO: false, peCs: false, peN: undefined, peP: undefined, peD: '', peEr: '' };
    const ph = st.screen === 'photo' ? st.phS || 'prep' : '', phW = st.phSim || 0, vf = st.screen === 'photo' ? st.vf || '' : '', phEnd = () => { clearTimeout(this.pht); set(vf ? { screen: 'pickup', vf: '' } : { screen: 'profile' }); };
    // Verificación antes de pedir: al terminar sigue buscando conductor.
    const vfRide = (more) => { this.setState({ vf: '', ...more }); v.confirmPickup(); };
    const wvS = st.wvSim || 0, wv = st.wv || { to: '+56987654321', change: true, dial: '+56', phone: '987654321' };
    const wvTick = (n) => { clearTimeout(this.wvt); this.setState({ wvCd: n }); if (n > 0) this.wvt = setTimeout(() => wvTick(n - 1), 1000); };
    const wvDone = (code) => {
      if (code.length !== 6) return set({ wvEr: 'Escribe los 6 dígitos del código.' });
      if (wvS) return set({ wvEr: wvS === 1 ? 'Ese código no es correcto. Revísalo e inténtalo de nuevo.' : 'El código venció. Pide uno nuevo.' });
      clearTimeout(this.wvt); set({ screen: 'profile', wvEr: '', wvSn: false, ...oToast(wv.change ? 'Perfil actualizado.' : 'WhatsApp verificado.'), pr: wv.change ? { ...pr, dial: wv.dial, phone: wv.phone, ok: true } : { ...pr, ok: true } });
    };
    Object.assign(v, {
      prName: pr.name, wpOk: pr.ok, wpNo: !pr.ok, wpGo: () => set({ screen: 'verify', wvSn: false, wvEr: '', wvC: '', wvCd: 0, wv: { to: pr.dial + pr.phone, change: false } }),
      peOpen: () => set({ ...peShut, peO: true, oToast: '' }), peIs: st.screen === 'profile' && !!st.peO, peN, peP, peErr: st.peEr || '', peTN: (e) => set({ peN: e.target.value, peEr: '' }), peTP: (e) => set({ peP: e.target.value, peEr: '' }),
      phHas: !!pr.photo, phNone: !pr.photo, phOpen: () => set({ ...peShut, vf: '', screen: 'photo', phS: 'prep', oToast: '' }), phClose: phEnd,
      phPrep: ph === 'prep', phShoot: ph === 'cam', phRev: ph === 'rev', phCheck: ph === 'check', phNo: ph === 'no', phFail: ph === 'fail', phWait: ph === 'wait',
      phReal: phW === 0 || phW === 3, phDraw: phW === 1 && vf !== 'daily', phOther: (phW === 1 && vf === 'daily') || phW === 4, phBack: () => ph === 'rev' ? set({ phS: 'cam' }) : vf && (ph === 'prep' || ph === 'cam') ? set({ phS: 'ask' }) : phEnd(),
      phAsk: ph === 'ask', vfFirst: vf === 'first', vfTerms: vf === 'first', vfGo: () => set({ phS: 'prep' }), vfSkip: () => vfRide({}),
      vfIcon: vf === 'daily' ? 'face' : 'add_a_photo', vfTitle: vf === 'daily' ? 'Selfie de hoy' : 'Tómate una selfie para tu primer viaje',
      vfText: vf === 'daily' ? 'Para tu seguridad, toma una selfie rápida antes de pedir tu viaje. Tu foto de perfil no cambia.' : 'Comprobamos que eres una persona real y queda como tu foto de perfil. No necesitas tu carnet.',
      phChkTx: vf === 'daily' ? 'Revisamos que seas tú. Tarda unos segundos.' : 'Revisamos que sea una persona real. Tarda unos segundos.', phKeep: vf === 'first' ? '' : ' Tu foto de perfil no cambió.',
      phNoTitle: vf === 'daily' ? 'No pudimos confirmar que eres tú' : 'No aceptamos esta foto', phFailTx: vf === 'first' ? 'Reintenta, o pide tu viaje y te la pedimos la próxima vez.' : 'Intenta de nuevo en unos minutos. Tu foto de perfil no cambió.', phCam: () => set({ phS: 'cam' }), phSnap: () => set({ phS: 'rev' }),
      phSim: () => set({ phSim: (phW + 1) % (vf ? 4 : 5) }), phSimLabel: [vf === 'daily' ? 'Simular: la misma persona ›' : 'Simular: persona real ›', vf === 'daily' ? 'Simular: otra persona ›' : 'Simular: un dibujo ›', 'Simular: sin cara ›', 'Simular: falla el servicio ›', 'Simular: otra persona ›'][phW],
      phMsg: phW === 2 ? 'Coloca tu cara dentro del óvalo' : 'Perfecto, toma la foto', phRing: phW === 2 ? '#FFFFFF' : '#16A34A', phSnapIc: phW === 2 ? '#111827' : '#FFFFFF',
      phSnapSt: 'width: 72px; height: 72px; box-sizing: border-box; border-radius: 36px; cursor: pointer; display: flex; align-items: center; justify-content: center; border: 5px solid rgba(255,255,255,.35); background: ' + (phW === 2 ? '#FFFFFF' : '#16A34A'),
      phWhy: phW === 2 ? 'No vemos tu cara en la foto.' : vf === 'daily' ? 'La cara no coincide con tu foto de perfil.' : 'Tiene que ser una foto tuya, tomada en el momento. No sirven dibujos ni fotos de otra foto.',
      phUse: () => { clearTimeout(this.pht); set({ phS: 'check' }); this.pht = setTimeout(() => { if (this.state.screen !== 'photo' || this.state.phS !== 'check') return;
        // Selfie del día: si el servicio falla no se corta el viaje, como hoy.
        if (vf === 'daily' && (phW === 0 || phW === 3)) return vfRide({});
        if (vf === 'first' && phW === 0) return vfRide({ pr: { ...pr, photo: true }, ...oToast('Foto de perfil guardada.') });
        if (phW === 0) return this.setState({ screen: 'profile', pr: { ...pr, photo: true }, ...oToast('Foto actualizada.') });
        this.setState({ phS: phW === 3 ? 'fail' : phW === 4 ? 'wait' : 'no' }); }, 2200); },
      peCo: PEC.find((c) => c.dial === peD), peTog: () => set({ peCs: !st.peCs }), peCs: !!st.peCs, peArrow: st.peCs ? 'keyboard_arrow_up' : 'keyboard_arrow_down',
      peList: PEC.map((c) => ({ ...c, pick: () => set({ peD: c.dial, peCs: false, peEr: '' }), style: 'height: 52px; border: none; border-radius: 12px; padding: 0 12px; display: flex; align-items: center; gap: 12px; text-align: left; font-family: inherit; cursor: pointer; background: ' + (c.dial === peD ? '#E6EEFC' : 'transparent') })),
      peSim: () => set({ peSim: peS ? 0 : 1, peEr: '' }), peSimLabel: peS ? 'Simular: número ya usado ›' : 'Simular: número libre ›', peNo: () => set(peShut),
      // D17: los errores salen dentro de la ventana, sin cerrarla; el nombre se guarda aunque el número quede sin verificar.
      peYes: () => { const name = peN.trim(), phone = peP.replace(/[\s()-]/g, '').replace(/^0+/, ''), all = peD + phone;
        if (!name || !/^\+[0-9]{7,15}$/.test(all)) return set({ peEr: 'Escribe un nombre y un teléfono válidos.' });
        if (all === pr.dial + pr.phone) return set({ ...peShut, pr: { ...pr, name }, ...(name === pr.name ? {} : oToast('Perfil actualizado.')) });
        if (peS) return set({ peEr: 'Este número de teléfono ya está registrado en otra cuenta. Usa otro número o entra con tu cuenta existente.' });
        set({ ...peShut, screen: 'verify', wvSn: false, wvEr: '', wvC: '', wvCd: 0, pr: { ...pr, name }, wv: { to: all, change: true, named: name !== pr.name, dial: peD, phone } }); },
      wvIs: st.screen === 'verify', wvTitle: wv.change ? 'Verifica tu nuevo número' : 'Verifica tu WhatsApp', wvAsk: !st.wvSn, wvSent: !!st.wvSn, wvErr: st.wvEr || '', wvCode: st.wvC || '',
      wvText: st.wvSn ? 'Te enviamos un código de 6 dígitos por WhatsApp al ' + wv.to + '.' : wv.change ? 'Para cambiar tu número, confirma que ' + wv.to + ' es tu WhatsApp. Te enviaremos un código.' : 'Para tu seguridad y la de tus viajes, confirma que ' + wv.to + ' es tu número de WhatsApp. Te enviaremos un código.',
      wvSend: () => { set({ wvSn: true, wvEr: '', wvC: '' }); wvTick(45); }, wvType: (e) => { const c = e.target.value.replace(/\D/g, '').slice(0, 6); if (c === (st.wvC || '')) return; set({ wvC: c, wvEr: '' }); if (c.length === 6) wvDone(c); }, wvOk: () => wvDone(st.wvC || ''), wvPaste: () => { set({ wvC: '482913' }); wvDone('482913'); },
      wvAgain: () => { if (!st.wvCd) { set({ wvEr: '', wvC: '' }); wvTick(45); } }, wvAgainTx: st.wvCd ? 'Pedir otro código en ' + st.wvCd + ' s' : 'Pedir otro código', wvAgainSt: 'min-height: 44px; border: none; background: transparent; font-family: inherit; font-size: 14px; font-weight: 700; cursor: pointer; color: ' + (st.wvCd ? '#6B7280' : '#0B57D0'),
      wvClose: wv.change, wvBack: () => { clearTimeout(this.wvt); set({ screen: 'profile', wvSn: false, wvEr: '', ...oToast(wv.named ? 'Nombre actualizado. Tu número sigue siendo el mismo.' : 'Tu número sigue siendo el mismo.') }); }, wvSim: () => set({ wvSim: (wvS + 1) % 3, wvEr: '' }), wvSimLabel: ['Simular: código correcto ›', 'Simular: código incorrecto ›', 'Simular: código vencido ›'][wvS],
    });
    jumps.profile = { ...jumps.profile, ...peShut, oToast: '', pr: undefined };
    Object.assign(jumps, { pedit: { ...spZ, ...peShut, screen: 'profile', peO: true, peSim: 0, pr: undefined }, pverify: { ...spZ, ...peShut, screen: 'verify', wv: undefined, wvSn: false, wvEr: '', wvC: '', wvSim: 0, pr: undefined }, pphoto: { ...spZ, ...peShut, screen: 'photo', phS: 'prep', phSim: 0, pr: undefined }, pphotono: { ...spZ, ...peShut, screen: 'photo', phS: 'no', phSim: 1, pr: undefined }, pnover: { ...spZ, ...peShut, screen: 'profile', pr: { ...pr, ok: false } } });
    Object.assign(jumps.pphoto, { vf: '' }); Object.assign(jumps.pphotono, { vf: '' });
    jumps.pphotorev = { ...jumps.pphoto, phS: 'wait', phSim: 4, pr: { ...pr, photo: true } };
    const vfJ = { ...jumps.pickup, ...spZ, ...peShut, screen: 'photo', phS: 'ask', phSim: 0, when: 'Ahora' };
    Object.assign(jumps, { vfirst: { ...vfJ, vf: 'first', pr: undefined }, vdaily: { ...vfJ, vf: 'daily', pr: { ...pr, photo: true } }, vdailyno: { ...vfJ, vf: 'daily', phS: 'no', phSim: 1, pr: { ...pr, photo: true } } });
    if (st.screen === 'profile') current = st.peO ? 'pedit' : pr.ok ? 'profile' : 'pnover';
    if (ph) current = vf === 'first' ? 'vfirst' : vf === 'daily' ? (ph === 'no' ? 'vdailyno' : 'vdaily') : ph === 'no' ? 'pphotono' : ph === 'wait' ? 'pphotorev' : 'pphoto';
    if (st.screen === 'verify') current = 'pverify';
'''
