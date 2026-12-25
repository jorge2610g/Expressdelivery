const D=/*DATOS*/null;
const REDUCE=matchMedia('(prefers-reduced-motion: reduce)').matches;
const DUR=ms=>REDUCE?0:ms;
const clamp=(v,a,b)=>v<a?a:v>b?b:v, lerp=(a,b,t)=>a+(b-a)*t, smooth=t=>t*t*(3-2*t);
const ramp=(v,a,b)=>smooth(clamp((v-a)/(b-a),0,1));
const pairs=f=>{const o=[];for(let i=0;i<f.length;i+=2)o.push([f[i],f[i+1]]);return o};
const FONT='system-ui,-apple-system,Roboto,"Segoe UI",sans-serif';

/* ---------- geometría ---------- */
function resample(p,step){const o=[p[0]];for(let i=1;i<p.length;i++){const a=p[i-1],b=p[i],n=Math.max(1,Math.round(Math.hypot(b[0]-a[0],b[1]-a[1])/step));for(let k=1;k<=n;k++)o.push([lerp(a[0],b[0],k/n),lerp(a[1],b[1],k/n)])}return o}
function gauss(p,sig){const n=p.length,r=Math.ceil(sig*2.5),w=[];for(let k=-r;k<=r;k++)w.push(Math.exp(-k*k/(2*sig*sig)));
 return p.map((q,i)=>{const h=Math.min(r,i,n-1-i);let x=0,y=0,s=0;for(let k=-h;k<=h;k++){const a=p[i+k],g=w[k+r];x+=a[0]*g;y+=a[1]*g;s+=g}return h?[x/s,y/s]:q})}
function simplify(p,tol){if(p.length<3)return p;const a=p[0],b=p[p.length-1],dx=b[0]-a[0],dy=b[1]-a[1],l=Math.hypot(dx,dy)||1;let m=0,k=0;
 for(let i=1;i<p.length-1;i++){const d=Math.abs((p[i][0]-a[0])*dy-(p[i][1]-a[1])*dx)/l;if(d>m){m=d;k=i}}
 return m>tol?simplify(p.slice(0,k+1),tol).slice(0,-1).concat(simplify(p.slice(k),tol)):[a,b]}
function inside(p,x,y){let c=false;for(let i=0,j=p.length-1;i<p.length;j=i++){const a=p[i],b=p[j];if((a[1]>y)!==(b[1]>y)&&x<(b[0]-a[0])*(y-a[1])/(b[1]-a[1])+a[0])c=!c}return c}
function edgeDist(p,x,y){let m=1e18;for(let i=0;i<p.length;i++){const a=p[i],b=p[(i+1)%p.length],dx=b[0]-a[0],dy=b[1]-a[1],t=clamp(((x-a[0])*dx+(y-a[1])*dy)/(dx*dx+dy*dy||1),0,1),u=x-a[0]-t*dx,w=y-a[1]-t*dy,d=u*u+w*w;if(d<m)m=d}return Math.sqrt(m)}
function pathOf(p,closed=true){const P=new Path2D();p.forEach((q,i)=>i?P.lineTo(q[0],q[1]):P.moveTo(q[0],q[1]));if(closed)P.closePath();return P}
const hash=(a,b)=>{const s=Math.sin(a*127.1+b*311.7)*43758.5453;return s-Math.floor(s)};

/* ---------- costa ---------- */
const COAST=(()=>{const segs=D.costa.map(pairs),key=p=>p[0]+','+p[1];
 const open=segs.filter(s=>key(s[0])!==key(s[s.length-1])),closed=segs.filter(s=>key(s[0])===key(s[s.length-1]));
 const starts=new Map(open.map(s=>[key(s[0]),s])),ends=new Set(open.map(s=>key(s[s.length-1])));
 const chains=open.filter(s=>!ends.has(key(s[0]))).map(s=>{let c=s.slice(),n;while((n=starts.get(key(c[c.length-1])))){starts.delete(key(c[c.length-1]));c=c.concat(n.slice(1))}return c});
 chains.sort((a,b)=>b.length-a.length);let main=chains[0];if(main[0][1]>main[main.length-1][1])main=main.slice().reverse();return{main,closed}})();
const coastLine=COAST.main,nor=coastLine[0],bot=coastLine[coastLine.length-1];
const SEA=[[nor[0]+2600,-9000],[nor[0]+500,-4600],...coastLine,[bot[0]+600,bot[1]+900],[bot[0]+2000,8000],[-9000,8000],[-9000,-9000]];
const nearIdx=(x,y)=>{let k=0,m=1e18;coastLine.forEach((p,i)=>{const d=(p[0]-x)**2+(p[1]-y)**2;if(d<m){m=d;k=i}});return k};
/* tramo de costa sin espigones del puerto */
const PA=nearIdx(-1214,-2347),PB=nearIdx(-1582,-2354);
function coastPart(i,j){return simplify(coastLine.slice(i,j+1).filter((p,k)=>!(i+k>PA&&i+k<PB)),14)}

/* ---------- barrios: mapa político con bordes compartidos ---------- */
const i1=nearIdx(-80,-3230),i2=nearIdx(-1130,-2400),i3=nearIdx(-1640,-1230),i4=nearIdx(-760,0),i5=nearIdx(-380,1420),i6=coastLine.length-1;
const c1=coastLine[i1],c2=coastLine[i2],c3=coastLine[i3],c4=coastLine[i4],c5=coastLine[i5],c6=coastLine[i6];
const P1=[-985,-2478],Q1=[-335,-2420],N3=[815,-2270],N4=[1080,-2400],P2=[-1075,-1192],M=[-560,-1178],Q2=[-330,-1162],R=[548,-1082],B=[-690,-85],U=[-70,25],T=[444,68],S3=[1300,130],V=[-395,902],W=[-470,1262],H0=[590,1262],H1=[1182,890],S5=[1330,c6[1]+40],S6=[1700,c6[1]-200];
const WAY={
 zOut:[N4,[1010,-2700],[760,-3080],[640,-3420],[250,-3540],c1],
 circ0:[c2,P1],circ1:[P1,[-835,-2515],[-660,-2590],[-500,-2510],Q1],circ2:[Q1,[20,-2415],[355,-2292],[690,-2262],N3],circ3:[N3,N4],
 oh1:[c3,[-1525,-1202],[-1300,-1200],P2],oh2:[P2,M],oh3:[M,Q2],oh4:[Q2,R],
 morroCentro:[P1,[-1010,-2250],[-1085,-1980],[-1030,-1700],[-1095,-1450],P2],
 centroCol:[Q1,[-270,-2140],[-290,-1920],[-390,-1700],[-355,-1420],Q2],
 colOri:[N3,[665,-1990],[610,-1800],[590,-1430],R],
 brMer:[M,[-585,-900],[-570,-640],[-650,-360],B],bCoast:[B,c4],
 merOri:[R,[518,-782],[474,-312],T],
 n0:[B,[-305,-45],U],n1:[U,T],n2:[T,[840,88],S3],
 eastN:[N4,[1106,-1988],[929,-1812],[870,-1282],[910,-1000],[960,-750],[1180,-330],S3],
 cavHosp:[U,[-250,520],V],cavSur:[V,W],wCoast:[W,c5],
 hospE:[S3,[1290,420],H1],hsA:[V,[0,1040],H0],hsB:[H0,[715,1248],[990,1012],H1],
 pbSur:[H0,[640,1600],[780,2000],[860,2350],[1060,2900],[1150,3400],S5],
 surE:[H1,[1290,1220],[1310,1720],[1400,2085],[1580,2600],S6],
 south1:[c6,S5],south2:[S5,S6]
};
function organic(p,seed){
 const q=resample(p,16),n=q.length;let L=(n-1)*16;
 const noise=(s,wl,k)=>{const u=s/wl,i=Math.floor(u);return lerp(hash(i,k),hash(i+1,k),smooth(u-i))*2-1};
 const o=q.map((a,i)=>{const prev=q[Math.max(0,i-3)],next=q[Math.min(n-1,i+3)],dx=next[0]-prev[0],dy=next[1]-prev[1],l=Math.hypot(dx,dy)||1,s=i*16,
  taper=clamp(Math.min(s,L-s)/110,0,1),d=(noise(s,260,seed)*34+noise(s,105,seed+9)*15+noise(s,52,seed+23)*5)*taper;
  return[a[0]-dy/l*d,a[1]+dx/l*d]});
 return gauss(o,1.3);
}
const E={};Object.keys(WAY).forEach((k,i)=>E[k]=k==='circ0'?coastPart(i2,i2).concat([P1]):organic(WAY[k],i*3+1));
E.cZofri=coastPart(i1,i2);E.cMorro=coastPart(i2,i3);E.cBrasil=coastPart(i3,i4);E.cCav=coastPart(i4,i5);E.cBrava=coastPart(i5,i6);
const ZDEF=[
 ['Zofri','cZofri circ0 circ1 circ2 circ3 zOut'],
 ['El Morro','cMorro oh1 -morroCentro -circ0'],
 ['Centro','circ1 centroCol -oh3 -oh2 -morroCentro:r'],
 ['El Colorado','circ2 colOri -oh4 -centroCol'],
 ['Barrio Brasil','oh1 oh2 brMer bCoast cBrasil:r'],
 ['Mercado','oh3 oh4 merOri -n1 -n0 -brMer'],
 ['Oriente','-colOri circ3 eastN -n2 -merOri'],
 ['Cavancha','n0 cavHosp cavSur wCoast -cCav -bCoast'],
 ['Hospital','n1 n2 hospE -hsB -hsA -cavHosp'],
 ['Playa Brava','-cavSur hsA pbSur -south1 -cBrava -wCoast'],
 ['Huayquique','-pbSur hsB surE -south2']
];
/* El Morro y Centro comparten morroCentro en sentidos opuestos */
ZDEF[2][1]='circ1 centroCol -oh3 -oh2 -morroCentro';
ZDEF[1][1]='cMorro -oh1 morroCentro -circ0';
ZDEF[1][1]='cMorro oh1 -morroCentro -circ0';
ZDEF[2][1]='circ1 centroCol -oh3 -oh2 -morroCentro';
ZDEF[4][1]='oh1 oh2 brMer bCoast -cBrasil';

const BANDS=[['7 a 9','De 07:00 a 09:00'],['12 a 14','De 12:00 a 14:00'],['17 a 19','Ahora, de 17:00 a 19:00'],['19 a 21','De 19:00 a 21:00'],['21 a 23','De 21:00 a 23:00']];
/*      Zof Mor Cen Col Bra Mer Ori Cav Hos Bra Huay */
const PAY=[[800,0,500,0,300,300,0,0,500,0,300],[500,0,800,300,0,500,0,300,300,0,0],[800,0,500,0,0,300,300,500,0,300,0],[0,300,300,0,500,300,0,800,0,500,0],[0,300,300,0,500,0,0,800,300,500,0]];
const tier=a=>a>=800?3:a>=500?2:a>0?1:0;
/* un solo sistema: el azul es cuánta gente pide ahora; el monto sale solo si faltan conductores */
const HOT=[[3,7],[4,9],[4,8],[3,8],[5,3]];   /* con calor pero sin monto */
const heatOf=(b,i)=>PAY[b][i]?[0,1.55,2.2,3][tier(PAY[b][i])]:HOT[b].includes(i)?1:0;

const Z=ZDEF.map(([name,def],id)=>{
 let ring=[];for(let k of def.split(' ')){const rev=k[0]==='-';if(rev)k=k.slice(1);const s=rev?E[k].slice().reverse():E[k];ring.push(...s.slice(0,-1))}
 const xs=ring.map(p=>p[0]),ys=ring.map(p=>p[1]),bb=[Math.min(...xs),Math.min(...ys),Math.max(...xs),Math.max(...ys)];
 const lite=ring.filter((p,i)=>i%2===0);
 const cand=[];for(let x=bb[0];x<=bb[2];x+=80)for(let y=bb[1];y<=bb[3];y+=80)if(inside(lite,x,y)){const d=edgeDist(lite,x,y);if(d>50)cand.push([x,y,d])}
 let mx=0,my=0;for(const c of cand){mx+=c[0];my+=c[1]}mx/=cand.length;my/=cand.length;
 const score=c=>c[2]-.5*Math.hypot(c[0]-mx,c[1]-my);cand.sort((a,b)=>score(b)-score(a));
 const pole=cand[0],dmax=Math.max(...cand.map(c=>c[2]));
 /* segundo foco de demanda, lejos del primero */
 const second=cand.filter(c=>c[2]>dmax*.35).sort((a,b)=>Math.hypot(b[0]-pole[0],b[1]-pole[1])-Math.hypot(a[0]-pole[0],a[1]-pole[1]))[0]||pole;
 const foci=[[lerp(pole[0],second[0],.25),lerp(pole[1],second[1],.25),1,clamp(dmax*1.0,200,420)],[second[0],second[1],.7,clamp(dmax*.8,160,300)]];
 /* manchas de forma irregular alrededor de cada foco */
 const blobs=foci.map(([x,y,w,r],k)=>{const o=[];for(let i=0;i<40;i++){const a=i/40*Math.PI*2,q=1+.24*Math.sin(a*2+id*1.7+k)+.15*Math.sin(a*3+id*.9+k*2.3)+.07*Math.sin(a*5+id);o.push([x+Math.cos(a)*r*q*.82,y+Math.sin(a)*r*q*.82])}return{x,y,w,r,p:o}});
 /* contorno apenas metido hacia dentro, para separar las plataformas */
 let ar=0;for(let i=0;i<lite.length;i++){const a=lite[i],b=lite[(i+1)%lite.length];ar+=a[0]*b[1]-b[0]*a[1]}const sg=Math.sign(ar),n=lite.length;
 const slab=lite.map((p,i)=>{const a=lite[(i+n-2)%n],b=lite[(i+2)%n],dx=b[0]-a[0],dy=b[1]-a[1],l=Math.hypot(dx,dy)||1;return[p[0]-dy/l*13*sg,p[1]+dx/l*13*sg]});
 const h=slab.length>>1,prism=[...simplify(slab.slice(0,h+1),6).slice(0,-1),...simplify([...slab.slice(h),slab[0]],6).slice(0,-1)];
 return{id,name,ring,lite,slab:prism,blobs,path:pathOf(ring),bb,cand,pole,dmax,foci};
});
const zoneAt=(x,y)=>{for(const z of Z){const b=z.bb;if(x>=b[0]&&x<=b[2]&&y>=b[1]&&y<=b[3]&&inside(z.lite,x,y))return z}return null};
const field=(z,x,y)=>{let f=0;for(const[fx,fy,w,s]of z.foci)f=Math.max(f,w*Math.exp(-((x-fx)**2+(y-fy)**2)/(2*s*s*.72)));return f};

/* ---------- mapa base ---------- */
const LINES=[[],[],[]],ZST=Z.map(()=>[new Path2D(),new Path2D(),new Path2D()]),FLAT=[new Path2D(),new Path2D(),new Path2D()];
for(const[c,,f]of D.calles){
 const p=pairs(f);const xs=p.map(q=>q[0]),ys=p.map(q=>q[1]);
 LINES[c].push({p,b:[Math.min(...xs),Math.min(...ys),Math.max(...xs),Math.max(...ys)]});
 FLAT[c].moveTo(p[0][0],p[0][1]);for(let i=1;i<p.length;i++)FLAT[c].lineTo(p[i][0],p[i][1]);
 const q=resample(p,60);let last=null;
 for(let i=1;i<q.length;i++){const a=q[i-1],b=q[i],z=zoneAt((a[0]+b[0])/2,(a[1]+b[1])/2);
  if(z){const P=ZST[z.id][c];if(last!==z.id)P.moveTo(a[0],a[1]);P.lineTo(b[0],b[1])}last=z?z.id:null}
}
const GREEN=D.verde.map(pairs),BEACH=D.playa.map(f=>pairs(f.flat?f.flat():f));
const green=new Path2D();for(const g of GREEN)green.addPath(pathOf(g));
const beach=new Path2D();for(const g of BEACH)beach.addPath(pathOf(g));
const sea=pathOf(SEA),shore=pathOf(coastLine,false);
const islets=new Path2D();for(const s of COAST.closed)islets.addPath(pathOf(s));

const NAMES={'Avenida Arturo Prat Chacón':'Av. Arturo Prat','Avenida La Tirana':'Av. La Tirana','Avenida Circunvalación':'Av. Circunvalación',"Libertador Bernardo O'Higgins":"Av. O'Higgins",'Héroes de la Concepción':'Héroes de la Concepción','Tadeo Haenke':'Tadeo Haenke','Avenida Salvador Allende Gossens':'Av. Salvador Allende','Sotomayor':'Sotomayor','Avenida Francisco Bilbao':'Av. Francisco Bilbao'};
const ANCH=[];
for(const[c,n,f]of D.calles){const t=NAMES[n];if(!t)continue;const p=pairs(f);
 for(let i=0;i<p.length-1;i++){let j=i+1;const a=p[i];const ang=Math.atan2(p[j][1]-a[1],p[j][0]-a[0]);
  while(j+1<p.length){const g=Math.atan2(p[j+1][1]-a[1],p[j+1][0]-a[0]);if(Math.abs(Math.atan2(Math.sin(g-ang),Math.cos(g-ang)))>.06)break;j++}
  const b=p[j],len=Math.hypot(b[0]-a[0],b[1]-a[1]);if(len<90)continue;
  const parts=Math.max(1,Math.floor(len/450));for(let k=0;k<parts;k++){const u=(k+.5)/parts,x=lerp(a[0],b[0],u),y=lerp(a[1],b[1],u);ANCH.push({t,c,x,y,x2:x+(b[0]-a[0])/len*40,y2:y+(b[1]-a[1])/len*40,len:len/parts})}i=j-1}}
ANCH.sort((a,b)=>a.c-b.c||b.len-a.len);
