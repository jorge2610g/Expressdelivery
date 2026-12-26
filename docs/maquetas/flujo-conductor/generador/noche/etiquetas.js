
/* ---------- etiquetas ---------- */
function rrect(g,x,y,w,h,r){g.beginPath();g.roundRect?g.roundRect(x,y,w,h,r):g.rect(x,y,w,h)}
function shadow(g,v,a,b,y){g.shadowColor=`rgba(5,15,40,${a})`;g.shadowBlur=b*v.dpr;g.shadowOffsetY=y*v.dpr}
/* caja respecto del punto anclado */
function labelBox(g,m,a){const t=tier(a);
 if(m===0){g.font=`800 ${[0,15.5,17.5,20][t]}px ${FONT}`;const w=g.measureText('+$'+a).width+6,h=22;return[-w/2,-h/2,w/2,h/2]}
 if(m===1){g.font=`750 12.5px ${FONT}`;const w=g.measureText('+$'+a).width+18;return[-w/2,-12,w/2,12]}
 if(m===2){g.font=`800 ${[0,13,14,15.5][t]}px ${FONT}`;const w=g.measureText('+$'+a).width+22;return[-w/2,-38,w/2,0]}
 g.font=`800 13.5px ${FONT}`;const w=g.measureText('+$'+a).width+22;return[-w/2,-42,w/2,0]}
function drawLabel(g,v,m,l){
 const{a,x,y,k,id}=l,t=tier(a),b=l.b,w=b[2]-b[0],isSel=sel===id;
 g.save();g.globalAlpha=k;g.translate(x,y);const sc=(.85+.15*k)*(sim?l.pop:isSel?1.12:1);g.scale(sc,sc);g.textBaseline='middle';g.textAlign='center';
 if(m===0){g.font=`800 ${[0,15.5,17.5,20][t]}px ${FONT}`;g.lineJoin='round';
  /* claro: azul marino con halo blanco; oscuro: blanco con sombra */
  if(claro){g.lineWidth=5;g.strokeStyle='#fff';g.shadowColor='rgba(255,255,255,.95)';g.shadowBlur=8*v.dpr;g.strokeText('+$'+a,0,1);g.shadowColor='transparent';g.strokeText('+$'+a,0,1);g.fillStyle='#0B2A5B'}
  else{shadow(g,v,.85,9,2);g.lineWidth=3;g.strokeStyle='rgba(8,18,48,.55)';g.strokeText('+$'+a,0,1);g.shadowColor='transparent';g.fillStyle='#fff'}
  g.fillText('+$'+a,0,1)}
 else if(m===1){shadow(g,v,.24,10,3);rrect(g,b[0],b[1],w,24,12);g.fillStyle='#fff';g.fill();g.shadowColor='transparent';
  if(isSel){g.lineWidth=2;g.strokeStyle='#0B57D0';g.stroke()}g.fillStyle='#0A3E9C';g.font=`750 12.5px ${FONT}`;g.fillText('+$'+a,0,.8)}
 else if(m===2){const col=['','#2F74EA','#0B57D0','#083F9E'][t];shadow(g,v,.3,10,4);
  g.beginPath();g.moveTo(-6,-10);g.lineTo(0,-2);g.lineTo(6,-10);g.closePath();g.fillStyle=col;g.fill();rrect(g,b[0],-37,w,29,11);g.fill();g.shadowColor='transparent';
  g.fillStyle='#fff';g.font=`800 ${[0,13,14,15.5][t]}px ${FONT}`;g.fillText('+$'+a,0,-22)}
 else{g.beginPath();g.moveTo(0,0);g.lineTo(0,-16);g.lineWidth=1.8;g.strokeStyle='#0A3E9C';g.stroke();
  g.beginPath();g.arc(0,0,3,0,7);g.fillStyle='#fff';g.fill();g.stroke();
  shadow(g,v,.34,12,5);rrect(g,b[0],-41,w,27,13.5);g.fillStyle='#fff';g.fill();g.shadowColor='transparent';
  if(isSel){g.lineWidth=2;g.strokeStyle='#0B57D0';g.stroke()}g.fillStyle='#0B57D0';g.font=`800 13.5px ${FONT}`;g.fillText('+$'+a,0,-27)}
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
function drawNames(g,v,m,taken){
 const C=PAL[claro?1:m],a=ramp(cam.s,.075,.11);if(a<=0)return;screen(g,v);g.font=`600 10.5px ${FONT}`;g.textAlign='center';g.textBaseline='middle';
 const used=[],max=cam.s<.2?4:7,next=new Map();
 const tryOne=(n,i)=>{if(used.length>=max)return;const p=proj(v,n.x,n.y),x=p[0],y=p[1];
  if(x<0||x>v.W||y<0||y>v.H||used.some(u=>u.t===n.t&&Math.hypot(u.x-x,u.y-y)<360))return;
  const p2=proj(v,n.x2,n.y2);let ang=Math.atan2(p2[1]-y,p2[0]-x);if(ang>Math.PI/2)ang-=Math.PI;if(ang<-Math.PI/2)ang+=Math.PI;
  const w=g.measureText(n.t).width;if(n.len*cam.s<Math.min(w*.7,56))return;
  const c=Math.abs(Math.cos(ang)),s=Math.abs(Math.sin(ang)),bw=(c*w+s*13)/2,bh=(s*w+c*13)/2,r=[x-bw,y-bh,x+bw,y+bh];
  if(r[0]<3||r[2]>v.W-3||r[1]<3||r[3]>v.H-3||taken.some(o=>hitR(r,o,9))||v.obst.some(o=>hitR(r,o,4))||used.some(u=>hitR(r,u.r,16)))return;
  used.push({t:n.t,x,y,r,g:ang});next.set(i,1)};
 for(const i of v.names.keys())tryOne(ANCH[i],i);
 for(let i=0;i<ANCH.length;i++)if(!next.has(i))tryOne(ANCH[i],i);
 v.names=next;g.globalAlpha=a;g.lineJoin='round';
 for(const u of used){g.save();g.translate(u.x,u.y);g.rotate(u.g);g.lineWidth=3;g.strokeStyle=C.halo;g.strokeText(u.t,0,0);g.fillStyle=C.name;g.fillText(u.t,0,0);g.restore()}
 g.globalAlpha=1;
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
  drawNight(g,v,q,now,L);
  if(shimmerAmt()>0)ambient=true;
  const dr=driverBoxes(g,v,m),lab=placeLabels(g,v,m,q,dr);
  drawNames(g,v,m,lab.placed);
  if(sim){screen(g,v);drawSim(g,v,m)}
  if(!sim||!v.obst.some(o=>hitR(dr.pin,o,4)))drawDriver(g,v,m,dr);screen(g,v);
  for(const l of lab.out)drawLabel(g,v,m,l);
  v.hits=lab.out;
 }
 
 if(busy)request();else if(ambient&&!slow)slow=setTimeout(()=>{slow=0;if(!raf)raf=requestAnimationFrame(frame)},34);
}
