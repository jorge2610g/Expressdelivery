
/* ---------- dibujo ---------- */
function world(g,v){const k=cam.s*v.dpr;g.setTransform(k,0,0,k,v.cv.width/2-cam.x*k,v.cv.height/2-cam.y*k)}
const screen=(g,v)=>g.setTransform(v.dpr,0,0,v.dpr,0,0);
/* la pantalla abre en claro; el botón «Claro / Oscuro» la cambia entera */
let claro=true;

/* mapa base: capturas de Mapbox (streets-v12 y dark-v11 con los colores de la app), a tres acercamientos.
   Cada una cubre una caja [x, y, ancho, alto] en metros del modelo (Web Mercator, como los barrios). */
const BASE={};
for(const[modo,niveles]of Object.entries(FONDOS))for(const[n,src]of Object.entries(niveles)){const i=new Image();i.onload=()=>request();i.src=src;BASE[modo+n]=i}
function drawBase(g,v){
 const modo=claro?'claro':'oscuro';screen(g,v);g.fillStyle=claro?'#e9e6e1':'#17233a';g.fillRect(0,0,v.W,v.H);
 world(g,v);g.imageSmoothingQuality='high';
 for(const[n,desde]of[['lejos',0],['medio',.16],['cerca',.5]]){const i=BASE[modo+n];
  if(cam.s>=desde&&i.complete&&i.naturalWidth){const[x,y,w,h]=CAJAS[n];g.drawImage(i,x,y,w,h)}}
}

/* panal: celdas enteras ancladas al terreno; al cambiar de nivel se subdividen */
const RATIO=1.5,CELLS=new Map();
const UNIT=[0,1,2,3,4,5].map(i=>{const a=Math.PI/180*(60*i-90);return[Math.cos(a),Math.sin(a)]});
function cell(lv,q,r){
 let L=CELLS.get(lv);if(!L)CELLS.set(lv,L=new Map());
 const k=r*65536+q;let c=L.get(k);if(c!==undefined)return c;
 const R=Math.pow(RATIO,lv),x=(q+(r&1)*.5)*R*Math.sqrt(3),y=r*R*1.5,z=zoneAt(x,y);
 c=null;
 if(z&&UNIT.every(u=>inside(z.lite,x+u[0]*R*.72,y+u[1]*R*.72))){const f=field(z,x,y);c={x,y,z:z.id,f:clamp(f+(hash(q,r)-.5)*.13,0,1)}}
 L.set(k,c);return c;
}
function eachCell(v,lv,fn){
 const R=Math.pow(RATIO,lv),W=R*Math.sqrt(3),H=R*1.5;
 const a=unproj(v,-30,-30),b=unproj(v,v.W+30,-30),c=unproj(v,-30,v.H+30),d=unproj(v,v.W+30,v.H+30);
 const x0=Math.max(-2300,Math.min(a[0],c[0])),x1=Math.min(2000,Math.max(b[0],d[0])),y0=Math.max(-3600,a[1]),y1=Math.min(4100,c[1]);
 for(let r=Math.floor(y0/H);r<=y1/H+1;r++)for(let q=Math.floor(x0/W)-1;q<=x1/W+1;q++){const k=cell(lv,q,r);if(k)fn(k)}
}
/* centro de la celda de un nivel que contiene un punto */
function parentOf(lv,x,y){const R=Math.pow(RATIO,lv),W=R*Math.sqrt(3),H=R*1.5,r0=Math.round(y/H);let best=null,m=1e18;
 for(let r=r0-1;r<=r0+1;r++){const q=Math.round(x/W-(r&1)*.5),cx=(q+(r&1)*.5)*W,cy=r*H,d=(cx-x)**2+(cy-y)**2;if(d<m){m=d;best=[cx,cy]}}return best}
function hexLevel(v,now){
 const H=v.hex,exact=Math.floor(Math.log(9.2/cam.s)/Math.log(RATIO));
 if(H.lv===null)H.lv=exact;else{const r=Math.pow(RATIO,H.lv)*cam.s;if(r<5.7||r>9.5){H.prev=H.lv;H.lv=exact;H.t0=now}}
 const k=DUR(460)?clamp((now-H.t0)/460,0,1):1;if(k>=1)H.prev=null;
 return{lv:H.lv,prev:H.prev,k:smooth(k),busy:k<1};
}
/* alphaOf(celda) -> [color, opacidad, escala] o null */
function paintCells(g,v,L,alphaOf,stroke){
 const buckets=new Map();
 const add=(c,x,y,R,sc,a,col)=>{
  if(a<.012)return;const b=Math.round(clamp(a,0,1)*24),key=col+'|'+b;let P=buckets.get(key);if(!P)buckets.set(key,P=new Path2D());
  const r=(R*cam.s-.65)*sc,p=proj(v,x,y,v.liftOf?v.liftOf[c.z]:0);if(p[0]<-12||p[0]>v.W+12||p[1]<-12||p[1]>v.H+12)return;
  const rr=r*p[2];for(let i=0;i<6;i++){const ux=p[0]+UNIT[i][0]*rr,uy=p[1]+UNIT[i][1]*rr*v.cos;i?P.lineTo(ux,uy):P.moveTo(ux,uy)}P.closePath();
 };
 const R=Math.pow(RATIO,L.lv);
 if(L.prev!==null){const R0=Math.pow(RATIO,L.prev);
  eachCell(v,L.prev,c=>{const s=alphaOf(c);if(s)add(c,c.x,c.y,R0,s[2]*(1-.45*L.k),s[1]*(1-L.k),s[0])});
  eachCell(v,L.lv,c=>{const s=alphaOf(c);if(!s)return;const p=parentOf(L.prev,c.x,c.y);add(c,lerp(p[0],c.x,L.k),lerp(p[1],c.y,L.k),R,s[2]*lerp(.45,1,L.k),s[1]*Math.min(1,L.k*1.4),s[0])});
 }else eachCell(v,L.lv,c=>{const s=alphaOf(c);if(s)add(c,c.x,c.y,R,s[2],s[1],s[0])});
 screen(g,v);
 for(const[key,P]of buckets){const[col,b]=key.split('|');if(stroke){g.strokeStyle=`rgba(${col},${b/24})`;g.lineWidth=.8;g.stroke(P)}else{g.fillStyle=`rgba(${col},${b/24})`;g.fill(P)}}
}
/* calor de cada barrio (0 apagado .. 3 máximo), incluida la demostración */
const heat=(i,q)=>{let h=lerp(fromHeat[i],heatOf(band,i),q);if(sim)h=lerp(h,i===SIMZ?sim.h:0,sim.in);return h};
const state=(i,q)=>{const h=heat(i,q);return{on:clamp(h,0,1),lv:clamp(h,1,3),h}};
const at=(arr,t)=>{const i=clamp(Math.floor(t),0,arr.length-2),f=clamp(t-i,0,1);return lerp(arr[i],arr[i+1],f)};
const selK=now=>DUR(240)?smooth(clamp((now-selT0)/240,0,1)):1;
const shimmerAmt=()=>REDUCE?0:ramp(cam.s,.2,.32);
const wave=(c,t)=>Math.sin(c.x*.0125+c.y*.008-t*2.4)*.6+Math.sin(c.x*-.006+c.y*.013-t*1.5)*.4;

/* los barrios encima del mapa: relleno translúcido, borde azul Express y calor suave (como la app) */
function drawBarrios(g,v,q,now,L){
 drawBase(g,v);
 world(g,v);const px=1/cam.s,ha=ramp(cam.s,.17,.3),sh=shimmerAmt(),t=now/1000;
 const azul=claro?'11,87,208':'91,155,255';
 for(const z of Z){const s=state(z.id,q);
  if(s.on<=.001)continue;
  g.save();g.clip(z.path);
  g.fillStyle=`rgba(${azul},${at(claro?[.05,.05,.08,.13]:[.07,.07,.11,.17],s.lv)*s.on})`;g.fill(z.path);
  const fade=1-ha*.65,off=4000;
  for(const bl of z.blobs){const k=at([.85,.85,1,1.14],s.lv),a=bl.w*s.on*fade;
   /* la sombra dibuja la mancha ya difuminada: la forma queda fuera de la vista */
   g.save();g.shadowColor=`rgba(${azul},${(claro?.26:.34)*a})`;g.shadowBlur=clamp(150*cam.s*v.dpr,6,60);g.shadowOffsetX=off*v.dpr;
   g.beginPath();bl.p.forEach((p,i)=>{const X=bl.x+(p[0]-bl.x)*k-off/cam.s,Y=bl.y+(p[1]-bl.y)*k;i?g.lineTo(X,Y):g.moveTo(X,Y)});g.closePath();g.fillStyle='#000';g.fill();g.restore();
  }
  g.restore();
 }
 if(ha>0)paintCells(g,v,L,c=>{const s=state(c.z,q);if(s.on<=.001)return null;const w=wave(c,t)*sh;
  const col=claro?(c.f>.62?'9,60,160':c.f>.32?'11,74,186':'11,87,208'):(c.f>.62?'147,197,253':c.f>.32?'110,168,255':'91,155,255');
  return[col,ha*s.on*(.2+c.f*(.28+.07*s.lv)+w*.15)*.34,1-sh*.1*(1-w)]});
 world(g,v);g.lineJoin=g.lineCap='round';
 for(const z of Z){const on=clamp(state(z.id,q).on*5,0,1);
  g.lineWidth=(2.5+2*on)*px;g.strokeStyle=claro?`rgba(255,255,255,${.5+.4*on})`:`rgba(8,16,34,${.35+.3*on})`;g.stroke(z.path);
  g.lineWidth=(1+.8*on)*px;g.strokeStyle=claro?`rgba(11,87,208,${.35+.65*on})`:`rgba(110,168,255,${.35+.65*on})`;g.stroke(z.path)}
 if(sel!=null){const k=selK(now),z=Z[sel];g.save();g.globalAlpha=k;g.fillStyle=claro?'rgba(11,42,91,.08)':'rgba(191,219,254,.08)';g.fill(z.path);
  g.lineWidth=8*px;g.strokeStyle=claro?'rgba(255,255,255,.9)':'rgba(91,155,255,.4)';g.stroke(z.path);g.lineWidth=3.5*px;g.strokeStyle=claro?'#0B2A5B':'#fff';g.stroke(z.path);g.restore()}
}
