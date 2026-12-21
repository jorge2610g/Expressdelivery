const {chromium}=require('playwright');(async()=>{const b=await chromium.launch({args:['--allow-file-access-from-files']});const d='file://'+__dirname+'/';
await Promise.all([...'abc'].map(async k=>{const p=await b.newPage({viewport:{width:1024,height:1024}});await p.goto(d+`icon_${k}.html`);await p.waitForTimeout(500);await p.screenshot({path:`icon_${k}.png`})}));
await b.close()})()