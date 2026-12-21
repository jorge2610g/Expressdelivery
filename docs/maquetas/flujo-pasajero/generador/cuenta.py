"""Final del Perfil: «Conducir con Express», «Cerrar sesión» y pantalla de entrada, tal como están hoy en la app.

proto.py inserta HTML y JS en la maqueta. Aquí las llaves van normales, sin doblar.
Las imágenes de img/ son copias reducidas de assets/modo/ y assets/branding/ de la app.
"""
import base64, os
from pedidos import B, I, IF, FOR, BT, SIM, PAGE, bar
from soporte import prow

def img(n):
    p = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'img', n + '.webp')
    return 'data:image/webp;base64,' + base64.b64encode(open(p, 'rb').read()).decode()

# ---- Caja final del Perfil ----
ROWS = (prow('cuDrive', 'swap_horiz', '{{cuRow}}', first=True) + '<div style="height:1px;background:#E5E7EB;margin-left:55px"></div>'
  + BT('cuOut', 'display:flex;align-items:center;width:100%;min-height:56px;border:none;background:transparent;padding:0 16px;text-align:left', f'<span class="mio" style="font-size:24px;color:#D92D20;width:24px">logout</span><span style="flex:1;margin-left:16px;font-size:16px;font-weight:700;color:#D92D20">Cerrar sesión</span>{I("chevron_right",24,"#4B5563")}'))
SIMROW = BT('cuSim', SIM + 'align-self:center;margin-bottom:10px;', '{{cuSimLabel}}')

# ---- «¿Cómo quieres usar Express?» ----
def card(h, pic, alt, text, cur=False):
    chip = '<span style="align-self:flex-start;margin-bottom:8px;padding:4px 10px;border-radius:99px;background:#E6EEFC;color:#0B57D0;font-size:12.5px;font-weight:600">Modo actual</span>' if cur else ''
    return BT(h, f'width:100%;box-sizing:border-box;display:flex;align-items:center;gap:12px;padding:12px;border-radius:22px;border:{"2px solid " + B if cur else "2px solid transparent"};background:#FFFFFF;box-shadow:0 6px 16px rgba(17,24,39,.10);text-align:left;color:#111827',
      f'<img src="{img(pic)}" alt="" width="140" height="140" style="flex:none;display:block"><span style="flex:1;min-width:0;display:flex;flex-direction:column">{chip}<span style="font-size:15px;line-height:1.35;font-weight:700">{text}</span></span>{I("chevron_right",24,B)}', f'aria-label="{alt}"')
MODE = IF('cuMode', f"""<div style="{PAGE};background:{B};overflow-y:auto"><div style="flex:none;padding:12px 20px 56px;color:#FFFFFF"><div style="display:flex;align-items:center;min-height:40px">{BT('cuBack', 'width:40px;height:44px;border:none;background:transparent;padding:0;display:flex;align-items:center', I('arrow_back',24,'#FFFFFF'), 'aria-label="Volver"')}<span style="font-size:12px;font-weight:800;letter-spacing:2px;color:#E6EEFC">EXPRESS</span></div>
<span style="display:block;margin-top:12px;font-size:26px;line-height:1.15;font-weight:800">¿Cómo quieres usar Express?</span><span style="display:block;margin-top:8px;font-size:14px;line-height:1.4;color:#E6EEFC">Puedes cambiar de modo cuando quieras desde tu perfil.</span></div>
<div style="flex:1;margin-top:-32px;border-radius:32px 32px 0 0;background:#F1F3F6;padding:32px 20px 32px;display:flex;flex-direction:column;gap:16px">{card('cuPass','modo_pasajero','Pasajero','Pide viajes, envíos y pedidos a domicilio',True)}{card('cuDrv','modo_conductor','Conductor','{{cuDrvText}}')}</div></div>""")

# ---- Registro de conductor, paso 1 ----
BOXF = 'width:100%;box-sizing:border-box;min-height:58px;border:1px solid #D1D5DB;border-radius:14px;background:#FFFFFF;display:flex;align-items:center;gap:12px;padding:6px 14px;'
def drop(h, label, val, icon):
    return BT(h, BOXF + 'text-align:left;color:#111827', f'{I(icon,24,"#4B5563")}<span style="flex:1;display:flex;flex-direction:column;gap:2px"><span style="font-size:12px;color:#4B5563">{label}</span><span style="font-size:16px">{val}</span></span>{I("arrow_drop_down",24,"#4B5563")}')
def opts(k, l):
    return IF(k, '<div style="margin-top:6px;padding:6px;border:1px solid #D1D5DB;border-radius:14px;background:#FFFFFF;display:flex;flex-direction:column">' + FOR(l, 'c', BT('c.pick', 'min-height:46px;border:none;border-radius:10px;background:transparent;padding:0 12px;font-size:16px;text-align:left;color:#111827', '{{c.name}}'), 2) + '</div>')
def step(n, t, s, last=False):
    return f'<div style="display:flex;align-items:center;gap:12px;min-height:58px"><span style="width:26px;height:26px;flex:none;border-radius:13px;background:#6B7280;color:#FFFFFF;font-size:12px;font-weight:700;display:flex;align-items:center;justify-content:center">{n}</span><span style="display:flex;flex-direction:column;gap:2px"><span style="font-size:14px;font-weight:700;color:#4B5563">{t}</span><span style="font-size:12px;color:#4B5563">{s}</span></span></div>'
REG = IF('cuReg', f"""<div style="{PAGE}">{bar('cuRegBack','Registro de conductor')}<div class="nosb" style="flex:1;min-height:0;overflow-y:auto;padding:16px 16px 20px;display:flex;flex-direction:column;gap:12px">
<div style="flex:none;padding:16px;border-radius:20px;background:#E6EEFC;border:1px solid #A9C2F0;display:flex;align-items:center;gap:12px"><span style="width:40px;height:40px;flex:none;border-radius:20px;background:#FFFFFF;display:flex;align-items:center;justify-content:center">{I('hourglass_top',22,B)}</span><span style="display:flex;flex-direction:column;gap:3px"><span style="font-size:16px;font-weight:900">Registro de conductor</span><span style="font-size:14px;line-height:1.35">Completa los pasos. Tus documentos quedarán en revisión antes de recibir solicitudes.</span></span></div>
<div style="flex:none;padding:14px 16px;border-radius:20px;border:1px solid #E5E7EB;background:#FFFFFF"><div style="display:flex;align-items:center"><span style="flex:1;font-size:15px;font-weight:900">Zona</span><span style="font-size:12px;font-weight:800;color:#4B5563">Paso 1 de 5</span></div><div style="margin-top:10px;height:7px;border-radius:4px;background:#E6EEFC"><div style="width:20%;height:7px;border-radius:4px;background:{B}"></div></div></div>
<div style="flex:none;padding:8px 4px 0"><div style="display:flex;align-items:center;gap:12px;min-height:58px"><span style="width:26px;height:26px;flex:none;border-radius:13px;background:{B};color:#FFFFFF;font-size:12px;font-weight:700;display:flex;align-items:center;justify-content:center">1</span><span style="display:flex;flex-direction:column;gap:2px"><span style="font-size:14px;font-weight:700">País, ciudad y servicios</span><span style="font-size:12px;color:#4B5563">GPS + disponibilidad local</span></span></div>
<div style="margin-left:12px;padding:6px 0 12px 24px;border-left:1px solid #D1D5DB;display:flex;flex-direction:column">
<div style="padding:14px;border-radius:16px;background:#E6EEFC;display:flex;gap:10px">{I('my_location',24,B)}<span style="flex:1;display:flex;flex-direction:column;align-items:flex-start;gap:3px;font-size:14px"><span style="font-weight:900">Detectamos tu zona con GPS</span><span style="line-height:1.35;color:#4B5563">Express intentará detectar automáticamente tu ciudad. Si el GPS no está disponible, selecciona país y ciudad manualmente para continuar.</span>{BT('cuGps', f'min-height:44px;border:none;background:transparent;padding:0;display:flex;align-items:center;gap:8px;font-size:14px;font-weight:600;color:{B}', I('gps_fixed',18,B) + 'Detectar de nuevo')}</span></div>
<div style="height:14px"></div>{drop('cuCoTog','País','{{cuCo}}','public')}{opts('cuCoOn','cuCos')}<div style="height:12px"></div>{drop('cuCiTog','Ciudad','{{cuCi}}','location_city')}{opts('cuCiOn','cuCis')}
<span style="margin-top:18px;font-size:16px;font-weight:900">Servicios activos en esta ciudad</span><span style="margin-top:6px;font-size:14px;line-height:1.4;color:#4B5563">{{{{cuSvText}}}}</span><div style="margin-top:10px;display:flex;flex-wrap:wrap;gap:8px">{FOR('cuSvs','c', BT('c.pick','{{c.style}}', I('two_wheeler',18,B) + '{{c.name}}', 'aria-pressed="{{c.on}}"'),2)}</div></div>
{step(2,'Perfil','Foto personal')}{step(3,'Vehículo','Datos y fotografías de la moto')}{step(4,'Documentos','Requisitos activos de tu ciudad')}{step(5,'Revisar y enviar','Solicitud de aprobación')}</div></div>
<div style="flex:none;padding:10px 16px 20px;border-top:1px solid #E5E7EB;background:#FFFFFF">{BT('cuNext', f'width:100%;height:52px;border:none;border-radius:14px;background:{B};color:#FFFFFF;font-size:16px;font-weight:700;display:flex;align-items:center;justify-content:center;gap:8px', I('arrow_forward',20,'#FFFFFF') + 'Continuar')}</div></div>""")

# ---- Entrar y crear cuenta ----
def fld(label, val, on, icon, typ='text', right='', extra=''):
    return f'<label style="{BOXF}flex:none">{I(icon,24,"#4B5563") if icon else ""}<span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:12px;color:#4B5563">{label}</span><input type="{typ}" value="{{{{{val}}}}}" onInput="{{{{{on}}}}}" onChange="{{{{{on}}}}}" aria-label="{label}" {extra} style="width:100%;min-width:0;border:none;outline:none;background:transparent;padding:0;height:24px;font-family:inherit;font-size:16px;color:#111827"></span>{right}</label>'
OUT = 'width:100%;border:1px solid #D1D5DB;border-radius:12px;background:#FFFFFF;font-size:16px;font-weight:600;display:flex;align-items:center;justify-content:center;gap:10px;flex:none;'
LINK = f'min-height:44px;border:none;background:transparent;padding:0 10px;font-size:14px;font-weight:600;color:{B};'
EYE = BT('auEye', 'width:44px;height:44px;margin-right:-10px;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:center', '<span class="mio" style="font-size:24px;color:#4B5563">{{auEyeIc}}</span>', 'aria-label="Ver u ocultar la contraseña"')
AUTH = IF('auIs', f"""<div style="{PAGE};overflow-y:auto"><div style="flex:none;padding:28px 22px;display:flex;flex-direction:column;align-items:center"><div style="display:flex;align-items:center;gap:12px"><img src="{img('logo')}" alt="" width="48" height="48" style="border-radius:15px;display:block"><span style="font-size:30px;font-weight:900">Express</span></div><span style="margin-top:10px;font-size:14px;color:#4B5563">Viajes en una sola app</span>
{BT('auSim', SIM + 'margin-top:12px;', '{{auSimLabel}}')}
<div style="margin-top:16px;width:100%;box-sizing:border-box;padding:28px 24px;border-radius:16px;border:1px solid #E5E7EB;background:#FFFFFF;box-shadow:0 4px 16px rgba(17,24,39,.04);display:flex;flex-direction:column"><span style="font-size:27px;line-height:1.2;font-weight:900">{{{{auTitle}}}}</span><span style="margin:8px 0 24px;font-size:14px;line-height:1.4;color:#4B5563">{{{{auSub}}}}</span>
{IF('auReg', '<div style="display:flex;flex-direction:column;gap:12px;margin-bottom:12px">' + fld('Nombre completo','auN','auTN','person_outline') + '<div style="display:flex;gap:8px"><div style="width:104px;flex:none">' + BT('auCo', BOXF + 'text-align:left;color:#111827', '<span style="flex:1;display:flex;flex-direction:column;gap:2px"><span style="font-size:12px;color:#4B5563">País</span><span style="font-size:16px;white-space:nowrap">{{auCoTx}}</span></span>') + '</div><div style="flex:1;min-width:0">' + fld('Teléfono','auP','auTP','phone','text','','inputmode="tel"') + '</div></div>' + fld('Código de asesor (opcional)','auC','auTC','badge') + '<span style="margin:-6px 14px 0;font-size:12px;color:#4B5563">Si no tienes código de asesor, omite esta opción.</span></div>')}
{fld('Correo electrónico','auE','auTE','mail_outline','text','','inputmode="email" autocapitalize="none"')}<div style="height:12px;flex:none"></div>{fld('Contraseña','auW','auTW','lock_outline','{{auPwT}}',EYE)}
{IF('auLog', BT('auForgot', LINK + 'align-self:flex-end;', '¿Olvidaste tu contraseña?'), 'true')}{IF('auReg', '<div style="height:20px"></div>')}
{BT('auGo', f'width:100%;height:54px;flex:none;border:none;border-radius:12px;background:{B};color:#FFFFFF;font-size:17px;font-weight:700', '{{auGoTx}}')}
{IF('auLog', '<div style="display:flex;align-items:center;gap:12px;margin:16px 0;font-size:14px;color:#6B7280"><span style="flex:1;height:1px;background:#E5E7EB"></span>o<span style="flex:1;height:1px;background:#E5E7EB"></span></div>' + BT('auIn', OUT + 'height:52px;color:#111827', f'<span style="font-size:21px;font-weight:900;color:{B}">G</span>Continuar con Google'), 'true')}
<div style="height:14px;flex:none"></div>{BT('auTog', OUT + f'height:50px;color:{B}', '{{auTogTx}}')}
<div style="margin-top:18px;display:flex;justify-content:center;align-items:center;font-size:14px;color:#4B5563">{BT('auWeb', LINK, 'Privacidad')}·{BT('auWeb', LINK, 'Términos')}</div></div></div></div>""")
HTML = MODE + '\n' + REG + '\n' + AUTH
STEPS = [('cumode','Conducir con Express: elegir modo'),('cureg','Registro de conductor (paso 1)'),('culogin','Cerrar sesión: pantalla de entrada'),('cusignup','Crear cuenta')]

JS = r"""
    // ---- Conducir con Express, cerrar sesión y entrar (datos de ejemplo) ----
    const cuS = st.cuSim || 0, cuCity = { Trinidad: ['Moto Express', 'Moto Plus'], Iquique: [] }, cuCo = st.cuCo || 'Bolivia', cuCis = cuCo === 'Bolivia' ? ['Trinidad'] : ['Iquique'], cuCi = st.cuCi === undefined ? 'Trinidad' : st.cuCi, cuSel = st.cuSel || [];
    const cuNote = (t) => oToast('(Maqueta) ' + t), cuLeave = { screen: 'profile', cuCoOn: false, cuCiOn: false };
    Object.assign(v, {
      cuRow: ['Conducir con Express', 'Continuar registro de conductor', 'Solicitud de conductor en revisión', 'Corregir documentos', 'Cambiar de modo'][cuS],
      cuSim: () => set({ cuSim: (cuS + 1) % 5, oToast: '' }), cuSimLabel: ['Simular: no es conductor ›', 'Simular: registro a medias ›', 'Simular: registro en revisión ›', 'Simular: documentos rechazados ›', 'Simular: conductor aprobado ›'][cuS],
      cuDrive: () => set(cuS === 2 || cuS === 3 ? cuNote('Abre «Vehículo y documentos», que es del conductor.') : { screen: 'mode', oToast: '' }),
      cuMode: st.screen === 'mode', cuReg: st.screen === 'drvreg', cuBack: () => set(cuLeave), cuPass: () => set(cuLeave),
      cuDrvText: cuS ? 'Entra a conducir con Express' : 'Regístrate para conducir con Express',
      cuDrv: () => set(cuS === 4 ? { ...cuLeave, ...cuNote('Aquí se abre el modo Conductor.') } : { screen: 'drvreg', cuCo: '', cuCi: undefined, cuSel: [], cuCoOn: false, cuCiOn: false, oToast: '' }),
      cuRegBack: () => set({ ...cuLeave, ...oToast('Completa tus datos de conductor y vehículo para enviar la solicitud.') }),
      cuGps: () => set({ cuCo: 'Bolivia', cuCi: 'Trinidad', cuSel: [], cuCoOn: false, cuCiOn: false }), cuCo, cuCi: cuCi || 'Ciudad',
      cuCoTog: () => set({ cuCoOn: !st.cuCoOn, cuCiOn: false }), cuCoOn: !!st.cuCoOn, cuCos: ['Bolivia', 'Chile'].map((name) => ({ name, pick: () => set({ cuCo: name, cuCi: '', cuSel: [], cuCoOn: false }) })),
      cuCiTog: () => set({ cuCiOn: !st.cuCiOn, cuCoOn: false }), cuCiOn: !!st.cuCiOn, cuCis: cuCis.map((name) => ({ name, pick: () => set({ cuCi: name, cuSel: [], cuCiOn: false }) })),
      cuSvText: !cuCi ? 'Selecciona una ciudad para ver sus servicios.' : cuCity[cuCi].length ? 'Solo verás servicios habilitados para ' + cuCi + '.' : 'No hay servicios de conductor activos en esta ciudad.',
      cuSvs: (cuCity[cuCi] || []).map((name) => { const on = cuSel.includes(name); return { name, on: on ? 'true' : 'false', pick: () => set({ cuSel: on ? cuSel.filter((x) => x !== name) : [...cuSel, name] }), style: 'min-height: 44px; padding: 0 14px 0 10px; border-radius: 12px; display: flex; align-items: center; gap: 8px; font-family: inherit; font-size: 14px; font-weight: 600; cursor: pointer; color: #111827; border: 1px solid ' + (on ? '#0B57D0' : '#D1D5DB') + '; background: ' + (on ? '#E6EEFC' : '#FFFFFF') }; }),
      cuNext: () => set(!cuCi ? oToast('Express todavía no está disponible para conductores en esta zona.') : !cuSel.length ? oToast('Selecciona al menos un servicio activo de la ciudad.') : cuNote('Los pasos 2 a 5 son del conductor y no están aquí.')),
      cuOut: () => set({ screen: 'login', auR: false, auE: '', auW: '', auN: '', auP: '', auC: '', auSee: false, auS: 0, oToast: '' }),
    });
    const auR = !!st.auR, auS = st.auS || 0, auMail = (st.auE || '').trim(), auType = (k) => (e) => set({ [k]: e.target.value }), auCl = st.auCo !== 'BO';
    const auHome = { screen: 'home', auW: '', oToast: '' };
    Object.assign(v, {
      auIs: st.screen === 'login', auReg: auR, auLog: !auR, auTitle: auR ? 'Crea tu cuenta' : 'Bienvenido a Express', auSub: auR ? 'Crea una sola cuenta Express. Luego podrás activar el modo Conductor desde tu perfil.' : 'Ingresa con tu cuenta Express.',
      auE: st.auE || '', auW: st.auW || '', auN: st.auN || '', auP: st.auP || '', auC: st.auC || '', auTE: auType('auE'), auTW: auType('auW'), auTN: auType('auN'), auTP: auType('auP'), auTC: auType('auC'),
      auCo: () => set({ auCo: auCl ? 'BO' : 'CL' }), auCoTx: auCl ? 'CL +56' : 'BO +591', auEye: () => set({ auSee: !st.auSee }), auPwT: st.auSee ? 'text' : 'password', auEyeIc: st.auSee ? 'visibility_off' : 'visibility',
      auSim: () => set({ auS: (auS + 1) % 3 }), auSimLabel: ['Simular: datos correctos ›', auR ? 'Simular: teléfono ya usado ›' : 'Simular: contraseña incorrecta ›', auR ? 'Simular: sin conexión ›' : 'Simular: correo sin confirmar ›'][auS],
      auTog: () => set({ auR: !auR, auSee: false, auS: 0, oToast: '' }), auTogTx: auR ? 'Ya tengo cuenta' : 'Crear una cuenta', auGoTx: auR ? 'Crear cuenta' : 'Ingresar', auIn: () => set(auHome), auWeb: () => set(cuNote('Abre la página web de Express.')),
      auForgot: () => set(oToast(!auMail ? 'Escribe primero tu correo.' : !/^\S+@\S+\.\S+$/.test(auMail) ? 'Revisa tu correo: no tiene un formato válido.' : 'Si el correo está registrado, recibirás un enlace seguro para restablecer tu contraseña y reactivar la cuenta. Revisa también spam.')),
      auGo: () => { const say = (t) => set(oToast(t));
        if (!auMail || !st.auW) return say('Ingresa tu correo y contraseña.');
        if (!auR) return auS === 1 ? say('Correo o contraseña incorrectos. Intenta nuevamente.') : auS === 2 ? say('Confirma tu correo antes de iniciar sesión.') : set(auHome);
        if (!(st.auN || '').trim()) return say('Ingresa tu nombre completo.');
        if (!(st.auP || '').trim()) return say('Ingresa tu número de teléfono.');
        if (st.auW.length < 8) return say('Usa una contraseña de al menos 8 caracteres.');
        if (!/^\S+@\S+\.\S+$/.test(auMail)) return say('Revisa tu correo: no tiene un formato válido.');
        if ((st.auP.replace(/\D/g, '') + (auCl ? '56' : '591')).length < 7) return say('Ingresa un número de teléfono válido.');
        if (auS === 1) return say('Este número de teléfono ya está registrado en otra cuenta. Usa otro número o inicia sesión con tu cuenta existente.');
        if (auS === 2) return say('No se pudo completar la operación. Intenta nuevamente.');
        set({ auR: false, ...oToast('Cuenta Express creada. Confirma tu correo para ingresar. Tu número quedará registrado sin código SMS.') }); },
    });
    const cuJ = { ...spZ, ...peShut, wlMet: false, cuSim: 0 };
    Object.assign(jumps, { cumode: { ...cuJ, screen: 'mode' }, cureg: { ...cuJ, screen: 'drvreg', cuCo: '', cuCi: undefined, cuSel: [] }, culogin: { ...cuJ, screen: 'login', auR: false, auE: '', auW: '', auS: 0 }, cusignup: { ...cuJ, screen: 'login', auR: true, auE: '', auW: '', auN: '', auP: '', auC: '', auS: 0 } });
    current = { mode: 'cumode', drvreg: 'cureg', login: auR ? 'cusignup' : 'culogin' }[st.screen] || current;
"""
