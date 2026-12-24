// Captura la maqueta. uso: node maqueta.js <index.html> <salida> C1 E4 ...   Crea <código>_W.png y <código>_T.png
// C1~ventana:arg abre esa ventana y C1@vacio cambia el caso. Con DLG=1 usa el alto real de la pantalla.
const {chromium}=require('playwright'),fs=require('fs'),path=require('path');
(async()=>{const[,,html,out,...cs]=process.argv;fs.mkdirSync(out,{recursive:true});
 const f=path.join(out,'maqueta.html'),t=fs.readFileSync(html,'utf8'),n=t.replace('web:[1280,800],tel:[360,740]',process.env.DLG?'web:[1280,860],tel:[390,844]':'web:[1280,1500],tel:[390,1900]');if(n===t)console.log('AVISO: no se cambió el tamaño');fs.writeFileSync(f,n);
 const b=await chromium.launch();
 await Promise.all([0,1,2,3].map(async k=>{const v=k<2?'Web':'Teléfono',p=await b.newPage({viewport:{width:1900,height:2100}});
  for(const c of cs.filter((_,i)=>i%2===k%2)){await p.goto('about:blank');const[,code,dg,est]=c.match(/^([^~@]+)(?:~([^@]+))?(?:@(.+))?$/);
   await p.goto('file://'+path.resolve(f)+'#'+code.toLowerCase());await p.waitForTimeout(350);
   if(est)await p.selectOption('select[data-caso="est"]',est);
   if(dg)await p.evaluate(a=>{const x=document.createElement('button');x.dataset.a='dg:'+a;document.body.append(x);x.click();x.remove()},dg);
   await p.getByText(new RegExp('^'+v+'$')).first().click();await p.waitForTimeout(250);await(await p.$('.m')).screenshot({path:`${out}/${c}_${v[0]}.png`})}}));await b.close()})()
