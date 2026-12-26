
/* ---------- «Ver cómo funciona»: demostración en Cavancha ---------- */
const SIMZ=7;
const STEPS=[
 {d:2.4,h:0,  amt:0,  ask:0, free:3,t:'Todo tranquilo'},
 {d:2.4,h:1.1,amt:0,  ask:2, free:2,t:'Empiezan a pedir: el mapa se calienta'},
 {d:2.8,h:2,  amt:300,ask:5, free:2,t:'Faltan conductores: se enciende el adicional'},
 {d:3,  h:3,  amt:800,ask:10,free:2,t:'10 pasajeros pidiendo: sube'},
 {d:3.6,h:.7, amt:0,  ask:3, free:6,t:'Llegaron conductores: se apaga solo'}
];
const SIMDUR=STEPS.reduce((a,s)=>a+s.d,0);
/* puntos bien repartidos dentro del barrio */
const SPOTS=(()=>{const z=Z[SIMZ],c=z.cand.filter(p=>p[2]>75&&!(Math.abs(p[0]-z.pole[0])<290&&Math.abs(p[1]-z.pole[1])<150)),out=[z.pole];
 while(out.length<17){let best=null,m=-1;for(const p of c){const d=Math.min(...out.map(o=>Math.hypot(p[0]-o[0],p[1]-o[1])));if(d>m){m=d;best=p}}out.push(best)}return out.slice(1)})();
const ASKERS=SPOTS.slice(0,10),CARS=SPOTS.slice(10,16);
/* los que llegan salen desde fuera del barrio */
const FROM=[null,null,[300,450],[120,-520],[-120,1650],[520,900]];

function simValues(el){
 let i=0,t=el;while(i<STEPS.length-1&&t>=STEPS[i].d){t-=STEPS[i].d;i++}
 const s=STEPS[i],p=STEPS[i-1]||s,u=REDUCE?1:clamp(t/s.d,0,1),r=x=>REDUCE?1:clamp(t/x,0,1);
 const v={i,u,h:lerp(p.h,s.h,smooth(r(1.1))),amt:s.amt,amtK:s.amt?1:0,pop:1,ask:s.ask,free:s.free,title:s.t,arrive:0};
 if(!REDUCE){
  if(i===1)v.ask=Math.min(s.ask,1+Math.floor(t/.9));
  if(i===2||i===3){v.ask=Math.round(lerp(p.ask,s.ask,r(1.3)));v.amt=p.amt?Math.round(lerp(p.amt,s.amt,smooth(r(.9)))/100)*100:s.amt;
   if(!p.amt)v.amtK=smooth(r(.35));v.pop=1+.4*Math.sin(Math.PI*r(.9))}
 }
 if(i===4){v.arrive=REDUCE?1:smooth(clamp(u/.55,0,1));
  v.h=lerp(3,s.h,ramp(u,.4,.85));v.amt=800;v.amtK=1-ramp(u,.48,.66);
  v.ask=Math.round(lerp(10,3,ramp(u,.15,.8)));v.free=2+Math.floor(v.arrive*4+.02)}
 return v;
}
function simStep(now){
 const s=sim;
 if(!s.paused&&!s.done){s.el+=Math.min(100,now-s.last)/1000;if(s.el>=SIMDUR){s.el=SIMDUR;s.done=true}}
 s.last=now;s.in=DUR(600)&&!s.snap?smooth(clamp((now-s.t0)/600,0,1)):1;
 Object.assign(s,simValues(s.el));
 simCard();
}
let shown='';
function simCard(){
 const s=sim,key=[s.i,s.ask,s.free,s.paused,s.done,Math.round(s.el*20)].join();if(key===shown)return;shown=key;
 let acc=0;const pct=STEPS.map(st=>{const p=clamp((s.el-acc)/st.d,0,1)*100;acc+=st.d;return p});
 for(const v of views){const e=v.el;
  if(v.h2.textContent!==s.title)v.h2.textContent=s.title;
  e.querySelector('[data-ask]').textContent=s.ask;e.querySelector('[data-free]').textContent=s.free;
  e.querySelectorAll('.prog i').forEach((b,i)=>b.style.setProperty('--p',pct[i]+'%'));
  const b=e.querySelector('[data-play]'),txt=s.done?'↻ Repetir':s.paused?'▶ Seguir':'❚❚ Pausar';if(b.textContent!==txt)b.textContent=txt}
}
function startSim(v){
 setSel(null);const now=performance.now();
 sim={el:0,t0:now,last:now,paused:false,done:false,in:0};shown='';
 for(const x of views){x.el.querySelector('.card').classList.add('playing');x.keep.clear()}
 simStep(now);
 for(const x of views)if(x.W)measure(x);
 const z=Z[SIMZ];sel=SIMZ;selT0=now;selPt=z.pole;
 flyTo(-640,590,.25,v&&v.W?v:views[0]);if(anim)anim.d=DUR(1300);
 request();
}
function togglePlay(v){
 if(!sim||sim.done)return startSim(v);
 sim.paused=!sim.paused;sim.last=performance.now();shown='';request();
}
function stopSim(){
 if(!sim)return false;
 sim=null;sel=null;
 for(const v of views){v.el.querySelector('.card').classList.remove('playing');v.el.querySelector('[data-play]').textContent='▶ Ver cómo funciona';if(v.W)measure(v)}
 card();request();return false;
}
/* para las capturas: un instante exacto, sin animar la cámara */
function simAt(sec){
 if(!sim)startSim(views[0]);
 const v=views[0];anim=null;cam.s=.25;cam.x=-640;cam.y=590+(v.H/2-(v.free[1]+v.free[3])/2)/.25;clampCam();
 sim.el=sec;sim.paused=true;sim.snap=true;sim.done=false;selT0=-1e9;shown='';request();
}

/* personas pidiendo (aros que laten) y conductores libres (autos y motos) */
function drawCar(g,x,y,moto,k,dark){
 g.save();g.translate(x,y);g.globalAlpha=k;shadow(g,{dpr:2},.35,6,2);g.beginPath();g.arc(0,0,10.5,0,7);g.fillStyle=dark?'#fff':'#0F172A';g.fill();g.shadowColor='transparent';
 g.lineWidth=1.8;g.strokeStyle=dark?'#0F172A':'#fff';g.stroke();
 const ink=dark?'#0F172A':'#fff';g.fillStyle=g.strokeStyle=ink;g.lineCap=g.lineJoin='round';
 if(moto){for(const d of [-4.2,4.2]){g.beginPath();g.arc(d,3,2.1,0,7);g.fill()}
  /* carrocería, asiento y manubrio */
  g.beginPath();g.moveTo(-6,.6);g.quadraticCurveTo(-4.5,-2.2,-.6,-1.2);g.lineTo(1.2,1.2);g.lineTo(3,-2.6);g.lineTo(4.6,-2);g.lineTo(2.6,3);g.lineTo(-1.8,3);g.quadraticCurveTo(-3,.2,-6,.6);g.closePath();g.fill();g.lineWidth=1.4;g.beginPath();g.moveTo(3.6,-2.6);g.lineTo(2.6,-5);g.lineTo(.8,-5);g.stroke()}
 else{g.beginPath();g.moveTo(-6,2.5);g.lineTo(-6,-.3);g.lineTo(-3.8,-1);g.lineTo(-2.2,-3.8);g.lineTo(2.4,-3.8);g.lineTo(4.4,-1);g.lineTo(6,-.3);g.lineTo(6,2.5);g.closePath();g.fill();for(const d of [-3.4,3.4]){g.beginPath();g.arc(d,3,1.7,0,7);g.fill()}}
 g.restore();
}
function drawSim(g,v,m){
 const s=sim,dark=!claro,t=s.el,lift=v.liftOf?v.liftOf[SIMZ]:0,at=(x,y)=>proj(v,x,y,lift);
 const clear=(x,y)=>!v.obst.some(o=>x>o[0]-8&&x<o[2]+8&&y>o[1]-8&&y<o[3]+8);
 for(let i=0;i<s.ask;i++){const[x,y]=at(...ASKERS[i]);if(!clear(x,y))continue;
  if(!REDUCE){const u=(t*.8+i*.37)%1;g.beginPath();g.arc(x,y,6+u*14,0,7);g.strokeStyle=dark?`rgba(255,255,255,${.85*(1-u)})`:`rgba(11,70,180,${.8*(1-u)})`;g.lineWidth=2;g.stroke()}
  g.beginPath();g.arc(x,y,5.8,0,7);g.fillStyle='#fff';g.fill();g.lineWidth=3;g.strokeStyle='#0B57D0';g.stroke()}
 const base=s.i===0?3:2,leave=s.i===1&&!REDUCE?1-ramp(s.u,0,.4):0;
 for(let i=0;i<6;i++){
  let p=CARS[i],k=s.in;
  if(i>=base){if(i===2&&leave>0)k=leave;else if(s.i<4||FROM[i]===null)continue;
   if(s.i===4){const a=s.arrive;p=[lerp(FROM[i][0],CARS[i][0],a),lerp(FROM[i][1],CARS[i][1],a)];k=REDUCE?1:ramp(s.u,0,.08)}}
  const[x,y]=at(p[0],p[1]);
  if(s.i===4&&i>=2&&s.arrive<.98){const[x0,y0]=at(...FROM[i]);g.beginPath();g.moveTo(x0,y0);g.lineTo(x,y);g.setLineDash([2,5]);g.lineWidth=2;g.lineCap='round';g.strokeStyle=dark?'rgba(255,255,255,.5)':'rgba(15,23,42,.4)';g.stroke();g.setLineDash([])}
  if(clear(x,y))drawCar(g,x,y,i%2===1,k,dark);
 }
}
