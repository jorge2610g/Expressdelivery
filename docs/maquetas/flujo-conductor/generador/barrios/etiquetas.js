
/* ---------- etiquetas ---------- */
function rrect(g,x,y,w,h,r){g.beginPath();g.roundRect?g.roundRect(x,y,w,h,r):g.rect(x,y,w,h)}
function shadow(g,v,a,b,y){g.shadowColor=`rgba(5,15,40,${a})`;g.shadowBlur=b*v.dpr;g.shadowOffsetY=y*v.dpr}
/* caja respecto del punto anclado */
function labelBox(g,m,a){const t=tier(a);
 g.font=`900 ${[0,13.5,15,16.5][t]}px ${FONT}`;const w=g.measureText('+$'+a).width+21,h=28;return[-w/2,-h/2,w/2,h/2]}
/* el monto va en una píldora azul de Express, igual en claro y en oscuro */
function drawLabel(g,v,m,l){
 const{a,x,y,k,id}=l,t=tier(a),b=l.b,w=b[2]-b[0],h=b[3]-b[1],isSel=sel===id;
 g.save();g.globalAlpha=k;g.translate(x,y);const sc=(.85+.15*k)*(sim?l.pop:isSel?1.12:1);g.scale(sc,sc);g.textBaseline='middle';g.textAlign='center';
 shadow(g,v,.25,8,3);rrect(g,b[0],b[1],w,h,h/2);g.fillStyle='#0B57D0';g.fill();g.shadowColor='transparent';
 g.lineWidth=1.5;g.strokeStyle='#fff';g.stroke();g.fillStyle='#fff';g.font=`900 ${[0,13.5,15,16.5][t]}px ${FONT}`;g.fillText('+$'+a,0,1);
 g.restore();
}
const hitR=(a,b,p=0)=>a[0]<b[2]+p&&a[2]>b[0]-p&&a[1]<b[3]+p&&a[3]>b[1]-p;
/* globo del conductor (modelo 1) y marcador */
function driverBoxes(g,v,m){
 const p=proj(v,...DRIVER),me=zoneAt(...DRIVER),out={x:p[0],y:p[1],pin:[p[0]-18,p[1]-18,p[0]+18,p[1]+18]};
 if(m===0&&!sim){const a=PAY[band][me.id];out.text=`Estás en ${me.name}`+(a?` · +$${a}`:'');g.font=`750 13px ${FONT}`;const w=g.measureText(out.text).width+28,cx=clamp(p[0],w/2+8,v.W-w/2-8);let x=cx;const y0=p[1]-62,y1=p[1]-28;
  /* el globo esquiva los botones; su punta sigue en el conductor */
  for(const o of v.obst)if(hitR([x-w/2,y0,x+w/2,y1],o,6)){x=o[0]>v.W/2?Math.min(x,o[0]-8-w/2):Math.max(x,o[2]+8+w/2)}
  out.bub=[x-w/2,y0,x+w/2,y1]}
 return out;
}
function placeLabels(g,v,m,q,dr){
 const placed=[dr.pin],out=[];if(dr.bub)placed.push(dr.bub);
 const me=zoneAt(...DRIVER);
 const order=sim?[Z[SIMZ]]:Z.slice().sort((a,b)=>PAY[band][b.id]-PAY[band][a.id]||a.id-b.id);
 for(const z of order){
  let a,k,pop=1;
  if(sim){a=sim.amt;k=sim.amtK;pop=sim.pop}
  else{const to=PAY[band][z.id];a=to||fromPay[z.id];k=lerp(fromPay[z.id]?1:0,to?1:0,q);if(dr.bub&&z===me)continue}
  if(!a||k<=.01)continue;
  const b=labelBox(g,m,a),h=m===3?v.liftOf[z.id]:0;
  const box=c=>{const p=proj(v,c[0],c[1],h);return[p[0]+b[0],p[1]+b[1],p[0]+b[2],p[1]+b[3]]};
  const ok=c=>{const r=box(c);return r[0]>=5&&r[2]<=v.W-5&&r[1]>=4&&r[3]<=v.H-6&&!v.obst.some(o=>hitR(r,o,5))&&!placed.some(o=>hitR(r,o,6))};
  let c=v.keep.get(z.id);
  if(!c||!ok(c)||(c!==z.pole&&!anim&&!vel&&ok(z.pole)))c=ok(z.pole)?z.pole:z.cand.find(ok);
  if(!c){v.keep.delete(z.id);continue}
  v.keep.set(z.id,c);const r=box(c),p=proj(v,c[0],c[1],h);placed.push(r);
  out.push({id:z.id,r,a,b,x:p[0],y:p[1],k,pop:sim?pop*1.3:1});
 }
 return{placed,out};
}
function drawDriver(g,v,m,dr){
 screen(g,v);g.save();g.translate(dr.x,dr.y);
 g.beginPath();g.arc(0,0,22,0,7);g.fillStyle=claro?'rgba(11,87,208,.18)':'rgba(147,197,253,.2)';g.fill();
 if(m===0){g.rotate(.5);shadow(g,v,.6,9,2);g.beginPath();g.moveTo(0,-13);g.lineTo(10,10);g.lineTo(0,5);g.lineTo(-10,10);g.closePath();g.lineJoin='round';g.lineWidth=3;g.strokeStyle='#fff';g.stroke();g.shadowColor='transparent';g.fillStyle='#2F74EA';g.fill()}
 else{shadow(g,v,.35,9,3);g.beginPath();g.arc(0,0,14,0,7);g.fillStyle='#fff';g.fill();g.shadowColor='transparent';
  g.lineWidth=2.2;g.strokeStyle='#0F172A';g.stroke();g.rotate(.55);g.beginPath();g.moveTo(0,-7.5);g.lineTo(5.6,6);g.lineTo(0,3);g.lineTo(-5.6,6);g.closePath();g.fillStyle='#0F172A';g.fill()}
 g.restore();
 if(dr.bub){const[x0,y0,x1,y1]=dr.bub;g.save();shadow(g,v,.45,14,5);g.fillStyle=claro?'#0B2A5B':'#fff';
  const tx=clamp(dr.x,x0+18,x1-18);g.beginPath();g.moveTo(tx-7,y1-1);g.lineTo(clamp(dr.x,tx-6,tx+6),y1+8);g.lineTo(tx+7,y1-1);g.closePath();g.fill();rrect(g,x0,y0,x1-x0,y1-y0,17);g.fill();g.shadowColor='transparent';
  g.fillStyle=claro?'#fff':'#0B1B3F';g.font=`750 13px ${FONT}`;g.textAlign='center';g.textBaseline='middle';g.fillText(dr.text,(x0+x1)/2,(y0+y1)/2+1);g.restore()}
}

function frame(){
 raf=0;if(dead)return;const t0=performance.now(),now=t0;step(now);
 if(sim)simStep(now);
 const q=bandK(now);let busy=!!(anim||vel)||q<1||!!(sim&&!sim.paused&&!sim.done),ambient=false;
 if(sel!=null&&now-selT0<1350)busy=true;
 for(const v of views){
  if(!v.W)continue;
  const m=modelOf(v),g=v.g;setProj(v,m);v.liftOf=null;
  const L=hexLevel(v,now);busy=busy||L.busy;
  drawBarrios(g,v,q,now,L);
  if(shimmerAmt()>0)ambient=true;
  const dr=driverBoxes(g,v,m),lab=placeLabels(g,v,m,q,dr);
  if(sim){screen(g,v);drawSim(g,v,m)}
  if(!sim||!v.obst.some(o=>hitR(dr.pin,o,4)))drawDriver(g,v,m,dr);screen(g,v);
  for(const l of lab.out)drawLabel(g,v,m,l);
  v.hits=lab.out;
 }
 
 if(busy)request();else if(ambient&&!slow)slow=setTimeout(()=>{slow=0;if(!raf)raf=requestAnimationFrame(frame)},34);
}
