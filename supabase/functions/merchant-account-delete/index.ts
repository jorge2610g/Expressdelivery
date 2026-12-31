import { createClient } from 'npm:@supabase/supabase-js@2';

// «Eliminar mi cuenta» del portal de comercios (verify_jwt = true). Acciones: check y delete.
// La cuenta es siempre la de la sesión: nunca se acepta un user_id del cliente.

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
  });
}

function serviceKey() {
  const legacy = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (legacy) return legacy;
  const raw = Deno.env.get('SUPABASE_SECRET_KEYS');
  if (!raw) throw new Error('No hay clave de servicio');
  const parsed = JSON.parse(raw);
  if (!parsed.default) throw new Error('No hay secret key default');
  return parsed.default;
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json({ error: 'Método no permitido' }, 405);
  try {
    const authorization = req.headers.get('authorization') ?? '';
    if (!authorization.startsWith('Bearer ')) return json({ error: 'Sesión requerida' }, 401);
    const userClient = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: userData, error: userError } = await userClient.auth.getUser();
    if (userError || !userData?.user) return json({ error: 'Sesión no válida' }, 401);

    const body = await req.json().catch(() => ({}));
    const action = String(body?.action ?? '');
    if (action !== 'check' && action !== 'delete') return json({ error: 'Acción no válida' }, 400);
    if (action === 'delete' && body?.confirm !== 'ELIMINAR') {
      return json({ error: 'Falta la confirmación' }, 400);
    }

    const admin = createClient(Deno.env.get('SUPABASE_URL')!, serviceKey(), {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const params = { p_user_id: userData.user.id };

    if (action === 'check') {
      const { data, error } = await admin.rpc('merchant_account_delete_check_v1', params);
      if (error) throw error;
      return json(data);
    }

    const { data, error } = await admin.rpc('merchant_account_delete_v1', params);
    if (error) {
      if (error.message === 'merchant_account_blocked') return json({ error: 'blocked' }, 409);
      throw error;
    }

    const byBucket = new Map<string, string[]>();
    for (const file of (data?.files ?? []) as { bucket: string; path: string }[]) {
      byBucket.set(file.bucket, [...(byBucket.get(file.bucket) ?? []), file.path]);
    }
    for (const [bucket, paths] of byBucket) {
      try {
        const { error: removeError } = await admin.storage.from(bucket).remove(paths);
        if (removeError) throw removeError;
      } catch (_) {
        // Sin rutas ni identificadores: llevan datos de la cuenta.
        console.error('merchant-account-delete: no se borraron archivos', bucket, paths.length);
      }
    }
    return json({ deleted: true });
  } catch (error) {
    console.error('merchant-account-delete', (error as { code?: string })?.code ?? 'error');
    return json({ error: 'No se pudo completar. Inténtalo otra vez.' }, 500);
  }
});
