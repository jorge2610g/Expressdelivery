/* ---------- montaje en la maqueta del conductor ---------- */
let lastW=0;
const RO=new ResizeObserver(()=>{if(root.clientWidth&&root.clientWidth!==lastW){lastW=root.clientWidth;layout(false)}});
RO.observe(root);
root.querySelectorAll('[data-modo]').forEach(b=>b.onclick=()=>modo(b.dataset.modo==='claro'));
card();modo(true);layout(false);lastW=root.clientWidth;
/* cada paso de la maqueta deja el mapa en su estado */
function paso(p){
 const v=views[0];stopSim();ayuda(false);anim=vel=null;sel=null;
 DRIVER[0]=CASA[0];DRIVER[1]=CASA[1];
 if(p==='sin'){const z=Z[4];DRIVER[0]=z.pole[0];DRIVER[1]=z.pole[1]}
 if(band!==(p==='hour'?3:2))setBand(p==='hour'?3:2);
 v.keep.clear();
 if(p==='near')flyTo(DRIVER[0],DRIVER[1],.3,v);
 else if(p==='sin')flyTo(DRIVER[0],DRIVER[1],.18,v);
 else flyTo(home.x,home.y-(v.H/2-(v.free[1]+v.free[3])/2)/fitS,fitS,v);
 if(p==='zone')setSel(7);
 if(p==='info')ayuda(true);
 if(p==='demo')startSim(v);
 card();request();
}
return{paso,quitar(){dead=true;cancelAnimationFrame(raf);clearTimeout(slow);RO.disconnect();root.innerHTML=''}};
