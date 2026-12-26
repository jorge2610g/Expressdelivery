
/* ---------- dibujo ---------- */
function world(g,v){const k=cam.s*v.dpr;g.setTransform(k,0,0,k,v.cv.width/2-cam.x*k,v.cv.height/2-cam.y*k)}
const screen=(g,v)=>g.setTransform(v.dpr,0,0,v.dpr,0,0);
/* la pantalla abre en claro; el botón «Claro / Oscuro» la cambia entera */
let claro=true;
const PAL=[
 {land:'#1E2636',park:'#1F3138',sea:'#0B2A6B',shore:'#163B85',beach:'#2B3143',s0:'#46546F',s1:'#38445D',s2:'#2C364C',name:'#8D9BB7',halo:'rgba(24,31,46,.9)'},
 {land:'#F2F4F8',park:'#E0EFE3',sea:'#CDE1F5',shore:'#F3EDDC',beach:'#F3ECD9',s0:'#FFFFFF',s1:'#FFFFFF',s2:'#FFFFFF',name:'#667085',halo:'rgba(255,255,255,.92)'},
 {land:'#F7F8FA',park:'#E9F2EA',sea:'#DAE8F6',shore:'#F4F0E4',beach:'#F4EFE0',s0:'#D3D9E3',s1:'#DCE1E9',s2:'#E5E9EF',name:'#6B7385',halo:'rgba(247,248,250,.95)'},
 {land:'#EEF1F6',park:'#DCEBDF',sea:'#C9DDF2',shore:'#F2ECDA',beach:'#F2EAD6',s0:'#FFFFFF',s1:'#FFFFFF',s2:'#FFFFFF',name:'#667085',halo:'rgba(255,255,255,.9)'}
];
const widths=s=>[clamp(1.6+s*13,2.8,13),clamp(.6+s*11,1.4,10),clamp(s*11-.6,.6,8)];

/* suelo: plano (modelos 1-3) */
function drawGround(g,v,m){
 const C=PAL[m];screen(g,v);g.fillStyle=C.land;g.fillRect(0,0,v.W,v.H);
 world(g,v);const px=1/cam.s;g.lineJoin=g.lineCap='round';
 g.fillStyle=C.park;g.fill(green);g.fillStyle=C.sea;g.fill(sea);
 g.strokeStyle=C.shore;g.lineWidth=clamp(30,2.5*px,7*px);g.stroke(shore);
 g.fillStyle=C.beach;g.fill(beach);g.fillStyle=C.land;g.fill(islets);
}
function drawStreets(g,v,m){
 const C=PAL[m];world(g,v);const px=1/cam.s,w=widths(cam.s),a2=ramp(cam.s,m===2?.09:.14,.28);g.lineJoin=g.lineCap='round';
 const d=(c,width,col,a=1)=>{if(a<=0)return;g.globalAlpha=a;g.lineWidth=width*px;g.strokeStyle=col;g.stroke(FLAT[c]);g.globalAlpha=1};
 const k=m===0?.72*(1-.3*ramp(cam.s,.2,.4)):1;
 d(2,w[2]*k,C.s2,a2);d(1,w[1]*k,C.s1,m===0?.9:.96);d(0,w[0]*k,C.s0);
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

/* 1 · Noche y su versión clara: el mismo diseño con la paleta del tema */
function drawNight(g,v,q,now,L){
 const pal=claro?1:0;drawGround(g,v,pal);
 world(g,v);const px=1/cam.s,me=zoneAt(...DRIVER),ha=ramp(cam.s,.17,.3),sh=shimmerAmt(),t=now/1000;
 /* en claro las calles van debajo del azul, para que el barrio se tiña sobre ellas y los nombres se lean */
 if(claro){drawStreetsLight(g,v);world(g,v)}
 for(const z of Z){const s=state(z.id,q);
  if(!claro){g.fillStyle=`rgba(148,170,215,${me===z?.17:.055})`;g.fill(z.path)}
  else if(me===z){g.fillStyle='rgba(11,87,208,.05)';g.fill(z.path)}
  if(s.on<=.001)continue;
  g.save();g.clip(z.path);
  g.fillStyle=claro?`rgba(11,87,208,${at([.1,.1,.17,.27],s.lv)*s.on*(1-.4*ha)})`:`rgba(37,104,240,${at([.27,.27,.34,.42],s.lv)*s.on})`;g.fill(z.path);
  /* mancha viva solo donde hay más demanda: en claro es azul más intenso, no más claro */
  const fade=1-ha*.65,off=4000;
  for(const bl of z.blobs){const k=at([.85,.85,1,1.14],s.lv),a=bl.w*s.on*fade;
   /* la sombra dibuja la mancha ya difuminada: la forma queda fuera de la vista */
   g.save();g.shadowColor=claro?`rgba(11,87,208,${.42*a})`:`rgba(46,132,255,${.85*a})`;g.shadowBlur=clamp(150*cam.s*v.dpr,6,60);g.shadowOffsetX=off*v.dpr;
   g.beginPath();bl.p.forEach((p,i)=>{const X=bl.x+(p[0]-bl.x)*k-off/cam.s,Y=bl.y+(p[1]-bl.y)*k;i?g.lineTo(X,Y):g.moveTo(X,Y)});g.closePath();g.fillStyle='#000';g.fill();g.restore();
   const R=bl.r*k*.8,gr=g.createRadialGradient(bl.x,bl.y,0,bl.x,bl.y,R);gr.addColorStop(0,claro?`rgba(8,52,150,${.4*a})`:`rgba(125,190,255,${.6*a})`);gr.addColorStop(1,claro?'rgba(8,52,150,0)':'rgba(125,190,255,0)');g.fillStyle=gr;g.fillRect(bl.x-R,bl.y-R,2*R,2*R)}
  g.restore();
 }
 if(!claro)drawStreets(g,v,0);
 if(ha>0){const cells=c=>{const s=state(c.z,q);if(s.on<=.001)return null;const w=wave(c,t)*sh;
  const col=claro?(c.f>.62?'9,60,160':c.f>.32?'11,74,186':'11,87,208'):(c.f>.62?'130,190,255':c.f>.32?'86,156,255':'62,134,250');
  return[col,ha*s.on*(.2+c.f*(.28+.07*s.lv)+w*.15)*(claro?.55:1),1-sh*.1*(1-w)]};
  paintCells(g,v,L,cells);
  /* en claro, una línea blanca suave separa las celdas */
  if(claro)paintCells(g,v,L,c=>cells(c)&&['255,255,255',.4*ha,1],true)}
 world(g,v);g.lineJoin=g.lineCap='round';
 if(claro){for(const z of Z){const on=clamp(state(z.id,q).on*5,0,1);
   g.lineWidth=(3.5+2*on)*px;g.strokeStyle=`rgba(255,255,255,${.45+.45*on})`;g.stroke(z.path);
   g.lineWidth=(1+on)*px;g.strokeStyle=`rgba(11,87,208,${lerp(.3,1,on)})`;g.stroke(z.path)}}
 else{g.lineWidth=1.15*px;g.strokeStyle='rgba(235,242,255,.66)';for(const z of Z)g.stroke(z.path);
  g.lineWidth=1.5*px;for(const z of Z){const s=state(z.id,q);if(s.on>.001){g.strokeStyle=`rgba(191,219,254,${.95*s.on})`;g.stroke(z.path)}}}
 if(sel!=null){const k=selK(now),z=Z[sel];g.save();g.globalAlpha=k;g.fillStyle=claro?'rgba(11,42,91,.10)':'rgba(191,219,254,.13)';g.fill(z.path);
  if(claro){g.lineWidth=9*px;g.strokeStyle='rgba(255,255,255,.9)';g.stroke(z.path);g.lineWidth=4*px;g.strokeStyle='#0B2A5B';g.stroke(z.path)}
  else{g.shadowColor='rgba(96,165,250,.95)';g.shadowBlur=18*v.dpr;g.lineWidth=2.6*px;g.strokeStyle='#fff';g.stroke(z.path)}g.restore()}
}
/* calles del modo claro: borde gris y relleno blanco para que se lean */
function drawStreetsLight(g,v){
 world(g,v);const px=1/cam.s,w=widths(cam.s),a2=ramp(cam.s,.14,.28);g.lineJoin=g.lineCap='round';
 for(const[c,a]of[[2,a2],[1,1],[0,1]]){if(a<=0)continue;g.globalAlpha=a;g.lineWidth=(w[c]+1.4)*px;g.strokeStyle='#D3D9E3';g.stroke(FLAT[c])}
 for(const[c,a]of[[2,a2],[1,1],[0,1]]){if(a<=0)continue;g.globalAlpha=a;g.lineWidth=w[c]*px;g.strokeStyle='#FFFFFF';g.stroke(FLAT[c])}
 g.globalAlpha=1;
}
