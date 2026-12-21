"""Métodos de pago (método preferido para viajes), tal como está hoy en la app.

proto.py inserta HTML y JS en la maqueta. Aquí las llaves van normales, sin doblar.
"""
HTML = '''<sc-if value="{{wlMet}}" hint-placeholder-val="{{false}}"><div style="position:absolute;inset:0;background:#F1F3F6;font-family:Roboto,sans-serif;color:#111827;display:flex;flex-direction:column;z-index:5"><div style="height:56px;flex:none;background:#FFFFFF;display:flex;align-items:center;padding:0 10px 0 4px"><button type="button" aria-label="Volver" onClick="{{wlBack}}" style="width:48px;height:48px;border:none;background:transparent;display:flex;align-items:center;justify-content:center;cursor:pointer;padding:0"><span class="mi" style="font-size:24px;color:#111827;flex:none">arrow_back</span></button><span style="flex:1;margin-left:8px;font-size:21px;font-weight:900;white-space:nowrap">Métodos de pago</span><button type="button" onClick="{{wlCity}}" style="min-height:32px;padding:0 10px;border-radius:16px;border:1px dashed #6B7280;background:#FFFFFF;font-size:11px;font-weight:700;color:#374151;cursor:pointer;white-space:nowrap">{{wlCityLabel}}</button></div><sc-if value="{{pgErr}}" hint-placeholder-val="{{false}}"><div role="alert" style="flex:1;display:flex;align-items:center;justify-content:center;padding:24px;font-size:14px;text-align:center">No pudimos cargar los métodos de pago.</div></sc-if>
<sc-if value="{{pgOk}}" hint-placeholder-val="{{true}}"><div class="nosb" style="flex:1;min-height:0;overflow-y:auto"><div style="padding:20px"><span style="display:block;font-size:18px;font-weight:900">Método preferido para viajes</span><span style="display:block;margin:6px 0 14px;font-size:14px;line-height:1.35;color:#4B5563">Este método quedará seleccionado por defecto al pedir un viaje. Puedes cambiarlo antes de confirmar.</span>
<sc-if value="{{pgNone}}" hint-placeholder-val="{{false}}"><div style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:20px;padding:16px;display:flex;align-items:flex-start;gap:12px;font-size:14px"><span class="mio" style="font-size:24px;color:#0B57D0;flex:none">info</span><span style="flex:1;display:flex;flex-direction:column;gap:3px"><span style="font-weight:900">Sin métodos disponibles</span><span style="color:#4B5563;line-height:1.4">No hay métodos de pago disponibles por ahora.</span></span></div></sc-if>
<sc-for list="{{wlMethods}}" as="p" hint-placeholder-count="3"><button type="button" onClick="{{p.pick}}" style="{{p.style}}"><span style="{{p.tile}}"><span class="mi" style="font-size:31px">{{p.icon}}</span></span><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:4px"><span style="display:flex;align-items:center;gap:8px"><span style="font-size:18px;font-weight:900">{{p.label}}</span><span style="{{p.chip}}">{{p.chipText}}</span></span><span style="font-size:14px;line-height:1.35;color:#4B5563">{{p.sub}}</span></span><span class="mi" style="{{p.check}}">{{p.checkIcon}}</span></button></sc-for></div></div></sc-if>
<sc-if value="{{wlToast}}" hint-placeholder-val="{{false}}"><div role="status" style="position:absolute;left:16px;right:16px;bottom:18px;background:#111827;color:#FFFFFF;border-radius:8px;padding:14px 16px;font-size:14px">{{wlToast}}</div></sc-if></div></sc-if>'''
STEPS = [('pmethods','Métodos de pago'),('pmnone','Métodos de pago: sin métodos en la zona'),('pmerr','Métodos de pago: error al cargar')]

JS = r'''
    // ---- Métodos de pago (datos de ejemplo). payPref = preferido de la cuenta; pay = elegido solo para este viaje ----
    const pgS = st.pgSim || 0, pgKeys = pgS === 2 ? [] : payZ;
    const pgSub = { cash: 'El pago se entrega directamente al conductor al finalizar el viaje.', driver_qr: 'Paga directamente al QR que te indique el conductor.', wallet: 'Método disponible para este viaje.' };
    const pgSay = (m) => { clearTimeout(this.wt); this.wt = setTimeout(() => this.setState({ wlToast: '' }), 2500); return { wlToast: m }; };
    Object.assign(v, {
      wlOpen: () => set({ wlMet: true, wlToast: '' }), wlBack: () => set({ wlMet: false }), wlMet: !!st.wlMet && (st.screen === 'wallet' || st.screen === 'profile'), wlToast: st.wlToast || '',
      wlCity: () => set({ pgSim: (pgS + 1) % 5, wlToast: '' }), wlCityLabel: ['Simular: Trinidad ›', 'Simular: Iquique ›', 'Simular: sin métodos ›', 'Simular: error ›', 'Simular: no guarda ›'][pgS],
      pgErr: pgS === 3, pgOk: pgS !== 3, pgNone: pgS === 2,
      wlMethods: pgKeys.map((k) => { const on = payPref === k; const c = k === 'cash' ? '22,163,74' : '11,87,208'; return { label: PAY[k].label, icon: PAY[k].icon, sub: pgSub[k],
        pick: () => { if (on) return; set(pgS === 4 ? pgSay('No se pudo cambiar el método de pago.') : { payPref: k, pay: '', ...pgSay('Método preferido actualizado.') }); },
        style: 'width: 100%; box-sizing: border-box; margin-bottom: 12px; display: flex; align-items: center; gap: 14px; padding: 16px; border-radius: 20px; background: #FFFFFF; font-family: inherit; color: #111827; text-align: left; cursor: pointer; border: ' + (on ? '2px solid rgb(' + c + ')' : '1px solid #E5E7EB'),
        tile: 'width: 66px; height: 66px; border-radius: 18px; flex: none; display: flex; align-items: center; justify-content: center; color: rgb(' + c + '); background: rgba(' + c + ',0.11)',
        chip: 'flex: none; padding: 3px 7px; border-radius: 99px; font-size: 9px; font-weight: 800; ' + (on ? 'background: #E6EEFC; color: #0B57D0' : 'background: #F1F3F6; color: #4B5563'), chipText: on ? 'Preferido' : 'Seleccionar',
        check: 'flex: none; font-size: 24px; color: ' + (on ? 'rgb(' + c + ')' : '#4B5563'), checkIcon: on ? 'check_circle' : 'radio_button_unchecked' }; }),
    });
    const pgJ = (n) => ({ ...spZ, ...peShut, screen: 'profile', wlMet: true, pgSim: n, wlToast: '' });
    Object.assign(jumps, { pmethods: pgJ(0), pmnone: pgJ(2), pmerr: pgJ(3) });
    jumps.profile = { ...jumps.profile, wlMet: false };
    if (v.wlMet) current = pgS === 2 ? 'pmnone' : pgS === 3 ? 'pmerr' : 'pmethods';
'''
