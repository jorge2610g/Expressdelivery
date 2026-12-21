"""Avisos, Ayuda y soporte, Calificaciones, Contactos de confianza y Privacidad.

proto.py inserta HTML y JS en la maqueta. Aquí las llaves van normales, sin doblar.
"""
from pedidos import B, I, IF, FOR, BT, CARD, MAIN, LINE, SIM, FIELD, PAGE, SCRIM, ELL, bar, dialog, TX, OK

BODY = '<div class="nosb" style="flex:1;min-height:0;overflow-y:auto;padding:14px 16px 28px;display:flex;flex-direction:column;gap:10px">'
LIST = 'background:#FFFFFF;border:1px solid #E5E7EB;border-radius:18px;overflow:hidden;display:flex;flex-direction:column;flex:none;'
MUT = 'font-size:13px;color:#4B5563;line-height:1.45;'
RED = 'width:100%;min-height:50px;border:none;border-radius:14px;background:#D92D20;color:#FFFFFF;font-size:15px;font-weight:800;display:flex;align-items:center;justify-content:center;gap:8px;'
H2 = lambda t: f'<span style="margin-top:8px;font-size:15px;font-weight:900;flex:none">{t}</span>'
sim = lambda h, t: BT(h, SIM + 'min-height:32px;font-size:11px;white-space:nowrap;margin-right:4px;', t)
err = lambda k, t, h: IF(k, f'<div style="display:flex;flex-direction:column;align-items:center;gap:12px;padding:130px 24px 24px;text-align:center">{I("error_outline",44)}<span style="font-size:15px;font-weight:800">{t}</span>{BT(h, OKB, "Reintentar")}</div>')
OKB = f'min-height:44px;border:none;border-radius:22px;background:{B};color:#FFFFFF;padding:0 22px;font-size:14px;font-weight:800'
none = lambda k, icon, t, s: IF(k, f'<div style="display:flex;flex-direction:column;align-items:center;gap:8px;padding:90px 20px 24px;text-align:center">{I(icon,56,"#6B7280")}<span style="font-size:18px;font-weight:900">{t}</span><span style="{MUT}">{s}</span></div>')
ROUND = lambda icon: f'<span style="width:40px;height:40px;flex:none;border-radius:20px;background:#E6EEFC;display:flex;align-items:center;justify-content:center">{I(icon,21,B)}</span>'

# ---- Campana de avisos: Inicio y portadas ----
def bell(bg='#F1F3F6'):
    return BT('spGoAvisos', f'position:relative;width:44px;height:44px;flex:none;border:none;border-radius:22px;background:{bg};padding:0;display:flex;align-items:center;justify-content:center',
      I('notifications', 24) + IF('spHasNew', '<span style="position:absolute;right:-2px;top:-2px;min-width:18px;height:18px;box-sizing:border-box;padding:0 4px;border-radius:9px;background:#D92D20;color:#FFFFFF;font-size:11px;font-weight:900;display:flex;align-items:center;justify-content:center">{{spNew}}</span>', 'true'), 'aria-label="{{spBell}}"')

# ---- Inicio: tarjeta de servicio sin calificar ----
PEND = IF('spPend', BT('spPendGo', 'margin:12px 18px 0;padding:9px 10px;border-radius:16px;border:1px solid #A9C2F0;background:#E6EEFC;display:flex;align-items:center;gap:11px;text-align:left;flex:none',
  f'<span style="width:40px;height:40px;flex:none;border-radius:20px;background:#FFFFFF;display:flex;align-items:center;justify-content:center">{I("star",24,"#F59E0B")}</span><span style="flex:1;display:flex;flex-direction:column;gap:2px"><span style="font-size:14px;font-weight:900;color:#111827">Califica al conductor</span><span style="font-size:12px;color:#4B5563">Toca aquí para dejar tu calificación.</span></span>{I("chevron_right",24,"#4B5563")}'))

# ---- Perfil: filas del grupo Soporte y seguridad ----
def prow(h, icon, title, end='', first=False):
    return ('' if first else '<div style="height:1px;background:#E5E7EB;margin-left:55px"></div>') + BT(h, 'display:flex;align-items:center;width:100%;min-height:56px;border:none;background:transparent;padding:0 16px;text-align:left',
      f'<span class="mio" style="font-size:24px;color:#4B5563;width:24px">{icon}</span><span style="flex:1;margin-left:16px;font-size:16px;font-weight:700;color:#111827">{title}</span>{end}{I("chevron_right",24,"#4B5563")}')
PROFILE = (prow('spGoAvisos','notifications','Avisos', IF('spHasNew','<span style="min-width:24px;height:24px;box-sizing:border-box;padding:0 6px;border-radius:12px;background:#D92D20;color:#FFFFFF;font-size:12px;font-weight:900;display:flex;align-items:center;justify-content:center">{{spNew}}</span>','true'), True)
  + prow('spGoRate','star','Calificaciones', IF('spHasTodo', f'<span style="padding:4px 8px;border-radius:9px;background:#E6EEFC;color:{B};font-size:11px;font-weight:900;white-space:nowrap">{{{{spTodo}}}} por calificar</span>','true'))
  + prow('spGoHelp','help_outline','Ayuda y soporte') + prow('spGoContacts','shield','Contactos de confianza') + prow('spGoPriv','privacy_tip','Privacidad y datos'))

# ---- Avisos ----
TAG = lambda a: f'<span style="{{{{{a}.tag}}}}">{{{{{a}.cat}}}}</span>'
AVISOS = IF('spAvisos', f'''<div style="{PAGE}">{bar('spBack','Avisos', sim('spASim','{{spASimLabel}}') + BT('spOpenF','{{spFBtn}}','<span class="mi" style="font-size:24px">tune</span>','aria-label="Elegir qué avisos ver"'))}
{BODY}{err('spAErr','No se pudieron cargar los avisos.','spARetry')}
{IF('spFOn', f'<div style="display:flex;flex:none">' + BT('spFClear', f'min-height:36px;padding:0 8px 0 14px;border:none;border-radius:18px;background:#E6EEFC;color:{B};font-size:13px;font-weight:800;display:flex;align-items:center;gap:6px', '{{spFName}}' + I('close',18,B), 'aria-label="Quitar filtro"') + '</div>')}
{none('spANone','campaign','{{spANoneT}}','Aquí verás promociones, cupones, eventos y novedades de Express.')}
{FOR('spARows','a', BT('a.open', '{{a.style}}', '<span style="{{a.tile}}"><span class="mi" style="font-size:28px">{{a.icon}}</span></span><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:4px"><span style="display:flex;align-items:center;justify-content:space-between;gap:8px">' + TAG('a') + '<span style="font-size:11px;color:#4B5563;white-space:nowrap">{{a.date}}</span></span><span style="display:flex;align-items:center;gap:6px"><span style="{{a.tst}}">{{a.title}}</span>' + IF('a.fresh','<span aria-label="Sin leer" style="{{a.dot}}"></span>') + '</span><span style="font-size:12.5px;color:#4B5563;line-height:1.35;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden">{{a.body}}</span></span>'),5)}
{IF('spASome','<span style="font-size:11.5px;color:#4B5563;text-align:center;padding-top:4px">Los avisos se eliminan solos cuando llega la fecha indicada en cada uno.</span>','true')}</div></div>
{IF('spFOpen', f'<div onClick="{{{{spFClose}}}}" style="{SCRIM}align-items:flex-end;z-index:9"><div role="dialog" aria-label="Qué avisos quieres ver" onClick="{{{{mkStop}}}}" style="width:100%;box-sizing:border-box;background:#FFFFFF;border-radius:26px 26px 0 0;padding:10px 12px 24px;display:flex;flex-direction:column"><span style="width:36px;height:4px;border-radius:2px;background:#D1D5DB;align-self:center;margin-bottom:12px"></span><span style="padding:0 8px 8px;font-size:18px;font-weight:900">¿Qué avisos quieres ver?</span>' + FOR('spFs','f',BT('f.pick','{{f.style}}','<span class="mi" style="font-size:24px">{{f.icon}}</span><span style="flex:1">{{f.name}}</span>' + IF('f.on',I('check',24,B)),'aria-pressed="{{f.on}}"'),7) + '</div></div>')}''')

AVISO = IF('spAviso', f'''<div style="{PAGE};background:#FFFFFF">{bar('spBack','{{sa.cat}}')}
{BODY}<span style="height:150px;flex:none;border-radius:16px;background:#E6EEFC;display:flex;align-items:center;justify-content:center"><span class="mi" style="font-size:60px;color:{B}">{{{{sa.icon}}}}</span></span>
<span style="display:flex;align-items:center;gap:10px;margin-top:4px">{TAG('sa')}<span style="font-size:12px;color:#4B5563">{{{{sa.date}}}}</span></span>
<span style="font-size:22px;font-weight:900;line-height:1.2">{{{{sa.title}}}}</span><span style="font-size:15px;line-height:1.45;white-space:pre-line">{{{{sa.body}}}}</span>
{IF('sa.btn', '<span style="margin-top:8px;display:flex">' + BT('spLink', MAIN + 'min-height:48px;', I('open_in_new',18,'#FFFFFF') + '{{sa.btn}}') + '</span>')}
{IF('sa.exp', f'<span style="margin-top:8px;padding:12px;border-radius:12px;background:#F1F3F6;display:flex;align-items:center;gap:8px;font-size:12px;color:#4B5563">{I("schedule",18,"#4B5563")}<span>Este aviso se elimina automáticamente el {{{{sa.exp}}}}.</span></span>')}</div></div>''')

# ---- Ayuda y soporte ----
HELP = IF('spHelp', f'''<div style="{PAGE}">{bar('spBack','Ayuda y soporte')}
{BODY}<div style="{CARD}padding:16px;display:flex;flex-direction:column;gap:14px;flex:none"><span style="display:flex;align-items:center;gap:12px">{ROUND('support_agent')}<span style="flex:1;display:flex;flex-direction:column;gap:2px"><span style="font-size:17px;font-weight:900">¿Necesitas ayuda?</span><span style="{MUT}">Cuéntanos qué necesitas y el equipo de Express responderá por el chat.</span></span></span>{BT('spGoChat', MAIN, I('chat_bubble_outline',20,'#FFFFFF') + 'Contactar soporte')}</div>
{H2('Preguntas frecuentes')}<div style="{LIST}">{FOR('spFaq','q', BT('q.open','{{q.style}}','<span style="flex:1;font-size:15px;font-weight:800">{{q.q}}</span><span class="mi" style="font-size:24px;color:#4B5563">{{q.icon}}</span>','aria-expanded="{{q.on}}"') + IF('q.on', f'<span style="padding:0 16px 16px;font-size:14px;color:#4B5563;line-height:1.45">{{{{q.a}}}}</span>'),6)}</div>
{H2('Legal')}<div style="{LIST}">{FOR('spLegal','l', BT('l.open','{{l.style}}','<span style="flex:1;font-size:15px;font-weight:700">{{l.name}}</span>' + I('chevron_right',24,'#4B5563')),2)}</div></div></div>'''
  + dialog('spLeg','{{spLegT}}',f'<span style="font-size:14px;line-height:1.45;color:#4B5563">{{{{spLegB}}}}</span>',OK('spLegNo','Cerrar')))

CHAT = IF('spChat', f'''<div style="{PAGE}">{bar('spBack','Soporte Express', sim('spCSim','{{spCSimLabel}}'))}
<div style="margin:12px 16px 4px;padding:12px;border-radius:16px;border:1px solid #A9C2F0;background:#E6EEFC;display:flex;align-items:center;gap:10px;flex:none"><span style="width:40px;height:40px;flex:none;border-radius:20px;background:#FFFFFF;display:flex;align-items:center;justify-content:center">{I('support_agent',22,B)}</span><span style="font-size:12.5px;line-height:1.35;color:#374151">Este chat es únicamente entre tú y el equipo de soporte. Los chats de viajes no aparecen aquí.</span></div>
<div class="nosb" style="flex:1;min-height:0;overflow-y:auto;padding:8px 16px;display:flex;flex-direction:column;gap:9px">
{IF('spCErr','<span style="margin:auto;font-size:14px;color:#4B5563;text-align:center">No se pudo abrir el chat de soporte.</span>')}{IF('spCNone','<span style="margin:auto;padding:0 28px;font-size:14px;color:#4B5563;text-align:center;line-height:1.45">Cuéntanos qué necesitas y el equipo de Express responderá por aquí.</span>')}
{FOR('spMsgs','m','<div style="{{m.wrap}}">' + IF('m.them','<span style="padding-left:4px;font-size:11px;font-weight:700;color:#4B5563">Soporte Express</span>') + '<span style="{{m.style}}">{{m.t}}</span></div>',3)}</div>
<div style="flex:none;background:#FFFFFF;border-top:1px solid #E5E7EB;padding:10px 12px 16px;display:flex;align-items:center;gap:8px"><input value="{{{{spDraft}}}}" onInput="{{{{spType}}}}" onChange="{{{{spType}}}}" onKeyDown="{{{{spKey}}}}" placeholder="Escribe a soporte..." aria-label="Escribe a soporte" style="{FIELD}flex:1;min-width:0;width:auto;height:48px;border-radius:24px;padding:0 16px;font-family:inherit">{BT('spSend', f'width:48px;height:48px;flex:none;border:none;border-radius:24px;background:{B};padding:0;display:flex;align-items:center;justify-content:center', I('send',22,'#FFFFFF'), 'aria-label="Enviar"')}</div></div>''')

# ---- Calificaciones ----
RROW = f'''<div style="{{{{r.style}}}}"><span style="width:40px;height:40px;flex:none;border-radius:20px;background:#E6EEFC;display:flex;align-items:center;justify-content:center"><span class="mi" style="font-size:21px;color:{B}">{{{{r.icon}}}}</span></span><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:14.5px;font-weight:800;{ELL}">{{{{r.name}}}}</span><span style="font-size:12px;line-height:1.35;color:#4B5563">{{{{r.sub}}}}</span></span>'''
RATES = IF('spRates', f'''<div style="{PAGE}">{bar('spBack','Calificaciones', sim('spRSim','{{spRSimLabel}}'))}
{BODY}{err('spRErr','No se pudieron cargar las calificaciones.','spRRetry')}{IF('spROk', f"""<div style="{CARD}padding:16px;display:flex;flex-direction:column;gap:10px;flex:none"><span style="display:flex;align-items:center;gap:7px;font-size:14px;font-weight:900">{I('lock',18)}Resumen privado de tus calificaciones</span><span style="display:flex;align-items:center;gap:8px">{I('star',36,'#F59E0B')}<span style="font-size:32px;font-weight:900">{{{{spAvg}}}}</span><span style="margin-left:6px;display:flex;flex-direction:column;gap:2px"><span style="font-size:15px;font-weight:900">{{{{spRange}}}}</span><span style="font-size:12px;color:#4B5563">{{{{spCnt}}}}</span></span></span><span style="font-size:12px;color:#4B5563;line-height:1.4">No mostramos quién te calificó ni enviamos notificaciones al recibir una calificación.</span></div>
{H2('Por calificar')}""" + IF('spHasTodo', f'<div style="{LIST}">' + FOR('spTodoL','r', RROW + BT('r.rate', f'min-height:44px;padding:0 16px;flex:none;border:none;border-radius:22px;background:{B};color:#FFFFFF;font-size:13px;font-weight:800','Calificar','aria-label="Calificar {{r.name}}"') + '</div>',3) + '</div>','true')
 + IF('spNoTodo', f'<span style="{CARD}padding:18px;text-align:center;{MUT}flex:none">No tienes servicios pendientes por calificar.</span>')
 + IF('spHasDone', H2('Ya calificados') + f'<div style="{LIST}">' + FOR('spDoneL','r', RROW + '<span style="flex:none;padding:5px 9px;border-radius:9px;background:#F1F3F6;color:#4B5563;font-size:12px;font-weight:800">Calificado</span></div>',4) + '</div>','true'),'true')}</div></div>''')
RDLG = dialog('srIs','{{srTitle}}', IF('srPriv', f'<span style="{MUT}">Tu calificación es privada: la otra persona no verá quién la envió y no recibirá una notificación.</span>','true')
 + IF('srShop', f'<label style="font-size:12px;font-weight:700;color:#4B5563;display:flex;flex-direction:column;gap:5px">¿Qué quieres calificar?<select onChange="{{{{srWhat}}}}" style="{FIELD}font-family:inherit"><option value="">El comercio en general</option>' + FOR('srLines','l','<option>{{l.name}}</option>',2) + '</select></label>')
 + '<span style="display:flex;justify-content:center">' + FOR('srStars','s',BT('s.pick','width:48px;height:48px;border:none;background:transparent;padding:0','<span class="mi" style="font-size:36px;color:#F59E0B">{{s.icon}}</span>','aria-label="{{s.name}}"'),5) + '</span>'
 + f'<textarea rows="3" placeholder="{{{{srHint}}}}" aria-label="{{{{srHint}}}}" style="{FIELD}height:84px;padding:12px;resize:none;font-family:inherit"></textarea>', TX('srNo','{{srLater}}') + OK('srYes','Enviar'))

# ---- Contactos de confianza ----
CONT = IF('spContacts', f'''<div style="{PAGE}">{bar('spBack','Contactos de confianza')}
{BODY}{IF('spKNone','<span style="' + CARD + 'padding:22px;text-align:center;font-size:14px;color:#4B5563;flex:none">Todavía no tienes contactos guardados.</span>','true')}
{IF('spKSome', f'<div style="{LIST}">' + FOR('spKs','c','<div style="{{c.style}}">' + ROUND('contact_phone') + '<span style="flex:1;display:flex;flex-direction:column;gap:2px"><span style="font-size:15px;font-weight:800">{{c.name}}</span><span style="font-size:13px;color:#4B5563">{{c.phone}}</span></span></div>',2) + '</div>')}
{BT('spKAdd', LINE + 'flex:none;', I('person_add_alt',20,B) + 'Agregar contacto')}</div></div>'''
  + dialog('spKIs','Contacto de confianza',f'<input value="{{{{spKName}}}}" onInput="{{{{spKN}}}}" onChange="{{{{spKN}}}}" placeholder="Nombre" aria-label="Nombre" style="{FIELD}height:50px;font-family:inherit"><span style="{FIELD}height:50px;display:flex;align-items:center;gap:8px"><span style="font-weight:700">+56</span><input inputmode="tel" value="{{{{spKPhone}}}}" onInput="{{{{spKP}}}}" onChange="{{{{spKP}}}}" placeholder="Teléfono" aria-label="Teléfono" style="flex:1;min-width:0;height:44px;border:none;outline:none;background:transparent;font-family:inherit;font-size:14px;color:#111827"></span>',TX('spKNo','Cancelar') + OK('spKYes','Guardar')))

# ---- Privacidad y datos ----
PRIV = IF('spPriv', f'''<div style="{PAGE}">{bar('spBack','Privacidad y datos')}
{BODY}<div style="{CARD}padding:16px;display:flex;flex-direction:column;gap:10px;flex:none"><span style="font-size:17px;font-weight:900">Tus datos en Express</span><span style="font-size:14px;color:#4B5563;line-height:1.45">Express utiliza datos de cuenta, ubicación y servicio para operar viajes, seguridad, soporte, notificaciones y las funciones que solicitas. Puedes consultar la política completa en cualquier momento.</span>{BT('spLink', LINE, I('open_in_new',18,B) + 'Ver política de privacidad')}</div>
<div style="{CARD}padding:16px;display:flex;flex-direction:column;gap:10px;flex:none"><span style="font-size:17px;font-weight:900">Eliminación de cuenta</span><span style="font-size:14px;color:#4B5563;line-height:1.45">Puedes eliminar tu cuenta directamente desde esta pantalla. También existe una página pública con instrucciones para solicitar la eliminación fuera de la aplicación.</span>{BT('spLink', LINE, I('language',18,B) + 'Ver página de eliminación')}{BT('spDel', RED, I('delete_forever',20,'#FFFFFF') + 'Eliminar mi cuenta')}</div>
<div style="{CARD}padding:16px;display:flex;align-items:center;gap:12px;flex:none">{I('mail_outline',22,B)}<span style="font-size:13.5px;color:#4B5563;line-height:1.45">Consultas de privacidad: soporte@expressdelivery.pro</span></div></div></div>'''
  + dialog('spD1','Eliminar cuenta permanentemente','<span style="font-size:14px;color:#4B5563;line-height:1.45">Esta acción elimina tu cuenta de Express y los datos personales asociados, incluyendo perfil, direcciones guardadas, tokens de notificación, soporte, calificaciones y actividad vinculada a tu cuenta. No se puede deshacer.</span>',TX('spDNo','Cancelar') + BT('spDGo', OKB + ';background:#D92D20','Continuar'))
  + dialog('spD2','Confirmación final',f'<span style="font-size:14px;color:#4B5563;line-height:1.45">Escribe ELIMINAR para confirmar que deseas borrar tu cuenta.</span><input value="{{{{spDTxt}}}}" onInput="{{{{spDT}}}}" onChange="{{{{spDT}}}}" placeholder="Escribe ELIMINAR" aria-label="Escribe ELIMINAR" style="{FIELD}height:50px;font-family:inherit">',TX('spDNo','Cancelar') + BT('spDYes', OKB + ';background:#D92D20','Eliminar definitivamente')))

# ---- Solo maqueta: notificaciones del teléfono y a dónde lleva cada una ----
PUSH = IF('spPush', f'<div style="{PAGE};background:#0B3E91"><div class="nosb" style="flex:1;min-height:0;overflow-y:auto;padding:18px 14px;display:flex;flex-direction:column;gap:6px"><span style="font-size:20px;font-weight:900;color:#FFFFFF">Notificaciones del teléfono</span><span style="font-size:13px;color:#DCE6FA;line-height:1.4">Toca una para ver a dónde lleva. Esta pantalla es solo de la maqueta.</span>'
  + FOR('spPs','n','<span style="font-size:12px;font-weight:800;color:#DCE6FA;margin-top:4px">{{n.when}}</span>' + BT('n.go', 'width:100%;box-sizing:border-box;border:none;border-radius:18px;background:#FFFFFF;padding:8px 12px;display:flex;align-items:center;gap:12px;text-align:left;color:#111827', f'<span style="width:38px;height:38px;flex:none;border-radius:10px;background:{B};color:#FFFFFF;font-size:19px;font-weight:900;display:flex;align-items:center;justify-content:center">E</span><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:14.5px;font-weight:800">{{{{n.t}}}}</span><span style="font-size:12.5px;color:#4B5563">{{{{n.b}}}}</span></span>','aria-label="{{n.aria}}"'),6) + '</div></div>')

HTML = '\n'.join((PUSH, AVISOS, AVISO, HELP, CHAT, RATES, RDLG, CONT, PRIV))
STEPS = [('homerate','Inicio con un viaje sin calificar'),('push','Tocar una notificación del teléfono'),('avisos','Avisos'),('aviso','Aviso abierto'),('soporte','Ayuda y soporte'),('chat','Chat con soporte'),('ratings','Calificaciones'),('contacts','Contactos de confianza'),('privacy','Privacidad y datos')]

JS = r'''
    // ---- Avisos, soporte y calificaciones (datos de ejemplo) ----
    // Cada pantalla recuerda desde dónde se abrió, para volver ahí.
    const spDef = { avisos: 'home', aviso: 'avisos', soporte: 'profile', chat: 'soporte', ratings: 'profile', contacts: 'profile', privacy: 'profile', places: 'profile' };
    const spGo = (to, x) => set({ screen: to, spFrom: { ...(st.spFrom || {}), [to]: st.screen }, oToast: '', ...x });
    const SCAT = { aviso: ['Aviso', 'campaign'], evento: ['Evento', 'celebration'], importante: ['Importante', 'priority_high'], novedad: ['Novedad', 'auto_awesome'], promo: ['Promoción', 'local_offer'], cupon: ['Cupón', 'confirmation_number'] };
    // aviso: [id, tipo, título, texto, fecha, botón, se elimina el]
    const SAV = [
      ['a1', 'cupon', 'Cupón de ejemplo', 'Aquí va el código, cuánto descuenta y hasta cuándo se puede usar.', '21/12/2026', '', '31/12/2026'],
      ['a2', 'importante', 'Aviso importante de ejemplo', 'Aquí va el mensaje completo que escribe el equipo de Express desde el panel.', '21/12/2026', '', '28/12/2026'],
      ['a3', 'evento', 'Evento de ejemplo', 'Aquí va la invitación con la fecha, la hora y el lugar.\n\nPuede llevar una imagen y hasta 3 botones con enlace.', '20/12/2026', 'Botón con enlace', '24/12/2026'],
      ['a4', 'promo', 'Promoción de ejemplo', 'Aquí va el mensaje de la promoción que envía Express desde el panel.', '20/12/2026', '', '31/12/2026'],
      ['a5', 'novedad', 'Novedad de ejemplo', 'Aquí va el mensaje completo que escribe el equipo de Express desde el panel.', '18/12/2026', '', '17/01/2027'],
      ['a6', 'aviso', 'Aviso de ejemplo', 'Aquí va el mensaje completo que escribe el equipo de Express desde el panel.', '15/12/2026', '', '14/01/2027'],
    ].map((a) => ({ id: a[0], k: a[1], title: a[2], body: a[3], date: a[4], btn: a[5], exp: a[6], cat: SCAT[a[1]][0], icon: SCAT[a[1]][1], hot: a[1] === 'importante' }));
    const spRd = { a4: true, a5: true, a6: true, ...(st.spRead || {}) };
    const spS = st.spASim || 0, spF = st.spF || 'all', spAll = spS ? [] : SAV;
    const spNew = spAll.filter((a) => !spRd[a.id]).length;
    const spList = spAll.filter((a) => spF === 'all' || (spF === 'unread' ? !spRd[a.id] : a.k === spF));
    const spTag = (a) => 'padding: 3px 8px; border-radius: 10px; font-size: 10.5px; font-weight: 800; ' + (a.hot ? 'color: #D92D20; background: #FEF2F2' : 'color: #0B57D0; background: #E6EEFC');
    const SFL = [['all', 'Todos', 'notifications'], ['unread', 'Sin leer', 'mark_email_unread'], ['promo', 'Promociones', 'local_offer'], ['cupon', 'Cupones', 'confirmation_number'], ['aviso', 'Avisos', 'campaign'], ['evento', 'Eventos', 'celebration'], ['importante', 'Importantes', 'priority_high'], ['novedad', 'Novedades', 'auto_awesome']];
    const spCur = SAV.find((a) => a.id === (st.spId || 'a3'));
    const SFAQ = [
      ['¿Cómo pido un viaje?', 'Selecciona origen y destino, confirma la recogida, elige la categoría y la tarifa. Express buscará conductores cercanos.'],
      ['¿Cómo sé dónde está el conductor?', 'Cuando el conductor esté asignado, el mapa muestra su ubicación y la ruta hacia la recogida. Durante el viaje muestra conductor → destino.'],
      ['¿Qué pasa cuando el conductor llega?', 'Recibirás una notificación y un contador de 5 minutos. Toca “Ya voy” para avisarle al conductor que estás bajando.'],
      ['¿Para qué sirve el PIN?', 'El PIN confirma que abordaste el vehículo correcto. Compártelo con el conductor únicamente cuando estés listo para iniciar el viaje.'],
      ['¿Qué métodos de pago acepta Express?', 'La aplicación muestra únicamente los métodos de pago disponibles para tu viaje y tu zona.'],
      ['¿Dónde veo mis viajes anteriores?', 'Abre Perfil → Historial o la pestaña Historial. Puedes abrir cada viaje para revisar ruta, tarifa, pago y estado.'],
    ];
    const SLEG = [
      ['Términos y condiciones', 'El uso de Express implica respetar las reglas de seguridad, pagos, cancelaciones y conducta de la plataforma. Para verificar tu identidad se te puede pedir tu carnet boliviano y una selfie, y comparar tu rostro con el carnet. Cuando llueve puede sumarse un adicional por lluvia que ves antes de confirmar. La versión legal publicada por Express es la que prevalece.'],
      ['Privacidad', 'Express utiliza datos de cuenta, ubicación y servicio únicamente para operar viajes, seguridad, soporte y funciones de la plataforma según sus políticas aplicables. Si se activa la verificación de identidad, tratamos la foto de tu carnet y tu selfie (dato biométrico) solo para ese fin. Datos del tiempo: MET Norway (CC BY 4.0).'],
    ];
    const spC = st.spCSim || 0;
    const spM = spC === 1 || spC === 2 ? [] : (st.spMsg || [[1, 'Hola, dejé un paraguas en la moto.'], [0, 'Hola, Juan. Vamos a preguntarle al conductor y te avisamos por aquí.']]);
    const spSend = () => { const t = (st.spDraft || '').trim(); if (t && spC !== 2) set({ spMsg: [...spM, [1, t]], spDraft: '', spCSim: 0 }); };
    // servicio terminado: [id, tipo, nombre, detalle, ¿ya calificado?]
    const SRT = [
      ['r1', 'ride', 'Viaje con Carlos Rojas', 'Mall Zofri · 21/12 · ' + money(3000), 0], ['r2', 'delivery', 'Envío con Pedro Díaz', 'Playa Cavancha · 20/12 · ' + money(2500), 0], ['r3', 'shop', 'Sabores del Puerto', '2 productos · 20/12 · ' + money(9800), 0],
      ['r4', 'ride', 'Viaje con Luis Soto', 'Terminal Rodoviario · 19/12 · ' + money(3500), 1], ['r5', 'shop', 'Súper Central', '4 productos · 18/12 · ' + money(8400), 1], ['r6', 'ride', 'Viaje con Carlos Rojas', 'Mallplaza Iquique · 17/12 · ' + money(2800), 1],
    ].map((a) => ({ id: a[0], k: a[1], name: a[2], sub: a[3].replace('$ ', '$\u00a0'), done: !!a[4] || !!(st.spDone || {})[a[0]], icon: { ride: 'two_wheeler', delivery: 'local_shipping', shop: 'storefront' }[a[1]] }));
    const spR = st.spRSim || 0, sLine = (n) => 'display: flex; align-items: center; gap: 12px; padding: 12px 14px; border-top: ' + (n ? '1px solid #E5E7EB' : 'none');
    const spT = spR === 1 ? [] : SRT.filter((r) => !r.done), spDn = spR === 1 ? [] : SRT.filter((r) => r.done);
    const spRow = (r, n) => ({ ...r, style: sLine(n), rate: () => set({ srId: r.id, srN: 5, srP: '' }) });
    const sr = SRT.find((r) => r.id === st.srId), srN = st.srN || 5;
    const spK = st.spK || [], sRowB = (n) => 'width: 100%; min-height: 56px; box-sizing: border-box; border: none; border-top: ' + (n ? '1px solid #E5E7EB' : 'none') + '; background: #FFFFFF; font-family: inherit; color: #111827; text-align: left; cursor: pointer; padding: 10px 16px; display: flex; align-items: center; gap: 10px';
    const spVal = (k) => (e) => set({ [k]: e.target.value });
    Object.assign(v, {
      spAvisos: st.screen === 'avisos', spAviso: st.screen === 'aviso', spHelp: st.screen === 'soporte', spChat: st.screen === 'chat', spRates: st.screen === 'ratings', spContacts: st.screen === 'contacts', spPriv: st.screen === 'privacy',
      spBack: () => set({ screen: (st.spFrom || {})[st.screen] || spDef[st.screen], oToast: '', spFOpen: false }),
      spGoAvisos: () => spGo('avisos', { spF: 'all' }), spGoRate: () => spGo('ratings'), spGoHelp: () => spGo('soporte'), spGoChat: () => spGo('chat'), spGoContacts: () => spGo('contacts'), spGoPriv: () => spGo('privacy'),
      spNew: String(spNew), spHasNew: spNew > 0, spBell: spNew ? 'Avisos, ' + spNew + ' sin leer' : 'Avisos', spLink: () => set(oToast('En la app se abre el enlace en el navegador.')),
      spASim: () => set({ spASim: (spS + 1) % 3, spF: 'all' }), spASimLabel: ['Simular: normal ›', 'Simular: vacío ›', 'Simular: error ›'][spS], spAErr: spS === 2, spARetry: () => set({ spASim: 0 }),
      spANone: spS !== 2 && !spList.length, spANoneT: spAll.length ? 'No hay avisos en este filtro' : 'No tienes avisos', spASome: spList.length > 0,
      spARows: spList.map((a) => { const u = !spRd[a.id], rd = { spRead: { ...(st.spRead || {}), [a.id]: true } }; return { ...a, fresh: u, tag: spTag(a),
        open: () => spGo('aviso', { ...rd, spId: a.id }),
        style: 'width: 100%; box-sizing: border-box; flex: none; display: flex; align-items: flex-start; gap: 12px; padding: 12px; border-radius: 16px; background: #FFFFFF; font-family: inherit; color: #111827; text-align: left; cursor: pointer; border: 1px solid ' + (u ? (a.hot ? '#D92D20' : '#A9C2F0') : '#E5E7EB'),
        tile: 'width: 56px; height: 56px; flex: none; border-radius: 12px; display: flex; align-items: center; justify-content: center; ' + (a.hot ? 'color: #D92D20; background: #FEF2F2' : 'color: #0B57D0; background: #E6EEFC'),
        tst: 'flex: 1; font-size: 15px; line-height: 1.25; font-weight: ' + (u ? 900 : 700), dot: 'width: 9px; height: 9px; flex: none; border-radius: 5px; background: ' + (a.hot ? '#D92D20' : '#0B57D0') }; }),
      spOpenF: () => set({ spFOpen: true }), spFClose: () => set({ spFOpen: false }), spFOpen: st.screen === 'avisos' && !!st.spFOpen, spFOn: spS !== 2 && spF !== 'all', spFName: SFL.find((x) => x[0] === spF)[1], spFClear: () => set({ spF: 'all' }),
      spFBtn: 'width: 44px; height: 44px; border: none; border-radius: 22px; padding: 0; display: flex; align-items: center; justify-content: center; cursor: pointer; ' + (spF === 'all' ? 'background: transparent; color: #111827' : 'background: #E6EEFC; color: #0B57D0'),
      spFs: SFL.map(([k, name, icon]) => ({ name, icon, on: k === spF, pick: () => set({ spF: k, spFOpen: false }), style: 'display: flex; align-items: center; gap: 14px; min-height: 54px; padding: 0 12px; border: none; border-radius: 16px; font-family: inherit; font-size: 16px; text-align: left; cursor: pointer; ' + (k === spF ? 'background: #E6EEFC; color: #0B57D0; font-weight: 900' : 'background: transparent; color: #111827; font-weight: 700') })),
      sa: { ...spCur, tag: spTag(spCur) },
      spFaq: SFAQ.map(([q, a], n) => ({ q, a, on: st.spQ === n, icon: st.spQ === n ? 'expand_less' : 'expand_more', style: sRowB(n), open: () => set({ spQ: st.spQ === n ? -1 : n }) })),
      spLegal: SLEG.map(([name], n) => ({ name, style: sRowB(n), open: () => set({ spL: n + 1 }) })), spLeg: st.screen === 'soporte' && !!st.spL, spLegT: st.spL ? SLEG[st.spL - 1][0] : '', spLegB: st.spL ? SLEG[st.spL - 1][1] : '', spLegNo: () => set({ spL: 0 }),
      spCSim: () => set({ spCSim: (spC + 1) % 3 }), spCSimLabel: ['Simular: con mensajes ›', 'Simular: primera vez ›', 'Simular: error ›'][spC], spCErr: spC === 2, spCNone: spC === 1, spDraft: st.spDraft || '', spType: spVal('spDraft'), spKey: (e) => { if (e.key === 'Enter') spSend(); }, spSend,
      spMsgs: spM.map(([me, t]) => ({ t, them: !me, wrap: 'display: flex; flex-direction: column; gap: 3px; max-width: 82%; align-self: ' + (me ? 'flex-end' : 'flex-start'), style: 'padding: 10px 14px; border-radius: 16px; font-size: 14.5px; line-height: 1.4; overflow-wrap: anywhere; ' + (me ? 'background: #0B57D0; color: #FFFFFF' : 'background: #FFFFFF; border: 1px solid #E5E7EB') })),
      spRSim: () => set({ spRSim: (spR + 1) % 3 }), spRSimLabel: ['Simular: normal ›', 'Simular: sin datos ›', 'Simular: error ›'][spR], spRErr: spR === 2, spROk: spR !== 2, spRRetry: () => set({ spRSim: 0 }),
      spAvg: spR === 1 ? '—' : '4.92', spRange: spR === 1 ? 'Sin rango todavía' : 'Excelente', spCnt: spR === 1 ? '0 calificaciones recibidas' : '18 calificaciones recibidas',
      spTodo: String(spT.length), spHasTodo: spT.length > 0, spNoTodo: !spT.length, spTodoL: spT.map(spRow), spHasDone: spDn.length > 0, spDoneL: spDn.map(spRow),
      spPend: st.screen === 'home' && !!st.spPd && !(st.spDone || {}).r1, spPendGo: () => set({ srId: 'r1', srN: 5, srP: '' }),
      srIs: !!sr, srPriv: !!sr && sr.k !== 'shop', srShop: !!sr && sr.k === 'shop', srTitle: !sr ? '' : { ride: 'Califica al conductor', delivery: 'Califica al repartidor', shop: 'Califica tu pedido' }[sr.k], srLater: 'Después',
      srLines: [{ name: 'Pollo asado con arroz' }, { name: 'Empanadas de queso (3 un.)' }], srWhat: spVal('srP'), srHint: sr && sr.k === 'shop' ? (st.srP && !st.srP.startsWith('El comercio') ? 'Opinión del producto' : 'Opinión del comercio') : 'Comentario privado opcional',
      srStars: [1, 2, 3, 4, 5].map((n) => ({ name: n + (n === 1 ? ' estrella' : ' estrellas'), icon: n <= srN ? 'star' : 'star_border', pick: () => set({ srN: n }) })), srNo: () => set({ srId: '' }), srYes: () => set({ srId: '', spDone: { ...(st.spDone || {}), [sr.id]: true }, ...oToast('Gracias por tu calificación.') }),
      spKNone: !spK.length, spKSome: spK.length > 0, spKs: spK.map((c, n) => ({ ...c, style: sLine(n) })), spKAdd: () => set({ spKO: true, spKName: '', spKPhone: '' }), spKIs: st.screen === 'contacts' && !!st.spKO, spKNo: () => set({ spKO: false }), spKName: st.spKName || '', spKPhone: st.spKPhone || '', spKN: spVal('spKName'), spKP: spVal('spKPhone'),
      spKYes: () => { const n = (st.spKName || '').trim(), p = (st.spKPhone || '').trim(); if (n && p) set({ spKO: false, spK: [...spK, { name: n, phone: '+56 ' + p }] }); },
      spDel: () => set({ spD: 1 }), spD1: st.screen === 'privacy' && st.spD === 1, spD2: st.screen === 'privacy' && st.spD === 2, spDNo: () => set({ spD: 0 }), spDGo: () => set({ spD: 2, spDTxt: '' }), spDTxt: st.spDTxt || '', spDT: spVal('spDTxt'),
      spDYes: () => set((st.spDTxt || '').trim().toUpperCase() === 'ELIMINAR' ? { spD: 0, screen: 'home', ...oToast('Tu cuenta y datos asociados fueron eliminados.') } : { spD: 0, ...oToast('La confirmación no coincide. No se eliminó la cuenta.') }),
    });
    // Las notificaciones de viajes y pedidos no se guardan en Avisos: solo llevan a su pantalla.
    v.spPush = st.screen === 'push';
    // Terminado (completado, entregado o cancelado): ese mismo viaje o pedido en Historial, por su ID.
    const spH = (ty, sv) => { const h = HIST.find((x) => x.g !== 'p' && ty.includes(x.ty) && x.st === sv); return () => set(h.ride ? { ...jumps.history, hId: h.id } : { ...jumps.history, ...oHist(h) }); };
    v.spPs = [
      ['Viaje activo', 'Tu conductor llegó', 'Lleva al viaje en curso', () => set(jumps.arrived)],
      ['El viaje ya no está activo', 'Tu conductor llegó', 'Lleva a Inicio', () => set(jumps.home)],
      ['Viaje terminado', 'Viaje completado', 'Lleva a ese viaje en Historial', spH(['moto', 'auto'], '')],
      ['Viaje cancelado', 'Viaje cancelado', 'Lleva a ese viaje en Historial', spH(['moto', 'auto'], 'Cancelado')],
      ['Pedido activo', 'Tu pedido está en camino', 'Lleva al seguimiento del pedido', () => set({ ...jumps.o_way, oFrom: '' })],
      ['Pedido terminado', 'Pedido entregado', 'Lleva a ese pedido en Historial', spH(['restaurants'], '')],
      ['Pedido cancelado', 'Pedido cancelado', 'Lleva a ese pedido en Historial', spH(['restaurants'], 'Cancelado')],
      ['Enviada por Express', 'Promoción de ejemplo', 'Abre la promoción en Avisos', () => set({ screen: 'aviso', spId: 'a4', spFrom: {} })],
    ].map(([when, t, b, go]) => ({ when, t, b, go, aria: when + ': ' + t }));
    const spZ = { plan: false, sched: false, hId: null, spFrom: {}, srId: '', oToast: '', spFOpen: false, spKO: false, spD: 0, spL: 0 };
    jumps.homerate = { ...spZ, screen: 'home', homeSet: 0, spPd: true, spDone: {} };
    for (const k of ['home', 'homeone']) jumps[k] = { ...jumps[k], spPd: false, srId: '' };
    Object.assign(jumps, { push: { ...spZ, screen: 'push' }, avisos: { ...spZ, screen: 'avisos', spASim: 0, spF: 'all', spRead: {} }, aviso: { ...spZ, screen: 'aviso', spId: 'a3' }, soporte: { ...spZ, screen: 'soporte', spQ: 0 }, chat: { ...spZ, screen: 'chat', spCSim: 0 }, ratings: { ...spZ, screen: 'ratings', spRSim: 0, spDone: {} }, contacts: { ...spZ, screen: 'contacts' }, privacy: { ...spZ, screen: 'privacy' } });
    if (st.screen === 'home' && st.spPd && !st.homeSet && !st.sched) current = 'homerate';
'''
