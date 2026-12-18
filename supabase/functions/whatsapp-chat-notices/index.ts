import { createNoticeWorker } from './notices.mjs';
const base='https://zgpijrznvaskgcmauwxx.supabase.co';
Deno.serve(createNoticeWorker({base,env:(k:string)=>Deno.env.get(k)}));
