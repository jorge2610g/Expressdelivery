// Recargas de billetera con Supabase y Mercado Pago simulados: límites en pesos,
// la nueva reemplaza a la vieja y lo pagado se acredita una sola vez.
// Ejecutar: node --test test/driver_wallet_gateway.test.mjs
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import test from 'node:test';

const db={rows:[],credits:[]};let n=0;
class Q{constructor(t){this.t=t;this.f=[];}select(){return this}insert(v){this.ins=v;return this}update(v){this.up=v;return this}eq(k,v){this.f.push(r=>r[k]===v);return this}is(){return this}gt(){return this}gte(k,v){this.f.push(r=>r[k]>=v);return this}order(k,o){this.o=[k,o];return this}limit(x){this.l=x;return this}single(){this.s=1;return this}maybeSingle(){this.s=1;return this}
then(ok){let d;if(this.t==='account_runtime_bindings')d=[{user_id:'u',environment:'production'}];else if(this.t==='users')d=[{id:'u',account_status:'active',active_mode:'driver',phone:'+56911111111'}];else if(this.t==='driver_profiles')d=[{id:'u',approval_status:'approved',zone_id:'z'}];else d=db.rows;
if(this.ins){const r={id:'00000000-0000-0000-0000-00000000000'+(++n),status:'pending',created_at:Date.now()+n,expires_at:new Date(Date.now()+18e5).toISOString(),...this.ins};d.push(r);return ok({data:r})}
let r=d.filter(x=>this.f.every(f=>f(x)));if(this.up)r.forEach(x=>Object.assign(x,this.up));if(this.o)r=[...r].sort((a,b)=>b[this.o[0]]>a[this.o[0]]?1:-1);if(this.l)r=r.slice(0,this.l);r=r.map(x=>({...x}));return ok({data:this.s?r[0]:r})}}
const createClient=()=>({auth:{getUser:async()=>({data:{user:{id:'u'}}})},from:t=>new Q(t),rpc:async(f,p)=>{if(f==='current_operating_context')return{data:{zone_id:'z',country_code:'CL',currency_code:'CLP'}};if(f==='is_active_audit_user')return{data:false};if(f==='service_get_zone_payment_provider_settings')return{data:{provider:'mercado_pago',access_token:'t',extra_config:{site_id:'MLC'}}};if(f==='service_finalize_verified_wallet_gateway'){const r=db.rows.find(x=>x.id===p.p_checkout_id);if(r.status!=='paid'){r.status='paid';db.credits.push(r.amount)}return{data:{paid:true}}}throw f}});

test('recarga nueva reemplaza a la pendiente',async()=>{
let h;globalThis.Deno={env:{get:()=>'x'},serve:f=>h=f};const paid=new Set(),closed=[];let down=false;
globalThis.fetch=async(u,o={})=>{const j=(b,s=200)=>new Response(JSON.stringify(b),{status:s});if(o.method==='PUT'){closed.push(u.split('/').pop());assert(JSON.parse(o.body).expires);return j({})}if(o.method==='POST'){if(down)return j({message:'caído'},500);const b=JSON.parse(o.body);return j({id:'p'+b.items[0].id.slice(-1),init_point:'https://mp/'+b.items[0].unit_price})}
const ref=new URL(u).searchParams.get('external_reference'),id=ref.split(':')[1],r=db.rows.find(x=>x.id===id);return j({results:paid.has(id)?[{status:'approved',external_reference:ref,currency_id:'CLP',transaction_amount:r.amount,id:1}]:[]})};
const code=stripTypeScriptTypes(readFileSync(new URL('../supabase/functions/driver-wallet-gateway/index.ts',import.meta.url),'utf8')).replace(/^import .*supabase-js@2';$/m,'const {createClient}=globalThis.__stub;');
globalThis.__stub={createClient};
await import('data:text/javascript;base64,'+Buffer.from(code).toString('base64'));
const c=async b=>(await h(new Request('http://x',{method:'POST',headers:{authorization:'Bearer t'},body:JSON.stringify(b)}))).json();const mk=a=>c({action:'create',amount:a});
for(const a of [999,100001,1500.5])assert.equal((await mk(a)).ok,false);
let a=await mk(1000);assert.equal(a.checkout_url,'https://mp/1000');
let b=await mk(100000);assert.equal(b.checkout_url,'https://mp/100000');assert.deepEqual(db.rows.map(r=>r.status),['replaced','pending']);assert.deepEqual(closed,['p1']);
assert.equal((await c({action:'pending'})).checkout.amount,100000);
paid.add(a.checkout_id);await c({action:'pending'});await c({action:'pending'});assert.deepEqual(db.credits,[1000]); // pago tardío: una sola vez
paid.add(b.checkout_id);let d=await mk(5000);assert.equal(d.status,'paid');assert.deepEqual(db.credits,[1000,100000]);assert.equal(db.rows.length,2);
let e=await mk(7000);down=true;assert.equal((await mk(8000)).ok,false);assert.equal(db.rows.find(r=>r.id===e.checkout_id).status,'pending');down=false;
assert.equal((await c({action:'status',checkout_id:e.checkout_id})).approved,false);
});
