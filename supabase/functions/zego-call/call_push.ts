// Avisos FCM de las llamadas de Stream; nunca llevan teléfono ni correo.
// Android: solo datos, la app lo dibuja sola (`CallNotifier`). iPhone: aviso
// visible sin CallKit, que se reemplaza cuando la llamada deja de sonar.
// El envío es el de `express-push-dispatch`, con el mismo secreto.
import {apnsBackgroundBlock, apnsBlock} from '../_shared/apns.ts';

// Versión de la app que ya sabe mostrar estos avisos.
export const streamCallMinBuild = 212;
// `calls_refresh` (volver a preguntar el proveedor) solo se entiende desde aquí.
export const callsRefreshMinBuild = 215;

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

// Mensaje para un iPhone. `event` dice por qué dejó de sonar (`call_ended`).
export function iosCallMessage(data: Record<string, string>, event = '') {
  const callId = data.call_id ?? '';
  if (data.type === 'incoming_call') {
    return {
      notification: {
        title: 'Llamada de Express',
        body: `${data.caller_name || 'Tu viaje'} te está llamando. Toca para contestar.`,
      },
      data,
      apns: apnsBlock({
        urgent: true,
        expiresAtMillis: Number(data.expires_at_millis) || Date.now() + 30000,
        threadId: callId,
        collapseId: callId,
        sound: 'express_llamada_entrante.wav',
      }),
    };
  }
  if (data.type === 'call_ended') {
    return {
      notification: {
        title: 'Llamada de Express',
        body: event === 'accepted'
          ? 'Llamada contestada.'
          : event === 'cancelled' || event === 'missed'
          ? 'Llamada perdida.'
          : 'La llamada terminó.',
      },
      data,
      // Mismo identificador: reemplaza al aviso que decía que estaba sonando.
      apns: apnsBlock({
        urgent: false,
        ttlSeconds: 3600,
        threadId: callId,
        collapseId: callId,
        sound: null,
        passive: true,
      }),
    };
  }
  return {data, apns: apnsBackgroundBlock()};
}

// Envía `data` a los teléfonos de esas personas que ya entienden ese aviso. Con
// `channel` null no se filtra por entorno. La versión mínima es solo de Android:
// la app de iPhone ya nace con las llamadas y numera sus compilaciones aparte.
export async function sendCallPush(
  admin: any,
  userIds: string | string[],
  channel: string | null,
  data: Record<string, string>,
  event = '',
) {
  const raw = Deno.env.get('FIREBASE_SERVICE_ACCOUNT_JSON') ?? '';
  const ids = Array.isArray(userIds) ? userIds : [userIds];
  if (!raw || !ids.length) return;
  const minBuild =
    data.type === 'calls_refresh' ? callsRefreshMinBuild : streamCallMinBuild;
  let query = admin
    .from('native_push_tokens')
    .select('token,platform')
    .in('user_id', ids)
    .eq('active', true)
    .or(`platform.eq.ios,and(platform.eq.android,app_build.gte.${minBuild})`);
  if (channel !== null) query = query.eq('channel', channel);
  const {data: devices, error} = await query;
  if (error) throw error;
  if (!devices?.length) return;
  const account = JSON.parse(raw);
  const authorization = 'Bearer ' + await accessToken(account);
  const url = 'https://fcm.googleapis.com/v1/projects/' +
    encodeURIComponent(account.project_id) + '/messages:send';
  await Promise.all(devices.map(async (device: {token: string; platform: string}) => {
    const response = await fetch(url, {
      method: 'POST',
      headers: {Authorization: authorization, 'Content-Type': 'application/json'},
      body: JSON.stringify({
        message: device.platform === 'ios'
          ? {token: device.token, ...iosCallMessage(data, event)}
          : {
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
