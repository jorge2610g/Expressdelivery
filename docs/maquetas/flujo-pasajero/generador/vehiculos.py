# Ilustraciones de vehículos de Express (vista lateral, viewBox 0 0 120 72)
def wheel(cx,cy,r,uid):
    return (f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="#1F2937"/>'
            f'<circle cx="{cx}" cy="{cy}" r="{r*0.62:.1f}" fill="url(#rim{uid})"/>'
            f'<circle cx="{cx}" cy="{cy}" r="{r*0.22:.1f}" fill="#4B5563"/>')
def defs(uid,body1,body2):
    return (f'<defs><linearGradient id="b{uid}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{body1}"/><stop offset="1" stop-color="{body2}"/></linearGradient>'
            f'<linearGradient id="g{uid}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#E6EEFC"/><stop offset="1" stop-color="#A9C2F0"/></linearGradient>'
            f'<radialGradient id="rim{uid}" cx=".4" cy=".35" r=".8"><stop offset="0" stop-color="#F3F4F6"/><stop offset="1" stop-color="#9CA3AF"/></radialGradient>'
            f'<radialGradient id="sh{uid}" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#111827" stop-opacity=".28"/><stop offset="1" stop-color="#111827" stop-opacity="0"/></radialGradient></defs>')
def shadow(uid,cx,w): return f'<ellipse cx="{cx}" cy="66" rx="{w}" ry="4" fill="url(#sh{uid})"/>'

def moto(uid='m'):
    return (f'<svg viewBox="0 0 120 72" xmlns="http://www.w3.org/2000/svg">{defs(uid,"#3B82F6","#0B57D0")}{shadow(uid,60,46)}'
      # escape
      '<path d="M44 50 L70 50 Q74 50 74 53 L46 54 Z" fill="#9CA3AF"/>'
      # horquilla y basculante
      '<path d="M88 30 L97 52" stroke="#4B5563" stroke-width="4" stroke-linecap="round"/>'
      '<path d="M62 46 L30 53" stroke="#374151" stroke-width="5" stroke-linecap="round"/>'
      + wheel(30,53,12,uid) + wheel(96,53,12,uid) +
      # motor
      '<rect x="52" y="38" width="20" height="13" rx="3" fill="#4B5563"/>'
      '<rect x="55" y="41" width="14" height="3" rx="1.5" fill="#6B7280"/>'
      # cuerpo / carenado
      f'<path d="M38 40 Q40 30 52 29 L74 27 Q82 20 90 21 L96 24 Q99 28 94 32 L84 40 Q78 45 70 44 L48 46 Q40 46 38 40 Z" fill="url(#b{uid})"/>'
      # tanque brillo
      '<path d="M60 29 Q70 25 80 26 Q74 30 62 32 Z" fill="#FFFFFF" fill-opacity=".35"/>'
      # asiento
      '<path d="M36 33 Q40 26 54 27 L60 28 Q56 32 46 33 Z" fill="#111827"/>'
      # guardabarros trasero
      '<path d="M18 46 Q22 37 34 38" stroke="url(#b'+uid+')" stroke-width="5" fill="none" stroke-linecap="round"/>'
      # manubrio y faro
      '<path d="M86 22 L82 14 L76 13" stroke="#111827" stroke-width="3" fill="none" stroke-linecap="round"/>'
      '<path d="M96 25 Q102 26 101 31 L96 31 Z" fill="#FDE68A"/>'
      '</svg>')

def car(uid,body1,body2,long=False):
    if not long:
        body=('M12 50 L12 39 Q12 34 17 33 L23 27 Q27 23 35 23 L70 23 Q80 23 88 32 L104 35 Q110 37 110 46 L110 50 Q110 54 106 54 L16 54 Q12 54 12 50 Z')
        win=('M24 32 L28 28 Q30 26 35 26 L52 26 L52 32 Z','M56 26 L70 26 Q77 26 83 32 L56 32 Z')
        w1,w2=(32,88); door=54
    else:
        body=('M6 50 L6 30 Q7 16 18 15 L80 15 Q90 16 98 29 L110 32 Q116 34 116 44 L116 50 Q116 54 112 54 L10 54 Q6 54 6 50 Z')
        win=('M12 30 L13 22 Q14 19 20 19 L46 19 L46 30 Z','M50 19 L78 19 Q86 20 93 30 L50 30 Z')
        w1,w2=(28,94); door=48
    s=(f'<svg viewBox="0 0 120 72" xmlns="http://www.w3.org/2000/svg">{defs(uid,body1,body2)}{shadow(uid,61,52)}'
       f'<path d="{body}" fill="url(#b{uid})"/>'
       f'<path d="{win[0]}" fill="url(#g{uid})"/><path d="{win[1]}" fill="url(#g{uid})"/>'
       f'<path d="M{door} 24 L{door} 52" stroke="#111827" stroke-opacity=".18" stroke-width="1.2"/>'
       f'<path d="M18 41 L108 41" stroke="#FFFFFF" stroke-opacity=".28" stroke-width="2"/>'
       f'<rect x="{door+6}" y="38" width="7" height="2" rx="1" fill="#111827" fill-opacity=".35"/>'
       f'<path d="M106 39 Q111 40 111 44 L104 43 Z" fill="#FDE68A"/>'
       f'<rect x="{13 if not long else 6}" y="38" width="4" height="5" rx="1.5" fill="#EF4444"/>')
    if long:
        s+='<path d="M16 14 L78 14" stroke="#D1D5DB" stroke-width="2.4" stroke-linecap="round"/>'
    s+=wheel(w1,53,10.5,uid)+wheel(w2,53,10.5,uid)+'</svg>'
    return s

ECON=lambda: car('e','#3B82F6','#0B57D0')
PLUS=lambda: car('p','#1E40AF','#0B3E91',long=True)
MOTO=moto
