// Piezas comunes: las mismas del portal (lib/restaurant_ui.dart).
const h=t=>String(t??'').replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const mil=n=>String(Math.round(Math.abs(n))).replace(/\B(?=(\d{3})+(?!\d))/g,'.');
const $m=n=>(emp()?'Bs ':'CLP ')+(n<0?'-':'')+mil(n);
const ic=(n,z,c)=>`<i class="ic" aria-hidden="true" style="${z?`font-size:${z}px;`:''}${c?`color:${c}`:''}">${IC[n]?`&#${IC[n]};`:'?'}</i>`;
const AZ='#01339e',VE='#15803d',AM='#d97706',MO='#7c3aed',RO='#c2413b',GR='#64748b';
const act=(a,d)=>` data-a="${h(a)}"${d?' disabled':''}`;
const btn=(t,a,o={})=>`<button class="bt ${o.k||'f'} ${o.c||''}"${act(a,o.d)}${o.s?` style="${o.s}"`:''}>${o.i?ic(o.i,o.z||20):''}${h(t)}</button>`;
const ib=(i,a,t,o={})=>`<button class="ib" title="${h(t)}" aria-label="${h(t)}"${act(a,o.d)}>${ic(i,0,o.c)}</button>`;
const sw=(on,a,o={})=>`<button class="sw ${on?'on':''} ${o.v?'v':''}" role="switch" aria-checked="${!!on}" aria-label="${h(o.t||'')}"${act(a,o.d)}></button>`;
const chip=(t,c,o={})=>`<span class="ch" style="${c?(o.solid?`background:${c};color:#fff`:`background:${c}1f;color:${c}`):''}">${o.i?ic(o.i):''}${h(t)}</span>`;
const pil=(t,on,a)=>`<button class="pl ${on?'on':''}" aria-pressed="${!!on}"${act(a)}>${h(t)}</button>`;
const card=(x,o={})=>`<div class="card ${o.c||''}" style="${o.s||''}">${x}</div>`;
const tit=(t,sub,der,ap)=>`<div class="tit ${ap?'ap':''}"><div><h3>${h(t)}</h3>${sub?`<p>${h(sub)}</p>`:''}</div>${der||''}</div>`;
const cua=(i,c)=>`<span class="cu" style="background:${c}1f">${ic(i,0,c)}</span>`;
const stat=(l,v,i,c,hi)=>card(`<div class="l1"><span>${h(l)}</span>${cua(i,c)}</div><div class="va"${!W&&String(v).length>11?' style="font-size:18px;line-height:25px"':''}>${h(v)}</div><div class="hi">${h(hi||'')}</div>`,{c:'st',s:'margin:0'});
const grid=(xs,cols,o='')=>`<div class="gr" style="grid-template-columns:repeat(${cols},minmax(0,1fr));${o}">${xs.join('')}</div>`;
const bar=(l,v,w,c=AZ)=>`<div class="br"><div><span>${h(l)}</span><b>${h(v)}</b></div><i style="--w:${w*100}%;--c:${c}"></i></div>`;
const vacio=(i,t,s,a)=>card(`<div style="text-align:center;padding:16px 6px"><span class="cu" style="width:64px;height:64px;border-radius:20px;background:#e8eefb;margin:0 auto 14px">${ic(i,32,AZ)}</span><div class="b9" style="font-size:16px">${h(t)}</div>${s?`<div class="mu" style="margin-top:4px">${h(s)}</div>`:''}${a?`<div style="margin-top:14px">${a}</div>`:''}</div>`);
// Campo de texto. Lo escrito queda en S.v y se ve igual en las dos vistas.
const val=(id,d='')=>S.v[id]??d;
const fld=(id,l,o={})=>{const v=h(val(id,o.v??'')),p=`data-f="${id}" id="@${id}" aria-label="${h(l||o.p)}" placeholder="${h(o.p||' ')}"${o.d?' disabled':''}${o.live?' data-live="1"':''}`;
 return `<label class="fl ${o.i?'ci':''} ${o.suf?'cs':''} ${o.p?'hp':''}" style="${o.s||''}">${o.i?ic(o.i):''}${o.n?`<textarea rows="${o.n}" ${p}>${v}</textarea>`:`<input type="${o.pw?'password':'text'}" value="${v}" ${p}>`}${l?`<span>${h(l)}</span>`:''}${o.suf||''}${o.h?`<small>${h(o.h)}</small>`:''}</label>`};
const sel=(id,l,ops,v)=>`<label class="fl"><select data-f="${id}" data-live="1" id="@${id}" aria-label="${h(l)}">${ops.map(([k,t])=>`<option value="${h(k)}"${String(val(id,v))===String(k)?' selected':''}>${h(t)}</option>`).join('')}</select><span>${h(l)}</span></label>`;
const pag=(x,w=1100)=>`<div class="scr" data-k="pag"><div class="pag" style="max-width:${w}px">${x}</div></div>`;
const falla=(t,a='reintentar')=>`<div class="scr" style="display:grid;place-items:center;padding:24px"><div style="text-align:center"><p style="margin-bottom:12px">${h(t)}</p>${btn('Reintentar',a,{i:'refresh'})}</div></div>`;
const esq=(k='list')=>{const g=(hh,w='100%',s='')=>`<div class="gris" style="height:${hh}px;width:${w};${s}"></div>`;
 const x={list:Array(6).fill(0).map(()=>`<div class="fila" style="margin-bottom:16px">${g(44,'44px')}<div class="x">${g(13,'60%')}<div style="height:8px"></div>${g(11,'35%')}</div>${g(16,'56px')}</div>`).join(''),
 cards:g(120)+'<br>'+g(120)+'<br>'+g(120),detail:g(150)+'<br>'+g(90)+'<br>'+g(200),form:Array(5).fill(g(50)+'<br>').join(''),
 chat:g(46,'55%')+'<br>'+g(46,'45%','margin-left:55%')+'<br>'+g(60,'60%')+'<br>'+g(46,'50%','margin-left:50%'),wallet:g(140)+'<br>'+Array(4).fill(g(56)+'<br>').join('')}[k];
 return `<div class="scr"><div class="pag" style="max-width:1100px" aria-label="Cargando">${x}</div></div>`};
// Mapa dibujado: en la app es Mapbox.
const mapa=(alto,o={})=>`<div class="mapa" style="height:${alto}px;${o.s||''}"${o.a?act(o.a):''}><svg viewBox="0 0 400 240" preserveAspectRatio="xMidYMid slice" aria-hidden="true"><path fill="#cfe3f5" d="M0 0h62l14 90-22 150H0z"/><path fill="#d5ead2" d="M270 26h64v44h-64zM116 168h46v40h-46z"/><g stroke="#fff" stroke-width="9" fill="none"><path d="M70 0 100 240M176 0l16 240M264 0l12 240M352 0l6 240M60 54l340-18M66 124l334-12M50 196l350-6"/></g><g stroke="#fff" stroke-width="4"><path d="M136 0l14 240M222 0l14 240M310 0l8 240M66 90l334-14M66 160l334-10"/></g>${o.ruta?`<path d="M186 118 268 116 270 190 330 188" fill="none" stroke="${o.col||AZ}" stroke-width="6" stroke-linejoin="round" stroke-linecap="round"/>`:''}</svg>${(o.pts||[]).map(([x,y,i,c,b])=>`<span style="position:absolute;left:${x}%;top:${y}%;transform:translate(-50%,-${b?50:92}%)${b?`;width:34px;height:34px;border-radius:50%;background:${c};display:grid;place-items:center;border:3px solid #fff`:''}">${ic(i,b?18:38,b?'#fff':c)}</span>`).join('')}${o.x||''}</div>`;
