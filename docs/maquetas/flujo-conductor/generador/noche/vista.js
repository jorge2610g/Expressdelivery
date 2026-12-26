
/* ---------- estado ---------- */
const DRIVER=[-215,-455],CASA=[-215,-455];
const cam={x:0,y:0,s:.1};
let band=2,prevBand=2,bandT0=-1e9,fromPay=PAY[2].slice(),fromHeat=PAY[2].map((_,i)=>heatOf(2,i)),sim=null,sel=null,selT0=0,selPt=[0,0],model=0;
let anim=null,vel=null,fitS=.1,raf=0,slow=0;
const views=[];
const bandK=now=>DUR(420)?smooth(clamp((now-bandT0)/420,0,1)):1;
function request(){clearTimeout(slow);slow=0;if(!raf&&!dead)raf=requestAnimationFrame(frame)}
const modelOf=()=>0;

/* ---------- proyección: plana, o inclinada en el modelo 4 ---------- */
function setProj(v,m){
 v.th=m===3?lerp(48,16,ramp(cam.s,.16,.55))*Math.PI/180:0;
 v.cos=Math.cos(v.th);v.sin=Math.sin(v.th);v.D=v.H*1.9;
}
function proj(v,x,y,h=0){
 let X=(x-cam.x)*cam.s,Y=(y-cam.y)*cam.s;
 if(!v.th)return[X+v.W/2,Y+v.H/2,1];
 if(Y*v.sin>v.D*.55)Y=v.D*.55/v.sin;
 const p=v.D/(v.D-Y*v.sin-h*v.cos);
 return[v.W/2+X*p,v.H/2+(Y*v.cos-h*v.sin)*p,p];
}
/* pantalla -> suelo */
function unproj(v,u,w){
 const a=u-v.W/2,b=w-v.H/2;
 if(!v.th)return[cam.x+a/cam.s,cam.y+b/cam.s];
 const Y=b*v.D/(v.D*v.cos+b*v.sin),X=a*(v.D-Y*v.sin)/v.D;
 return[cam.x+X/cam.s,cam.y+Y/cam.s];
}

/* ---------- la vista ---------- */
root.innerHTML=PLANTILLA;
{
 const n=root.firstElementChild,cv=n.querySelector('canvas');
 const v={i:0,el:n,cv,g:cv.getContext('2d'),h2:n.querySelector('h2'),p:n.querySelector('.head p'),keep:new Map(),names:new Map(),W:0,H:0,k:1,th:0,obst:[],hex:{lv:null,prev:null,t0:0},ph:n};
 const bs=n.querySelector('.bands');
 BANDS.forEach((b,k)=>{const x=document.createElement('button');x.textContent=b[0];x.setAttribute('aria-pressed',k===band);x.onclick=()=>setBand(k);bs.appendChild(x)});
 n.querySelectorAll('[data-z]').forEach(b=>b.onclick=()=>stopSim()||zoomTo(cam.s*(+b.dataset.z>0?1.8:1/1.8),v.W/2,(v.free[1]+v.free[3])/2,v));
 n.querySelector('.loc').onclick=()=>flyTo(DRIVER[0],DRIVER[1],Math.max(.32,fitS),v);
 n.querySelector('.north').onclick=()=>{anim=vel=null;flyTo(home.x,home.y-(v.H/2-(v.free[1]+v.free[3])/2)/fitS,fitS,v)};
 n.querySelector('[data-play]').onclick=()=>togglePlay(v);
 n.querySelector('[data-exit]').onclick=()=>stopSim();
 n.querySelector('[data-ayuda]').onclick=()=>ayuda(true);
 n.querySelectorAll('[data-cerrar]').forEach(b=>b.onclick=()=>ayuda(false));
 bind(v);views.push(v);
}
function modo(si){claro=si;root.classList.toggle('claro',si);
 root.querySelectorAll('[data-modo]').forEach(b=>{const on=(b.dataset.modo==='claro')===si;b.classList.toggle('on',on);b.setAttribute('aria-pressed',on)});
 shown='';if(sim)simCard();request()}
function ayuda(si){root.querySelector('.ayuda').hidden=!si}
function theme(){}
function card(){
 if(sim)return;
 const me=zoneAt(...DRIVER),z=sel!=null?Z[sel]:me,a=z?PAY[band][z.id]:0,ahora=band===2;
 let title=!z?'Aquí no hay adicional ahora':a?(sel!=null?z.name:`Estás en ${z.name}`)+` · + $${a} por viaje`:z.name+' · sin adicional'+(ahora?' ahora':'');
 let sub=BANDS[band][1]+' · Precio fijo y ofertados';
 if(!a&&sel==null&&ahora){
  /* el barrio con adicional más cercano */
  let best=null,m=1e18;for(const o of Z)if(PAY[band][o.id]){const d=edgeDist(o.lite,...DRIVER);if(d<m){m=d;best=o}}
  if(best)sub=`Más cerca: ${best.name} + $${PAY[band][best.id]}`;
 }
 for(const v of views){v.h2.textContent=title;v.p.textContent=sub}}
function setBand(k){if(k===band)return;const now=performance.now(),q=bandK(now);
 fromPay=fromPay.map((v,i)=>q<.5?v:PAY[band][i]);fromHeat=fromHeat.map((v,i)=>lerp(v,heatOf(band,i),q));prevBand=band;band=k;bandT0=now;
 for(const v of views)v.el.querySelectorAll('.bands button').forEach((b,i)=>b.setAttribute('aria-pressed',i===k));card();request()}
function setSel(id,pt){sel=id;selT0=performance.now();if(id!=null)selPt=pt||Z[id].pole;card();request()}
const home={x:-200,y:-760};
/* el extremo norte de la ciudad queda justo bajo la barra superior */
const northY=v=>-3640+(v.H/2-60)/fitS;
function measure(v){
 const r=v.cv.getBoundingClientRect(),k=v.k=r.width/v.cv.clientWidth||1;
 v.obst=[...v.el.querySelectorAll('[data-ui]')].map(e=>{const q=e.getBoundingClientRect();return[(q.left-r.left)/k,(q.top-r.top)/k,(q.right-r.left)/k,(q.bottom-r.top)/k]});
 const segTop=(v.el.querySelector('.seg').getBoundingClientRect().top-r.top)/k,at=v.el.querySelector('.attr');
 at.style.bottom=(v.H-segTop+5)+'px';at.style.right='auto';at.style.left='14px';
 v.free=[0,58,v.W,segTop];v.keep.clear();
}
function layout(keep){
 theme();
 for(const v of views){
  v.W=v.cv.clientWidth;v.H=v.cv.clientHeight;if(!v.W)continue;
  const d=Math.min(2.5,devicePixelRatio||1);v.dpr=d;v.cv.width=Math.round(v.W*d);v.cv.height=Math.round(v.H*d);
  measure(v);
 }
 const v=views[0],fw=v.W-16,fh=v.free[3]-v.free[1];
 fitS=Math.min(fw/2900,fh/4600);home.y=northY(views[0]);
 if(!keep){cam.s=fitS;cam.x=home.x;cam.y=home.y}
 clampCam();request();
}

/* ---------- cámara e interacción ---------- */
const sMin=()=>fitS*.75, SMAX=1.5;
function clampCam(){cam.s=clamp(cam.s,sMin(),SMAX);cam.x=clamp(cam.x,-1900,1500);cam.y=clamp(cam.y,-3200,3200)}
/* acerca dejando quieto el punto bajo el dedo */
function zoomAt(s,px,py,v){const w=unproj(v,px,py);cam.s=clamp(s,sMin(),SMAX);setProj(v,modelOf(v));const n=unproj(v,px,py);cam.x+=w[0]-n[0];cam.y+=w[1]-n[1];clampCam()}
function panBy(v,x0,y0,x1,y1){const a=unproj(v,x0,y0),b=unproj(v,x1,y1);cam.x+=a[0]-b[0];cam.y+=a[1]-b[1];clampCam()}
function zoomTo(s,px,py,v,ms=320){s=clamp(s,sMin(),SMAX);vel=null;anim={t0:performance.now(),d:DUR(ms),s0:cam.s,s1:s,px,py,v,target:s};request()}
function flyTo(x,y,s,v){vel=null;s=clamp(s,sMin(),SMAX);const oy=(v.H/2-(v.free[1]+v.free[3])/2)/s;anim={t0:performance.now(),d:DUR(560),fly:[cam.x,cam.y,cam.s,x,y+oy,s],target:s};request()}
function step(now){
 if(anim){const k=anim.d?clamp((now-anim.t0)/anim.d,0,1):1,e=1-Math.pow(1-k,3);
  if(anim.fly){const f=anim.fly;cam.x=lerp(f[0],f[3],e);cam.y=lerp(f[1],f[4],e);cam.s=f[2]*Math.pow(f[5]/f[2],e);clampCam()}
  else zoomAt(anim.s0*Math.pow(anim.s1/anim.s0,e),anim.px,anim.py,anim.v);
  if(k>=1)anim=null}
 if(vel){const dt=Math.min(40,now-vel.t);vel.t=now;panBy(vel.v,vel.px,vel.py,vel.px+vel.x*dt,vel.py+vel.y*dt);const f=Math.exp(-dt/240);vel.x*=f;vel.y*=f;if(Math.hypot(vel.x,vel.y)<.02)vel=null}
}
function bind(v){
 const c=v.cv,ptr=new Map();let moved=0,down=null,trail=[],pinch=null,lastTap=null,multi=false,swallow=false;
 const pos=e=>{const r=c.getBoundingClientRect(),k=r.width/c.clientWidth||1;return[(e.clientX-r.left)/k,(e.clientY-r.top)/k]};
 c.addEventListener('pointerdown',e=>{if(sim){stopSim();swallow=true}c.setPointerCapture(e.pointerId);ptr.set(e.pointerId,pos(e));anim=null;vel=null;
  if(ptr.size===1){down={p:pos(e),t:performance.now()};moved=0;multi=false;trail=[[...pos(e),performance.now()]]}else{multi=true;pinch=null}request()});
 c.addEventListener('pointermove',e=>{if(!ptr.has(e.pointerId))return;const q=pos(e),o=ptr.get(e.pointerId);ptr.set(e.pointerId,q);
  if(ptr.size===1){moved+=Math.hypot(q[0]-o[0],q[1]-o[1]);if(moved>6||multi){panBy(v,o[0],o[1],q[0],q[1]);trail.push([...q,performance.now()]);if(trail.length>6)trail.shift()}}
  else{const[a,b]=[...ptr.values()],m=[(a[0]+b[0])/2,(a[1]+b[1])/2],d=Math.hypot(a[0]-b[0],a[1]-b[1])||1;
   if(pinch){panBy(v,pinch.m[0],pinch.m[1],m[0],m[1]);zoomAt(cam.s*d/pinch.d,m[0],m[1],v)}pinch={m,d};moved=99}
  request()});
 const up=e=>{if(!ptr.has(e.pointerId))return;ptr.delete(e.pointerId);
  if(ptr.size){pinch=null;const q=[...ptr.values()][0];trail=[[...q,performance.now()]];return}
  const now=performance.now();if(e.type==='pointercancel')return;
  if(!multi&&moved<=6&&now-down.t<450&&!swallow){const p=down.p;
   if(lastTap&&now-lastTap.t<300&&Math.hypot(p[0]-lastTap.p[0],p[1]-lastTap.p[1])<30){lastTap=null;zoomTo(cam.s*2,p[0],p[1],v)}
   else{lastTap={t:now,p};pick(v,p)}}
  else if(!REDUCE&&!multi&&trail.length>1){const a=trail[0],b=trail[trail.length-1],dt=b[2]-a[2];if(now-b[2]<110&&dt>0){const vx=(b[0]-a[0])/dt,vy=(b[1]-a[1])/dt,m=Math.hypot(vx,vy);if(m>.15){const k=Math.min(1,2.2/m);vel={x:vx*k,y:vy*k,t:now,v,px:b[0],py:b[1]}}}}
  swallow=false;request()};
 c.addEventListener('pointerup',up);c.addEventListener('pointercancel',up);
 c.addEventListener('wheel',e=>{e.preventDefault();if(sim)stopSim();const p=pos(e),dy=e.deltaMode?e.deltaY*16:e.deltaY,base=anim&&!anim.fly?anim.target:cam.s;zoomTo(base*Math.exp(-clamp(dy,-240,240)*(e.ctrlKey?.012:.0022)),p[0],p[1],v,170)},{passive:false});
 c.addEventListener('dblclick',e=>e.preventDefault());
 c.addEventListener('keydown',e=>{const k=e.key,m={ArrowLeft:[-60,0],ArrowRight:[60,0],ArrowUp:[0,-60],ArrowDown:[0,60]}[k];
  if(m){e.preventDefault();cam.x+=m[0]/cam.s;cam.y+=m[1]/cam.s;clampCam();request()}else if(k==='+'||k==='=')zoomTo(cam.s*1.6,v.W/2,v.H/2,v);else if(k==='-')zoomTo(cam.s/1.6,v.W/2,v.H/2,v)});
}
/* toque: etiqueta, plataforma levantada (de cerca a lejos) o suelo */
function pick(v,p){
 const hit=v.hits?.find(h=>p[0]>=h.r[0]&&p[0]<=h.r[2]&&p[1]>=h.r[1]&&p[1]<=h.r[3]);
 let z=hit?Z[hit.id]:null;
 if(!z&&v.th)for(const t of (v.tops||[]).slice().reverse())if(inside(t.p,p[0],p[1])){z=Z[t.id];break}
 const w=unproj(v,p[0],p[1]);
 if(!z)z=zoneAt(w[0],w[1]);
 setSel(z?z.id:null,z&&zoneAt(w[0],w[1])===z?w:null);
}
