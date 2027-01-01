import { createClient } from 'npm:@supabase/supabase-js@2';

// Borra las fotos de cuentas ya eliminadas (verify_jwt = false). Solo la base la llama, con
// x-express-push-secret. Qué se borra lo decide la base: nunca se acepta una cuenta ni una ruta.

function serviceKey() {
  const legacy = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (legacy) return legacy;
  const parsed = JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS') || '{}');
  if (!parsed.default) throw new Error('No hay clave de servicio');
  return parsed.default;
}

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {status, headers: {'Content-Type': 'application/json', 'Cache-Control': 'no-store'}});

function timingSafeEqual(a: string, b: string) {
  const left = new TextEncoder().encode(a);
  const right = new TextEncoder().encode(b);
  let diff = left.length ^ right.length;
  const length = Math.max(left.length, right.length);
  for (let i = 0; i < length; i++) diff |= (left[i] ?? 0) ^ (right[i] ?? 0);
  return diff === 0;
}

Deno.serve(async (req: Request) => {
  if (req.method !== 'POST') return json({error: 'Método no permitido'}, 405);
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, serviceKey(), {
      auth: {persistSession: false, autoRefreshToken: false},
    });
    const supplied = req.headers.get('x-express-push-secret') ?? '';
    const {data: config} = await admin.from('push_server_config').select('webhook_secret').eq('id', true).single();
    if (!supplied || !config?.webhook_secret || !timingSafeEqual(supplied, config.webhook_secret)) {
      return json({error: 'No autorizado'}, 401);
    }
    const {data, error} = await admin.rpc('service_deleted_account_files_v1');
    if (error) throw error;
    const byBucket = new Map<string, string[]>();
    for (const file of (data ?? []) as {bucket: string; path: string}[]) {
      byBucket.set(file.bucket, [...(byBucket.get(file.bucket) ?? []), file.path]);
    }
    let removed = 0;
    for (const [bucket, paths] of byBucket) {
      const {data: gone, error: removeError} = await admin.storage.from(bucket).remove(paths);
      // Sin rutas en el registro: llevan datos de la cuenta. El próximo turno lo repite.
      if (removeError) console.error('deleted-account-files: no se borraron', bucket, paths.length);
      else removed += gone?.length ?? 0;
    }
    const {error: doneError} = await admin.rpc('service_deleted_account_files_done_v1');
    if (doneError) throw doneError;
    return json({ok: true, removed});
  } catch (_e) {
    console.error('deleted-account-files: no se pudo completar');
    return json({error: 'No se pudo completar'}, 500);
  }
});
