"""Llamada privada con el teléfono bloqueado y en segundo plano. La usan la maqueta del pasajero y la del conductor.

La pantalla de llamada es la de la app (lib/express_call_page.dart): mismos textos, colores y medidas.
Con el teléfono bloqueado se contesta sin desbloquear. Los permisos se piden cuando hacen falta: notificaciones y pantalla
bloqueada al empezar el viaje, y el micrófono la primera vez que se contesta.
proto.py inserta HTML, STEPS y JS. Aquí las llaves van normales, sin doblar.
"""
from pedidos import B, I, IF, BT, SIM

RED, GREEN, INK, MUT = '#DC2626', '#16A34A', '#111827', '#4B5563'

def action(handler, icon, label, bg, fg='#FFFFFF', size=72):
    return BT(handler, 'width:72px;border:none;background:transparent;padding:0;display:flex;flex-direction:column;align-items:center;gap:10px;color:#FFFFFF;font-family:Roboto,sans-serif',
              f'<span style="width:{size}px;height:{size}px;border-radius:{size // 2}px;background:{bg};display:flex;align-items:center;justify-content:center"><span class="mi" aria-hidden="true" style="font-size:32px;color:{fg}">{icon}</span></span>'
              f'<span style="font-size:14px;line-height:1.25;font-weight:600;text-align:center">{label}</span>')

# ---- Cuadros de permiso de Android (los dibuja el teléfono) ----
def system(cond, icon, title, options):
    return IF(cond, '<div style="position:absolute;inset:0;z-index:40;background:rgba(17,24,39,.55);display:flex;align-items:center;justify-content:center;padding:24px;box-sizing:border-box;font-family:Roboto,sans-serif">'
        + f'<div role="dialog" aria-label="{title}" style="width:100%;background:#FFFFFF;color:{INK};border-radius:28px;padding:22px 18px 18px;display:flex;flex-direction:column;gap:8px">'
        + f'<span class="mi" aria-hidden="true" style="align-self:center;font-size:30px;color:{B}">{icon}</span>'
        + f'<span style="margin-bottom:8px;font-size:18px;line-height:1.35;text-align:center;text-wrap:balance">{title}</span>'
        + ''.join(BT(h, 'min-height:48px;border:none;border-radius:14px;background:#E6EEFC;color:#0B3E91;font-size:15px;font-weight:700', t) for h, t in options)
        + '</div></div>')
NOTIF = system('callNotif', 'notifications', '¿Permitir que Express te envíe notificaciones?', [('callNotifDone', 'Permitir'), ('callNotifDone', 'No permitir')])
MIC = system('callMic', 'mic', '¿Permitir que Express grabe audio?', [('callMicWhile', 'Mientras la app está en uso'), ('callMicOnce', 'Solo esta vez'), ('callMicNo', 'No permitir')])

# ---- Pantalla de llamada («Noche»): entrante y en llamada ----
SCREEN = IF('callScr', '<div role="dialog" aria-label="Llamada de voz de Express" style="position:absolute;inset:0;z-index:30;box-sizing:border-box;padding:0 24px 40px;background:linear-gradient(180deg,#0F1A33,#0A1020);color:#FFFFFF;font-family:Roboto,sans-serif;display:flex;flex-direction:column;align-items:center;justify-content:space-between">'
    + '<div style="display:flex;flex-direction:column;align-items:center">'
    + IF('callLocked', '<span style="padding-top:44px;font-size:64px;line-height:1.05;font-weight:400">14:32</span><span style="font-size:15px;color:#CFD6E2">martes, 22 de diciembre</span>')
    + '<span style="{{callTopSt}}">EXPRESS · LLAMADA DE VOZ</span></div>'
    + '<div style="display:flex;flex-direction:column;align-items:center;width:100%">'
    + '<span aria-hidden="true" style="width:132px;height:132px;border-radius:66px;background:#2358E0;box-shadow:0 0 0 10px rgba(47,107,255,.16),0 14px 42px rgba(0,0,0,.4);display:flex;align-items:center;justify-content:center;font-size:55px;font-weight:700">{{callIni}}</span>'
    + '<span style="margin-top:28px;max-width:100%;overflow:hidden;white-space:nowrap;text-overflow:ellipsis;font-size:26px;font-weight:700">{{callName}}</span>'
    + '<span style="margin-top:10px;font-size:17px;color:#9FB3DA">{{callStatus}}</span>'
    + '<span style="margin-top:12px;height:32px;font-size:26px;letter-spacing:2px;font-variant-numeric:tabular-nums">{{callClock}}</span></div>'
    + '<div style="display:flex;justify-content:center;align-items:flex-start;gap:40px">'
    + IF('callRinging', action('callReject', 'call_end', 'Rechazar', RED) + action('callAccept', 'call', 'Contestar', GREEN))
    + IF('callTalking', IF('callMicOn', action('callMute', 'mic', 'Silenciar', 'rgba(255,255,255,.14)', size=64), 'true')
                      + IF('callMicOff', action('callMute', 'mic_off', 'Activar mic.', '#FFFFFF', '#0F1A33', 64))
                      + IF('callSpkOff', action('callSpeaker', 'volume_up', 'Altavoz', 'rgba(255,255,255,.14)', size=64), 'true')
                      + IF('callSpkOn', action('callSpeaker', 'volume_up', 'Altavoz', '#FFFFFF', '#0F1A33', 64))
                      + action('callHang', 'call_end', 'Colgar', RED))
    + '</div>'
    + IF('callCanLeave', BT('callLeave', 'position:absolute;right:14px;top:14px;' + SIM, 'Simular: salir de la app'))
    + '</div>')

# ---- Otra app abierta: avisos de Android arriba ----
_bar = lambda w, c='#D1D5DB': f'<span style="width:{w};height:12px;border-radius:6px;background:{c}"></span>'
_OTHER = ('<div aria-hidden="true" style="position:absolute;inset:0;background:#F1F3F6;padding:52px 18px 0;box-sizing:border-box;display:flex;flex-direction:column;gap:16px"><span style="font-size:14px;font-weight:700;color:#4B5563">Otra aplicación abierta</span>'
    + f'<div style="border-radius:18px;background:#FFFFFF;padding:16px;display:flex;gap:12px;align-items:center"><span style="width:46px;height:46px;border-radius:23px;background:#E5E7EB"></span><span style="flex:1;display:flex;flex-direction:column;gap:8px">{_bar("70%")}{_bar("45%", "#E5E7EB")}</span></div>' * 6 + '</div>')
_STATUS = f'<div aria-hidden="true" style="position:absolute;left:24px;right:24px;top:14px;display:flex;justify-content:space-between;font-size:14px;font-weight:700;color:{INK}"><span>14:32</span><span class="mi" style="font-size:17px">signal_cellular_alt</span></div>'
_CARD = f'position:absolute;left:10px;right:10px;top:44px;box-sizing:border-box;border-radius:24px;background:#FFFFFF;padding:13px 14px;display:flex;flex-direction:column;gap:12px;color:{INK};box-shadow:0 8px 26px rgba(17,24,39,.28)'
_AVA = '<span aria-hidden="true" style="width:42px;height:42px;flex:none;border-radius:21px;background:#2358E0;color:#FFFFFF;display:flex;align-items:center;justify-content:center;font-size:19px;font-weight:700">{{callIni}}</span>'
def _who(sub): return (_AVA + f'<span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px;text-align:left"><span style="font-size:12.5px;color:{MUT}">Express · ahora</span>'
                       '<span style="font-size:15.5px;font-weight:900;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{{callName}}</span>' + sub + '</span>')
def _pill(h, icon, label, bg): return BT(h, f'flex:1;min-height:44px;border:none;border-radius:22px;background:{bg};color:#FFFFFF;font-size:15px;font-weight:800;display:flex;align-items:center;justify-content:center;gap:8px', I(icon, 20, '#FFFFFF') + label)
PUSH = (f'<section role="alert" aria-label="Llamada entrante" style="{_CARD}"><div style="display:flex;align-items:center;gap:12px">' + _who(f'<span style="font-size:14px;color:{MUT}">Te está llamando por Express</span>') + '</div>'
    + '<div style="display:flex;gap:10px">' + _pill('callReject', 'call_end', 'Rechazar', RED) + _pill('callAccept', 'call', 'Contestar', GREEN) + '</div></section>')
ONGOING = (f'<section aria-label="Llamada en curso" style="{_CARD};flex-direction:row;align-items:center">'
    + BT('callBack', f'flex:1;min-width:0;border:none;background:transparent;padding:0;display:flex;align-items:center;gap:12px;color:{INK}', _who(f'<span style="font-size:14px;font-weight:700;color:{GREEN};font-variant-numeric:tabular-nums">{{{{callT}}}}</span>'), 'aria-label="Volver a la llamada"')
    + BT('callHang', f'flex:none;min-height:44px;padding:0 16px;border:none;border-radius:22px;background:{RED};color:#FFFFFF;font-size:14px;font-weight:800;display:flex;align-items:center;gap:6px', I('call_end', 20, '#FFFFFF') + 'Colgar') + '</section>')
AWAY = IF('callAway', '<div style="position:absolute;inset:0;z-index:30;font-family:Roboto,sans-serif">' + _OTHER + _STATUS + IF('callPush', PUSH) + IF('callOng', ONGOING) + '</div>')

# ---- Una sola vez, al empezar el viaje ----
ASK = IF('callAsk', '<div style="position:absolute;inset:0;z-index:30;display:flex;flex-direction:column;justify-content:flex-end;font-family:Roboto,sans-serif">'
    + BT('callAskDone', 'position:absolute;inset:0;width:100%;border:none;padding:0;background:rgba(17,24,39,0.45)', '', 'aria-label="Cerrar"')
    + f'<div role="dialog" aria-label="Ver las llamadas con el teléfono bloqueado" style="position:relative;background:#FFFFFF;color:{INK};border-radius:28px 28px 0 0;padding:10px 20px 22px;display:flex;flex-direction:column;gap:12px">'
    + '<span aria-hidden="true" style="width:40px;height:4px;border-radius:2px;background:#D1D5DB;align-self:center"></span>'
    + '<span style="font-size:22px;line-height:1.25;font-weight:900">Ver las llamadas con el teléfono bloqueado</span>'
    + f'<span style="font-size:15px;line-height:1.45;color:{MUT}">Permite que Express encienda la pantalla para contestar sin desbloquear el teléfono.</span>'
    + BT('callAskDone', f'min-height:56px;border:none;border-radius:28px;background:{B};color:#FFFFFF;font-size:17px;font-weight:700', 'Permitir')
    + BT('callAskDone', f'min-height:48px;border:none;border-radius:24px;background:transparent;color:{B};font-size:16px;font-weight:800', 'Ahora no')
    + '</div></div>')

HTML = SCREEN + AWAY + ASK + NOTIF + MIC

def steps(n):
    """Pasos de la lista; n es el prefijo con que cada maqueta numera estas pantallas."""
    return [('ll_perm', n[0] + 'Permisos al empezar el viaje'), ('ll_lock', n[1] + 'Llamada entrante con el teléfono bloqueado'),
            ('ll_push', n[2] + 'Llamada entrante usando otra app'), ('ll_fijo', n[3] + 'En llamada, con la app en segundo plano')]

# Cada maqueta define antes: st, set, v y callPeer (con quién se habla).
JS = r"""
    // ---- Llamada: call = lock (entrante bloqueado) | lockOn (contestada sin desbloquear) | mic (pide el micrófono) | push | on | ongoing ----
    // Al empezar el viaje (tripStart), una sola vez: notif (cuadro de Android) y después ask (hoja de la pantalla bloqueada).
    const call = st.call || (st.tripStart && !st.callAsked ? 'notif' : null);
    if (!this.callI) this.callI = setInterval(() => { if (['lockOn', 'on', 'ongoing'].includes(this.state.call)) this.setState({ callTick: Date.now() }); }, 1000);
    this.callN = (this.callN || 0) + 1;
    const callSecs = st.callAt ? Math.max(0, Math.floor((Date.now() - st.callAt) / 1000)) : 0;
    const callT = String(Math.floor(callSecs / 60)).padStart(2, '0') + ':' + String(callSecs % 60).padStart(2, '0');
    const callMicLock = call === 'mic' && st.micFrom === 'lock', callRinging = call === 'lock' || call === 'mic', callTalking = call === 'lockOn' || call === 'on';
    const callLocked = call === 'lock' || call === 'lockOn' || callMicLock;
    const callStart = (to) => set({ call: to, callAt: Date.now(), callMuted: false, callSpk: false }), callStop = () => set({ call: null });
    // el micrófono se pide solo la primera vez que se contesta
    const callAnswer = (from) => st.micOk ? callStart(from === 'lock' ? 'lockOn' : 'on') : set({ call: 'mic', micFrom: from });
    const callGrant = (keep) => { set({ micOk: keep }); callStart(st.micFrom === 'lock' ? 'lockOn' : 'on'); };
    Object.assign(v, { callName: callPeer, callIni: callPeer.slice(0, 1).toUpperCase(), callT, callClock: callTalking ? callT : '', callStatus: callTalking ? 'En llamada' : 'Te está llamando',
      callScr: callRinging || callTalking, callLocked, callRinging, callTalking, callCanLeave: call === 'on',
      callTopSt: 'margin-top:' + (callLocked ? 26 : 56) + 'px;font-size:12px;font-weight:700;letter-spacing:2px;color:#7388B3',
      callMicOn: !st.callMuted, callMicOff: !!st.callMuted, callSpkOn: !!st.callSpk, callSpkOff: !st.callSpk,
      callAway: call === 'push' || call === 'ongoing', callPush: call === 'push', callOng: call === 'ongoing',
      callNotif: call === 'notif', callAsk: call === 'ask', callMic: call === 'mic',
      callNotifDone: () => set({ call: 'ask', callAsked: true, tripStart: false }), callAskDone: () => set({ call: null, callAsked: true, tripStart: false }),
      callAccept: () => callAnswer(call === 'push' ? 'push' : 'lock'), callMicWhile: () => callGrant(true), callMicOnce: () => callGrant(false), callMicNo: () => set({ call: st.micFrom }),
      callReject: callStop, callHang: callStop,
      callMute: () => set({ callMuted: !st.callMuted }), callSpeaker: () => set({ callSpk: !st.callSpk }),
      callLeave: () => set({ call: 'ongoing' }), callBack: () => set({ call: 'on' }) });
    const callJumps = { ll_perm: { call: 'notif' }, ll_lock: { call: 'lock' }, ll_push: { call: 'push', micOk: false }, ll_fijo: { call: 'ongoing', callAt: Date.now() - 42000, callMuted: false, callSpk: false } };
    const callCur = !call ? null : { notif: 'll_perm', ask: 'll_perm', lock: 'll_lock', lockOn: 'll_lock', mic: st.micFrom === 'lock' ? 'll_lock' : 'll_push', push: 'll_push', on: 'll_fijo', ongoing: 'll_fijo' }[call];
"""
