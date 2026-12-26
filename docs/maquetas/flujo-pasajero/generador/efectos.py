"""Efectos de movimiento: la foto crece, el producto vuela y la ruta se dibuja.

proto.py inserta HTML y CLASS en la maqueta. Aquí las llaves van normales, sin doblar.
Solo se anima transform, opacity, stroke-dashoffset (y el radio de la foto que vuela). No se usa
fill «forwards»: al terminar, cada pantalla queda igual que sin efectos.
En la plantilla los efectos se enganchan con atributos data-*.
"""

# Capa vacía dentro del teléfono para lo que vuela; React no toca su contenido
HTML = '<div data-fx aria-hidden="true" style="position:absolute;inset:0;overflow:clip;pointer-events:none;z-index:20"></div>'

CLASS = r"""
  // ---- Efectos de movimiento (generador/efectos.py) ----
  fxStart() { this.fxAnims = new Set(); this.fxNodes = new Set();
    this.fxTap = (e) => this.fxOnTap(e); document.addEventListener('click', this.fxTap, true); }
  fxStop() { document.removeEventListener('click', this.fxTap, true); this.fxClear(); }
  fxQuieto() { return window.matchMedia('(prefers-reduced-motion: reduce)').matches || !Element.prototype.animate; }
  fxGo(el, frames, opts, end) { const a = el.animate(frames, { fill: 'backwards', ...opts }); this.fxAnims.add(a);
    a.onfinish = () => { this.fxAnims.delete(a); if (end) end(); }; return a; }
  fxAdd(parent, css) { const d = document.createElement('div'); d.setAttribute('aria-hidden', 'true'); d.style.cssText = 'position:absolute;pointer-events:none;box-sizing:border-box;' + css; parent.appendChild(d); this.fxNodes.add(d); return d; }
  fxDrop(d) { d.remove(); this.fxNodes.delete(d); }
  fxClear() { if (!this.fxAnims) return; for (const a of this.fxAnims) { a.onfinish = null; a.cancel(); } this.fxAnims.clear();
    for (const d of this.fxNodes) d.remove(); this.fxNodes.clear(); if (this.fxRolls) { for (const r of this.fxRolls) r.undo(); this.fxRolls.clear(); } }
  // medidas en píxeles del teléfono (el lienzo puede estar escalado)
  fxRect(el) { const fx = document.querySelector('[data-fx]'), o = fx.getBoundingClientRect(), k = o.width / fx.offsetWidth || 1, r = el.getBoundingClientRect();
    return { x: (r.left - o.left) / k, y: (r.top - o.top) / k, w: r.width / k, h: r.height / k }; }
  // a la vista: al menos el 60 % dentro del teléfono y de cada zona con desplazamiento
  fxVisible(el) { const r = el.getBoundingClientRect(); let x0 = r.left, y0 = r.top, x1 = r.right, y1 = r.bottom;
    for (let p = el.parentElement; p; p = p.parentElement) { if (getComputedStyle(p).overflowX === 'visible' && getComputedStyle(p).overflowY === 'visible') continue;
      const q = p.getBoundingClientRect(); x0 = Math.max(x0, q.left); y0 = Math.max(y0, q.top); x1 = Math.min(x1, q.right); y1 = Math.min(y1, q.bottom); if (p.querySelector(':scope > [data-fx]')) break; }
    return r.width > 0 && Math.max(0, x1 - x0) * Math.max(0, y1 - y0) >= .6 * r.width * r.height; }
  fxEase(t) { // cubic-bezier(.2,.8,.2,1)
    const b = (u, a, c) => 3 * a * u * (1 - u) * (1 - u) + 3 * c * u * u * (1 - u) + u * u * u; let lo = 0, hi = 1;
    for (let i = 0; i < 24; i++) { const m = (lo + hi) / 2; if (b(m, .2, .2) < t) lo = m; else hi = m; } return b((lo + hi) / 2, .8, 1); }

  fxOnTap(e) { const t = e.target.closest && e.target.closest('button'); if (!t) return;
    const tel = document.querySelector('[data-fx]'); if (!tel || !tel.parentElement.contains(t)) { this.fxDe = null; return; }
    if (this.fxQuieto()) return;
    if (t.dataset.foto) { const ph = t.querySelector('.ph'); if (!ph) return; const same = [...document.querySelectorAll('[data-foto]')].filter((x) => x.dataset.foto === t.dataset.foto);
      this.fxDe = { name: t.dataset.foto, n: same.indexOf(t) };
      this.fxPend = { tipo: 'ida', r: this.fxRect(ph), img: getComputedStyle(ph).backgroundImage, rad: parseFloat(getComputedStyle(ph).borderTopLeftRadius) || 0 };
      // la tarjeta ya trae la foto del local: se entra sin esqueleto de carga
      this.skSeen = this.skSeen || { [this.skScr]: 1 }; this.skSeen.shop = 1; }
    else if (t.dataset.volver) { const c = document.querySelector('[data-cover]'); if (this.fxDe && c) this.fxPend = { tipo: 'vuelta', r: this.fxRect(c), visible: this.fxVisible(c) }; }
    else if (t.dataset.agrega) { const hoja = t.closest('[role="dialog"]'), foto = hoja && hoja.querySelector('[data-prodfoto]');
      const src = foto ? foto.querySelector('.mi') : t, sup = !!document.querySelector('input[aria-label="Buscar en la tienda"]') || (src && src.textContent === 'shopping_basket');
      const bar = this.fxBar(), icon = document.querySelector('[data-carrito="icono"]');
      this.fxPend = { tipo: 'vuela', r: this.fxRect(src), carro: this.state.oCart, ic: sup ? 'shopping_basket' : 'fastfood',
        barra: bar ? this.fxTexto(bar) : '', badge: icon ? this.fxBadge(icon) : '' }; } }
  fxBar() { return [...document.querySelectorAll('[data-carrito="barra"]')].pop() || null; }
  // el texto de la barra sin las capas de la cifra que rueda
  fxTexto(el) { return [...el.childNodes].filter((n) => !(n.nodeType === 1 && n.getAttribute('aria-hidden'))).map((n) => n.textContent).join(''); }
  fxBadge(icon) { const b = [...icon.children].find((c) => !c.classList.contains('mi')); return b ? b.textContent : '0'; }

  componentDidUpdate() { if (!this.fxAnims) return; const p = this.fxPend; this.fxPend = null;
    const scr = this.state.screen; if (this.fxScr !== undefined && this.fxScr !== scr) this.fxClear(); this.fxScr = scr;
    // otro cambio del carrito durante un vuelo: se ve al instante la cifra real
    if (this.fxCart !== this.state.oCart && !(p && p.tipo === 'vuela') && this.fxRolls) { for (const r of this.fxRolls) r.undo(); this.fxRolls.clear(); }
    this.fxCart = this.state.oCart;
    if (!['shop', 'cart', 'checkout', 'market'].includes(scr)) this.fxDe = null;
    if (p && p.tipo === 'ida') this.fxIda(p); else if (p && p.tipo === 'vuelta') this.fxVuelta(p); else if (p && p.tipo === 'vuela' && p.carro !== this.state.oCart) this.fxVuela(p);
    this.fxRuta(); }

  // ---- 1) La foto crece ----
  fxFly(parent, from, to, rad0, rad1, img, ms) { // capa puesta en «to», que sale de «from»
    const box = this.fxAdd(parent, 'left:0;top:0;width:100%;height:100%;overflow:hidden;transform-origin:0 0;'), pic = this.fxAdd(box, 'inset:0;background-size:cover;background-position:center;');
    pic.style.backgroundImage = img; const A = [], B = [];
    for (let i = 0; i <= 24; i++) { const k = this.fxEase(i / 24), mix = (a, b) => a + (b - a) * k; const sx = mix(from.w, to.w) / to.w, sy = mix(from.h, to.h) / to.h, u = Math.max(sx, sy), r = mix(rad0, rad1);
      A.push({ transform: `translate(${mix(from.x, to.x) - to.x}px, ${mix(from.y, to.y) - to.y}px) scale(${sx}, ${sy})`, borderRadius: `${r / sx}px / ${r / sy}px` });
      B.push({ transform: `scale(${u / sx}, ${u / sy})` }); }
    this.fxGo(box, A, { duration: ms, fill: 'both' }); this.fxGo(pic, B, { duration: ms, fill: 'both' }); return { box, pic }; }
  fxIda(p) { const c = document.querySelector('[data-cover]'); if (!c) return; const to = this.fxRect(c);
    const antes = c.style.position; c.style.position = 'relative';
    const f = this.fxFly(c, p.r, to, p.rad, 0, p.img, 380);
    // al llegar se funde con la portada del local tal como es hoy
    this.fxGo(f.box, [{ opacity: 1 }, { opacity: 0 }], { duration: 110, delay: 370, fill: 'both' }, () => { this.fxDrop(f.pic); this.fxDrop(f.box); c.style.position = antes; });
    // el resto del local entra después, escalonado
    const resto = [], fin = document.querySelector('[data-fx]').parentElement;
    for (let n = c; n.parentElement && n.parentElement !== fin; n = n.parentElement) for (const s of n.parentElement.children) if (s !== n && s.offsetHeight) resto.push(s);
    resto.sort((a, b) => (a.compareDocumentPosition(b) & 4 ? -1 : 1));
    resto.forEach((el, i) => this.fxGo(el, [{ opacity: 0, transform: 'translateY(12px)' }, { opacity: 1, transform: 'translateY(0)' }], { duration: 160, delay: 300 + Math.min(i, 5) * 40, easing: 'ease-out', composite: 'replace' })); }
  fxVuelta(p) { const de = this.fxDe; this.fxDe = null; if (!de || document.querySelector('[data-cover]')) { this.fxDe = de; return; }
    if (this.state.screen !== 'market') return; const fx = document.querySelector('[data-fx]');
    const card = [...document.querySelectorAll('[data-foto]')].filter((x) => x.dataset.foto === de.name)[de.n], ph = card && card.querySelector('.ph');
    if (p.visible && ph && this.fxVisible(ph)) { const to = this.fxRect(ph), hueco = this.fxAdd(fx, `left:${to.x}px;top:${to.y}px;width:${to.w}px;height:${to.h}px;`);
      const f = this.fxFly(hueco, { x: p.r.x - to.x, y: p.r.y - to.y, w: p.r.w, h: p.r.h }, { x: 0, y: 0, w: to.w, h: to.h }, 0, parseFloat(getComputedStyle(ph).borderTopLeftRadius) || 0, getComputedStyle(ph).backgroundImage, 300);
      this.fxGo(ph, [{ opacity: 0 }, { opacity: 0 }], { duration: 300 });
      this.fxGo(f.pic, [{ opacity: 0 }, { opacity: 1, offset: .25 }, { opacity: 1 }], { duration: 300, composite: 'replace' });
      this.fxGo(hueco, [{ opacity: 1 }, { opacity: 1 }], { duration: 300 }, () => { this.fxDrop(f.pic); this.fxDrop(f.box); this.fxDrop(hueco); }); }
    else { const velo = this.fxAdd(fx, 'inset:0;background:#FFFFFF;opacity:0;');
      this.fxGo(velo, [{ opacity: 1 }, { opacity: 0 }], { duration: 250, easing: 'ease-out' }, () => this.fxDrop(velo)); } }

  // ---- 2) El producto vuela ----
  fxVuela(p) { const fx = document.querySelector('[data-fx]'), bar = this.fxBar(), icon = document.querySelector('[data-carrito="icono"]');
    const target = bar && this.fxVisible(bar) ? bar : icon; if (!target) return;
    // la barra que aparece por primera vez sube suave
    const nueva = target === bar && !p.barra;
    const to = this.fxRect(target), x1 = to.x + to.w / 2, y1 = to.y + to.h / 2;
    if (nueva) this.fxGo(bar, [{ opacity: 0, transform: 'translateY(40px)' }, { opacity: 1, transform: 'translateY(0)' }], { duration: 260, easing: 'cubic-bezier(.2,.8,.2,1)' });
    const x0 = p.r.x + p.r.w / 2, y0 = p.r.y + p.r.h / 2;
    const d = this.fxAdd(fx, `left:${x1 - 22}px;top:${y1 - 22}px;width:44px;height:44px;border-radius:22px;background:#E6EEFC;border:2px solid #FFFFFF;box-shadow:0 4px 12px rgba(17,24,39,0.3);display:flex;align-items:center;justify-content:center;`);
    const ic = document.createElement('span'); ic.className = 'mi'; ic.textContent = p.ic; ic.style.cssText = 'font-size:24px;color:#0B57D0'; d.appendChild(ic);
    const alto = Math.min(120, Math.max(50, Math.abs(y1 - y0) * .3)), K = [];
    for (let i = 0; i <= 20; i++) { const t = i / 20, k = t * t * (3 - 2 * t);
      K.push({ transform: `translate(${(x0 - x1) * (1 - k)}px, ${(y0 - y1) * (1 - k) - alto * Math.sin(Math.PI * k)}px) scale(${1 - .6 * k})`, opacity: t > .9 ? (1 - t) * 10 : 1 }); }
    const roll = this.fxRoll(target, target === bar ? p : null, p);
    this.fxGo(d, K, { duration: 520, fill: 'both' }, () => { this.fxDrop(d);
      this.fxGo(target, [{ transform: 'scale(1)' }, { transform: 'scale(1.06)' }, { transform: 'scale(1)' }], { duration: 180, composite: 'add' });
      roll(); }); }
  // cifras: se sigue viendo la anterior hasta que llega el producto y entonces rueda a la nueva
  fxRoll(target, esBarra, p) { this.fxRolls = this.fxRolls || new Set();
    for (const r of [...this.fxRolls]) if (r.target === target) { r.undo(); this.fxRolls.delete(r); }
    const trozos = [];
    if (esBarra) { const re = /Ver carrito · (\d+)(?: · (.+))?$/, now = target.textContent.match(re), old = p.barra.match(re);
      if (now) { const tw = document.createTreeWalker(target, NodeFilter.SHOW_TEXT), nodes = []; while (tw.nextNode()) nodes.push(tw.currentNode);
        const all = nodes.map((n) => n.data).join(''), at = (i) => { for (const n of nodes) { if (i <= n.length) return [n, i]; i -= n.length; } return [nodes[nodes.length - 1], nodes[nodes.length - 1].length]; };
        const pon = (val, prev, from) => { const i = all.indexOf(val, from); if (i < 0 || val === prev) return; const g = document.createRange(); g.setStart(...at(i)); g.setEnd(...at(i + val.length)); trozos.push({ rect: g.getBoundingClientRect(), val, prev }); };
        const ini = all.indexOf('Ver carrito · ') + 14; pon(now[1], old ? old[1] : '0', ini);
        if (now[2]) pon(now[2], old && old[2] ? old[2] : now[2].replace(/\d[\d.,]*/, '0'), ini + now[1].length); } }
    else { const b = [...target.children].find((c) => !c.classList.contains('mi')); if (b && b.textContent !== p.badge) trozos.push({ rect: b.getBoundingClientRect(), val: b.textContent, prev: p.badge || '0', el: b }); }
    const antes = target.style.position; if (getComputedStyle(target).position === 'static') target.style.position = 'relative';
    const base = target.getBoundingClientRect(), k = base.width / target.offsetWidth || 1, st = getComputedStyle(target), cajas = [];
    for (const t of trozos) { const es = t.el ? getComputedStyle(t.el) : st, ancho = Math.max(t.rect.width / k + 2, String(t.prev).length * parseFloat(es.fontSize) * .62);
      const caja = this.fxAdd(target, `left:${(t.rect.left - base.left) / k + t.rect.width / k / 2 - ancho / 2 - target.clientLeft}px;top:${(t.rect.top - base.top) / k - target.clientTop}px;width:${ancho}px;height:${t.rect.height / k}px;overflow:hidden;white-space:nowrap;text-align:center;line-height:${t.rect.height / k}px;border-radius:${t.el ? es.borderRadius : '0'};`);
      caja.style.background = es.backgroundColor; caja.style.color = es.color; caja.style.font = `${es.fontWeight} ${es.fontSize}/${t.rect.height / k}px ${es.fontFamily}`;
      const txt = (v) => { const s = this.fxAdd(caja, 'left:0;right:0;top:0;'); s.textContent = v; return s; };
      cajas.push({ caja, a: txt(t.prev), b: txt(t.val) }); cajas[cajas.length - 1].b.style.transform = 'translateY(100%)'; }
    const rec = { target, undo: () => { for (const c of cajas) { this.fxDrop(c.a); this.fxDrop(c.b); this.fxDrop(c.caja); } target.style.position = antes; } };
    this.fxRolls.add(rec);
    return () => { if (!this.fxRolls.has(rec)) return; const o = { duration: 350, easing: 'cubic-bezier(.2,.8,.2,1)', fill: 'both' }; if (!cajas.length) { rec.undo(); this.fxRolls.delete(rec); return; }
      cajas.forEach((c, i) => { this.fxGo(c.a, [{ transform: 'translateY(0)' }, { transform: 'translateY(-100%)' }], o);
        this.fxGo(c.b, [{ transform: 'translateY(100%)' }, { transform: 'translateY(0)' }], o, i ? null : () => { rec.undo(); this.fxRolls.delete(rec); }); }); }; }

  // ---- 3) La ruta se dibuja ----
  fxRuta() { const seg = document.querySelector('[data-seg]'), antes = this.fxSeg;
    if (!seg) { this.fxSeg = null; return; }
    const moto = seg.querySelector('[data-moto]'), etapas = [...seg.querySelectorAll('[data-etapas] > *')];
    const marca = etapas.map((s) => s.firstElementChild && s.firstElementChild.children[1]).filter((d) => d && d.querySelector('span')), n = marca.length;
    const pos = moto ? { x: moto.offsetLeft, y: moto.offsetTop } : null; this.fxSeg = { n, pos };
    if (this.fxQuieto()) return;
    const etapa = (d, delay) => this.fxGo(d, [{ opacity: 0, transform: 'scale(.4)' }, { opacity: 1, transform: 'scale(1.2)', offset: .7 }, { opacity: 1, transform: 'scale(1)' }], { duration: 220, delay, easing: 'ease-out' });
    if (antes) { // ya estaba abierto: solo la etapa nueva y la moto que cambia de sitio
      marca.slice(antes.n).forEach((d, i) => etapa(d, i * 90));
      if (pos && antes.pos && (pos.x !== antes.pos.x || pos.y !== antes.pos.y)) this.fxGo(moto, [{ transform: `translate(${antes.pos.x - pos.x}px, ${antes.pos.y - pos.y}px)` }, { transform: 'translate(0, 0)' }], { duration: 600, easing: 'cubic-bezier(.2,.8,.2,1)' });
      return; }
    marca.forEach((d, i) => etapa(d, i * 90));
    const ruta = seg.querySelector('[data-ruta]'), casa = seg.querySelector('[data-casa]');
    if (ruta) { // con el repartidor yendo al local, el trazo también sale del local
      const desde = this.state.ord && this.state.ord.s === 'driver_assigned' ? -1 : 1; ruta.setAttribute('pathLength', '1');
      this.fxGo(ruta, [{ strokeDasharray: '1 2', strokeDashoffset: desde }, { strokeDasharray: '1 2', strokeDashoffset: 0 }], { duration: 900, easing: 'ease-in-out' }, () => ruta.removeAttribute('pathLength')); }
    if (casa) this.fxGo(casa, [{ opacity: 0, transform: 'scale(.4)' }, { opacity: 1, transform: 'scale(1.18)', offset: .55 }, { transform: 'scale(.94)', offset: .8 }, { opacity: 1, transform: 'scale(1)' }], { duration: 320, delay: 820, easing: 'ease-out' });
    if (moto) this.fxGo(moto, [{ opacity: 0 }, { opacity: 1 }], { duration: 350, delay: 500 }); }
"""
