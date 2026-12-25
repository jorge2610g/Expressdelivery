// Aviso FCM de solo datos para las llamadas de Stream en Android. La app lo
// dibuja sola (`CallNotifier`); nunca lleva teléfono ni correo.
// El envío es el de `express-push-dispatch`, con el mismo secreto.

// Versión de la app que ya sabe mostrar estos avisos.
export const streamCallMinBuild = 212;

function base64Url(bytes: Uint8Array) {
  let binary = '';
  for (const value of bytes) binary += String.fromCharCode(value);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

async function accessToken(account: {
  client_email: string;
  private_key: string;
  token_uri?: string;
}) {
  const now = Math.floor(Date.now() / 1000);
  const tokenUri = account.token_uri || 'https://oauth2.googleapis.com/token';
  const encoder = new TextEncoder();
  const part = (value: unknown) => base64Url(encoder.encode(JSON.stringify(value)));
  const unsigned = `${part({alg: 'RS256', typ: 'JWT'})}.${part({
    iss: account.client_email,
    scope: 'https://www.googleapis.com/auth/firebase.messaging',
    aud: tokenUri,
    iat: now,
    exp: now + 3600,
  })}`;
  const pem = account.private_key
    .replace('-----BEGIN PRIVATE KEY-----', '')
    .replace('-----END PRIVATE KEY-----', '')
    .replace(/\s+/g, '');
  const key = await crypto.subtle.importKey(
    'pkcs8',
    Uint8Array.from(atob(pem), (char) => char.charCodeAt(0)),
    {name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256'},
    false,
    ['sign'],
  );
  const signature = new Uint8Array(
    await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, encoder.encode(unsigned)),
  );
  const response = await fetch(tokenUri, {
    method: 'POST',
    headers: {'Content-Type': 'application/x-www-form-urlencoded'},
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${unsigned}.${base64Url(signature)}`,
    }),
    signal: AbortSignal.timeout(8000),
  });
  const token = (await response.json().catch(() => ({})))?.access_token;
  if (!response.ok || !token) throw new Error(`FCM auth ${response.status}`);
  return String(token);
}

// Envía `data` a los teléfonos Android de esa persona que ya entienden llamadas.
export async function sendCallPush(
  admin: any,
  userId: string,
  channel: string,
  data: Record<string, string>,
) {
  const raw = Deno.env.get('FIREBASE_SERVICE_ACCOUNT_JSON') ?? '';
  if (!raw) return;
  const {data: devices, error} = await admin
    .from('native_push_tokens')
    .select('token')
    .eq('user_id', userId)
    .eq('active', true)
    .eq('platform', 'android')
    .eq('channel', channel)
    .gte('app_build', streamCallMinBuild);
  if (error) throw error;
  if (!devices?.length) return;
  const account = JSON.parse(raw);
  const authorization = 'Bearer ' + await accessToken(account);
  const url = 'https://fcm.googleapis.com/v1/projects/' +
    encodeURIComponent(account.project_id) + '/messages:send';
  await Promise.all(devices.map(async (device: {token: string}) => {
    const response = await fetch(url, {
      method: 'POST',
      headers: {Authorization: authorization, 'Content-Type': 'application/json'},
      body: JSON.stringify({
        message: {
          token: device.token,
          data,
          android: {priority: 'HIGH', ttl: '30s'},
        },
      }),
      signal: AbortSignal.timeout(8000),
    });
    // Sin registrar el token: solo el código.
    if (!response.ok) console.warn('call push', response.status);
    await response.body?.cancel();
  }));
}
