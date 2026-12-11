import { createDirectWebhook } from './webhook.mjs';
const base = 'https://zgpijrznvaskgcmauwxx.supabase.co';
const env = (name: string) => Deno.env.get(name);
Deno.serve(createDirectWebhook({env, base}));
