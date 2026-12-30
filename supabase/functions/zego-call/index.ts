import {createClient} from 'npm:@supabase/supabase-js@2.95.0';

import {sendCallPush} from './call_push.ts';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

const activeTripStatuses = new Set([
  'driver_assigned',
  'driver_arriving',
  'driver_waiting',
  'in_progress',
]);

// Envíos / pedidos de restaurante: el cliente y el repartidor se llaman igual que en un viaje.
const activeDeliveryStatuses = new Set(['accepted', 'picked_up', 'in_transit']);
// El cliente llama al repartidor solo cuando ya lleva su pedido; el repartidor, siempre.
const customerCallDeliveryStatuses = new Set(['picked_up', 'in_transit']);

const tokenTtlSeconds = 6 * 60 * 60;
const callInviteTimeoutSeconds = 30;
const maxCallSeconds = 5 * 60;

// Stream (getstream.io Video): web, Android y iPhone, solo con el interruptor stream_calls_enabled.
const streamApiBase = 'https://video.stream-io-api.com/api/v2';
// Tiempo máximo por intento y espera antes del único reintento.
const streamTimeoutMs = 4000;
const streamRetryDelayMs = 500;
// Máximo de personas avisadas cuando cambia el proveedor de llamadas.
const callsRefreshMaxUsers = 300;
// Quien recibe debe haberse conectado a Stream hace poco para que le suene.
const streamPeerFreshMs = 6 * 60 * 60 * 1000;

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {...corsHeaders, 'Content-Type': 'application/json'},
  });
}

function serviceKey() {
  const legacy = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (legacy) return legacy;
  const raw = Deno.env.get('SUPABASE_SECRET_KEYS');
  if (!raw) throw new Error('No hay clave de servicio Supabase disponible');
  const parsed = JSON.parse(raw);
  if (!parsed.default) throw new Error('No hay secret key default');
  return parsed.default;
}

function httpError(status: number, code: string, message: string) {
  const e = new Error(message);
  (e as any).status = status;
  (e as any).code = code;
  return e;
}

function userClient(req: Request) {
  const authorization = req.headers.get('authorization') ?? '';
  if (!authorization.startsWith('Bearer ')) {
    throw httpError(401, 'unauthorized', 'Sesión requerida');
  }
  return createClient(
    Deno.env.get('SUPABASE_URL')!,
    Deno.env.get('SUPABASE_ANON_KEY')!,
    {
      global: {headers: {Authorization: authorization}},
      auth: {persistSession: false, autoRefreshToken: false},
    },
  );
}

function adminClient() {
  return createClient(
    Deno.env.get('SUPABASE_URL')!,
    serviceKey(),
    {auth: {persistSession: false, autoRefreshToken: false}},
  );
}

async function requireUser(req: Request) {
  const client = userClient(req);
  const authorization = req.headers.get('authorization') ?? '';
  const token = authorization.replace(/^Bearer\s+/i, '');
  const {data, error} = await client.auth.getUser(token);
  if (!error && data.user) return data.user;
  // Sesión cerrada desde el servidor: la librería de Auth entrega
  // `session_not_found` como AuthSessionMissingError. La app sale sola con esto.
  const code = String((error as any)?.code ?? '');
  const message = String(error?.message ?? '');
  if (token && (code === 'session_not_found' ||
    error?.name === 'AuthSessionMissingError' ||
    message.includes('session_not_found') ||
    message.includes('Session from session_id claim in JWT does not exist'))) {
    throw httpError(401, 'session_closed', 'session_closed');
  }
  // Auth sin red o caído: no es culpa de la sesión.
  const status = Number((error as any)?.status ?? -1);
  if (status >= 500 || status === 0 || error?.name === 'AuthRetryableFetchError') {
    throw httpError(503, 'auth_unavailable', 'auth_unavailable');
  }
  throw httpError(401, 'unauthorized', 'Sesión inválida');
}

function normalizeChannel(value: unknown) {
  return String(value ?? '').trim().toLowerCase() === 'preview'
    ? 'preview'
    : 'production';
}

function zegoUserId(userId: string) {
  // ZEGOCLOUD/ZIM limits userID length. A UUID without hyphens is exactly
  // 32 characters and remains deterministic/unique without exposing phone data.
  return userId.replace(/-/g, '');
}

function callId() {
  const bytes = new Uint8Array(16);
  crypto.getRandomValues(bytes);
  return 'c_' +
    Array.from(bytes, (value) => value.toString(16).padStart(2, '0')).join('');
}

function configured() {
  const appId = Number(Deno.env.get('ZEGO_APP_ID') ?? '');
  const serverSecret = Deno.env.get('ZEGO_SERVER_SECRET') ?? '';
  return Number.isInteger(appId) && appId > 0 && serverSecret.length === 32;
}

function publicConfig() {
  return {
    configured: configured(),
    appID: configured() ? Number(Deno.env.get('ZEGO_APP_ID')) : null,
    resourceID: (Deno.env.get('ZEGO_RESOURCE_ID') ?? '').trim() || null,
    inviteTimeoutSeconds: callInviteTimeoutSeconds,
    maxCallSeconds,
  };
}

function bytesToBase64(bytes: Uint8Array) {
  let binary = '';
  for (const value of bytes) binary += String.fromCharCode(value);
  return btoa(binary);
}

function asciiRandom(length: number) {
  const alphabet = '0123456789abcdefghijklmnopqrstuvwxyz';
  const random = new Uint8Array(length);
  crypto.getRandomValues(random);
  return Array.from(random, (value) => alphabet[value % alphabet.length]).join('');
}

async function generateToken04(
  appId: number,
  userId: string,
  secret: string,
  effectiveTimeInSeconds: number,
) {
  if (!Number.isInteger(appId) || appId <= 0) throw new Error('ZEGO_APP_ID inválido');
  if (!userId) throw new Error('ZEGO userID inválido');
  if (secret.length !== 32) throw new Error('ZEGO_SERVER_SECRET debe tener 32 caracteres');

  const createTime = Math.floor(Date.now() / 1000);
  const expire = createTime + effectiveTimeInSeconds;
  // ZEGO's official Token04 generator uses rand.Int31(): 0..2^31-1.
  // A random signed Int32 can be negative, creating a rejected ZIM token
  // (50131: appSign and token all auth err) for some call attempts.
  const nonceArray = new Uint32Array(1);
  crypto.getRandomValues(nonceArray);
  const nonce = nonceArray[0] & 0x7fffffff;
  const tokenInfo = {
    app_id: appId,
    user_id: userId,
    nonce,
    ctime: createTime,
    expire,
    payload: '',
  };

  const ivText = asciiRandom(16);
  const encoder = new TextEncoder();
  const key = await crypto.subtle.importKey(
    'raw',
    encoder.encode(secret),
    {name: 'AES-CBC'},
    false,
    ['encrypt'],
  );
  const encrypted = new Uint8Array(
    await crypto.subtle.encrypt(
      {name: 'AES-CBC', iv: encoder.encode(ivText)},
      key,
      encoder.encode(JSON.stringify(tokenInfo)),
    ),
  );
  const ivBytes = encoder.encode(ivText);

  const packed = new Uint8Array(
    8 + 2 + ivBytes.length + 2 + encrypted.length,
  );
  const view = new DataView(packed.buffer);
  view.setBigInt64(0, BigInt(expire), false);
  view.setUint16(8, ivBytes.length, false);
  packed.set(ivBytes, 10);
  const encryptedLengthOffset = 10 + ivBytes.length;
  view.setUint16(encryptedLengthOffset, encrypted.length, false);
  packed.set(encrypted, encryptedLengthOffset + 2);

  return '04' + bytesToBase64(packed);
}

function streamApiKey() {
  return (Deno.env.get('STREAM_API_KEY') ?? '').trim();
}

function streamConfigured() {
  return streamApiKey() !== '' &&
    (Deno.env.get('STREAM_API_SECRET') ?? '').trim() !== '';
}

function base64Url(bytes: Uint8Array) {
  return bytesToBase64(bytes).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

async function streamJwt(payload: Record<string, unknown>) {
  const encoder = new TextEncoder();
  const part = (value: unknown) => base64Url(encoder.encode(JSON.stringify(value)));
  const data = `${part({alg: 'HS256', typ: 'JWT'})}.${part(payload)}`;
  const key = await crypto.subtle.importKey(
    'raw',
    encoder.encode((Deno.env.get('STREAM_API_SECRET') ?? '').trim()),
    {name: 'HMAC', hash: 'SHA-256'},
    false,
    ['sign'],
  );
  const signature = new Uint8Array(
    await crypto.subtle.sign('HMAC', key, encoder.encode(data)),
  );
  return `${data}.${base64Url(signature)}`;
}

async function streamUserToken(userId: string) {
  const now = Math.floor(Date.now() / 1000);
  return await streamJwt({
    user_id: zegoUserId(userId),
    iat: now - 60,
    exp: now + tokenTtlSeconds,
  });
}

// `outage` marca los fallos graves del proveedor (sin red, 5xx, cuenta o cupo);
// un 400, 404 o 409 es de esa petición y no cuenta para la emergencia.
function streamError(message: string, outage: boolean) {
  const e = httpError(502, 'stream_unavailable', message);
  (e as any).outage = outage;
  return e;
}

// Un solo reintento, solo sin respuesta o con 5xx. Repetir es seguro: POST
// /video/call/default/{id} es get-or-create con el mismo id y el alta de
// usuarios y mark_ended tampoco duplican nada.
async function streamPost(path: string, body: unknown) {
  const serverToken = await streamJwt({
    server: true,
    iat: Math.floor(Date.now() / 1000) - 60,
  });
  for (let attempt = 1; ; attempt++) {
    let response: Response;
    try {
      response = await fetch(
        `${streamApiBase}${path}?api_key=${encodeURIComponent(streamApiKey())}`,
        {
          method: 'POST',
          headers: {
            Authorization: serverToken,
            'stream-auth-type': 'jwt',
            'Content-Type': 'application/json',
          },
          body: JSON.stringify(body),
          signal: AbortSignal.timeout(streamTimeoutMs),
        },
      );
    } catch (_) {
      // Sin red o sin respuesta a tiempo. El error original no se registra:
      // lleva la URL con la clave.
      console.warn('stream', path.split('/')[1], 'sin respuesta');
      if (attempt > 1) throw streamError('Stream sin respuesta', true);
      await new Promise((resolve) => setTimeout(resolve, streamRetryDelayMs));
      continue;
    }
    if (response.ok) {
      await response.body?.cancel();
      return;
    }
    // Solo código y motivo en el registro; nunca la URL, que lleva la clave.
    const detail = await response.json().catch(() => ({}));
    console.warn('stream', path.split('/')[1], response.status, detail?.code,
      String(detail?.message ?? '').slice(0, 300));
    if (response.status >= 500 && attempt === 1) {
      await new Promise((resolve) => setTimeout(resolve, streamRetryDelayMs));
      continue;
    }
    throw streamError(
      `Stream respondió ${response.status}`,
      response.status >= 500 || [401, 402, 403, 429].includes(response.status),
    );
  }
}

// A Stream solo se le manda el id opaco y el primer nombre: nunca teléfono ni correo.
async function upsertStreamUsers(users: Array<{id: string; name: string}>) {
  await streamPost('/users', {
    users: Object.fromEntries(users.map((u) => [u.id, {id: u.id, name: u.name}])),
  });
}

// Al abrir o cerrar una emergencia, quienes usaron llamadas hace poco vuelven a
// preguntar qué proveedor toca. En segundo plano: nunca retrasa la respuesta.
function broadcastCallsRefresh(admin: ReturnType<typeof adminClient>) {
  const task = (async () => {
    const {data, error} = await admin
      .from('voice_call_sessions')
      .select('user_id')
      .gte('last_seen_at', new Date(Date.now() - streamPeerFreshMs).toISOString())
      .order('last_seen_at', {ascending: false})
      .limit(callsRefreshMaxUsers);
    if (error) throw error;
    const userIds = (data ?? []).map((row: any) => String(row.user_id));
    await sendCallPush(admin, userIds, null, {type: 'calls_refresh'});
  })().catch(() => console.warn('calls_refresh no disponible'));
  (globalThis as any).EdgeRuntime?.waitUntil(task);
}

// Anota cómo respondió Stream. Nunca rompe la llamada.
async function reportStream(
  admin: ReturnType<typeof adminClient>,
  ok: boolean,
  userId: string,
  call: boolean,
  failure?: unknown,
) {
  try {
    const {data, error} = await admin.rpc('stream_call_report_v1', {
      p_ok: ok,
      p_user: userId,
      p_error: failure instanceof Error ? failure.message : null,
      p_call: call,
    });
    if (error) {
      console.warn('stream_call_report_v1', error.code);
      return null;
    }
    if (data?.changed === true) broadcastCallsRefresh(admin);
    return data;
  } catch (_) {
    console.warn('stream_call_report_v1 no disponible');
    return null;
  }
}

// Stream es siempre el principal. Solo con una emergencia grave declarada (y
// ZEGO configurado) se usa el respaldo; si falla nuestra consulta, Stream.
async function emergencyAllowsStream(
  admin: ReturnType<typeof adminClient>,
  userId: string,
  fullName: unknown,
) {
  try {
    if (!configured()) return true;
    const {data, error} = await admin.rpc('stream_call_mode_v1');
    if (error || data?.emergency !== true) return true;
    if (data.probe !== true) return false;
    // Esta petición prueba si Stream ya volvió: crea una llamada muda, sin
    // timbre ni otras personas, y la cierra.
    try {
      const me = zegoUserId(userId);
      const probe = `/video/call/default/${callId()}`;
      await upsertStreamUsers([{id: me, name: safeDisplayName(fullName)}]);
      await streamPost(probe, {data: {created_by_id: me}});
      await streamPost(`${probe}/mark_ended`, {}).catch(() => {});
    } catch (failure) {
      if ((failure as any)?.outage) await reportStream(admin, false, userId, true, failure);
      // Si respondió, aunque rechace la prueba, Stream ya no está caído.
      if ((failure as any)?.outage !== false) return false;
    }
    const report = await reportStream(admin, true, userId, true);
    return report?.emergency === false;
  } catch (_) {
    return true;
  }
}

async function resolveUseStream(
  admin: ReturnType<typeof adminClient>,
  body: any,
  userId: string,
  fullName: unknown,
) {
  if (!Array.isArray(body?.supports) || !body.supports.includes('stream')) return false;
  if (!['web', 'android', 'ios'].includes(body?.platform) || !streamConfigured()) return false;
  const {data, error} = await admin.rpc('feature_switch_enabled_v1', {
    p_key: 'stream_calls_enabled',
    p_user: userId,
  });
  // Un error nuestro no manda a nadie al respaldo: se reintenta después.
  if (error) throw httpError(503, 'calls_check_unavailable', 'No se pudo comprobar el servicio');
  if (data !== true) return false;
  return await emergencyAllowsStream(admin, userId, fullName);
}

// Anotar la sesión nunca rompe la llamada. Para ZEGO solo se actualiza la fila
// existente (no se escribe una fila por cada persona que no usa Stream).
async function noteVoiceSession(
  admin: ReturnType<typeof adminClient>,
  userId: string,
  provider: 'zegocloud' | 'stream',
  platform: unknown,
) {
  try {
    const row = {
      provider,
      platform: platform === 'web' || platform === 'android' || platform === 'ios'
        ? platform
        : null,
      last_seen_at: new Date().toISOString(),
    };
    const {error} = provider === 'stream'
      ? await admin.from('voice_call_sessions').upsert({user_id: userId, ...row})
      : await admin.from('voice_call_sessions').update(row).eq('user_id', userId);
    if (error) console.warn('voice_call_sessions', error.code);
  } catch (_) {
    console.warn('voice_call_sessions no disponible');
  }
}

// El aviso nunca retrasa la respuesta ni rompe la llamada.
function pushCall(
  admin: ReturnType<typeof adminClient>,
  userId: string,
  channel: string,
  data: Record<string, string>,
  event = '',
) {
  const task = sendCallPush(admin, userId, channel, data, event)
    .catch(() => console.warn('call push no disponible'));
  (globalThis as any).EdgeRuntime?.waitUntil(task);
}

async function userSummary(
  admin: ReturnType<typeof adminClient>,
  userId: string,
) {
  const {data, error} = await admin
    .from('users')
    .select('id,full_name,account_status')
    .eq('id', userId)
    .maybeSingle();
  if (error) throw error;
  if (!data) throw new Error('Usuario no encontrado');
  return data;
}

async function issueToken(userId: string) {
  if (!configured()) return null;
  const appId = Number(Deno.env.get('ZEGO_APP_ID'));
  const secret = Deno.env.get('ZEGO_SERVER_SECRET')!;
  return await generateToken04(
    appId,
    zegoUserId(userId),
    secret,
    tokenTtlSeconds,
  );
}

function safeDisplayName(fullName: unknown) {
  const name = String(fullName ?? '').trim();
  if (!name) return 'Usuario Express';
  const first = name.split(/\s+/)[0].replace(/[^\p{L}\p{N}_-]/gu, '');
  return first || 'Usuario Express';
}

async function resolveActiveTrip(
  admin: ReturnType<typeof adminClient>,
  tripId: string,
  userId: string,
  channel: string,
) {
  const {data: trip, error} = await admin
    .from('trips')
    .select('id,passenger_id,driver_id,status,channel')
    .eq('id', tripId)
    .maybeSingle();
  if (error) throw error;
  if (!trip) {
    const e = new Error('Viaje no encontrado');
    (e as any).status = 404;
    (e as any).code = 'trip_not_found';
    throw e;
  }
  if (trip.channel !== channel) {
    const e = new Error('El viaje pertenece a otro entorno');
    (e as any).status = 409;
    (e as any).code = 'channel_mismatch';
    throw e;
  }
  if (!activeTripStatuses.has(String(trip.status))) {
    const e = new Error('Las llamadas solo están disponibles durante un viaje activo');
    (e as any).status = 409;
    (e as any).code = 'trip_not_active';
    throw e;
  }
  if (trip.passenger_id !== userId && trip.driver_id !== userId) {
    const e = new Error('No perteneces a este viaje');
    (e as any).status = 403;
    (e as any).code = 'not_trip_participant';
    throw e;
  }
  if (!trip.passenger_id || !trip.driver_id) {
    const e = new Error('El viaje todavía no tiene ambas partes asignadas');
    (e as any).status = 409;
    (e as any).code = 'trip_participants_incomplete';
    throw e;
  }
  return trip;
}

async function resolveActiveDelivery(
  admin: ReturnType<typeof adminClient>,
  deliveryId: string,
  userId: string,
  channel: string,
) {
  const {data: delivery, error} = await admin
    .from('delivery_requests')
    .select('id,customer_id,courier_id,status,channel')
    .eq('id', deliveryId)
    .maybeSingle();
  if (error) throw error;
  if (!delivery) {
    const e = new Error('Pedido no encontrado');
    (e as any).status = 404;
    (e as any).code = 'delivery_not_found';
    throw e;
  }
  if (delivery.channel !== channel) {
    const e = new Error('El pedido pertenece a otro entorno');
    (e as any).status = 409;
    (e as any).code = 'channel_mismatch';
    throw e;
  }
  if (!activeDeliveryStatuses.has(String(delivery.status))) {
    const e = new Error('Las llamadas solo están disponibles durante un pedido activo');
    (e as any).status = 409;
    (e as any).code = 'delivery_not_active';
    throw e;
  }
  if (delivery.customer_id !== userId && delivery.courier_id !== userId) {
    const e = new Error('No perteneces a este pedido');
    (e as any).status = 403;
    (e as any).code = 'not_delivery_participant';
    throw e;
  }
  if (!delivery.customer_id || !delivery.courier_id) {
    const e = new Error('El pedido todavía no tiene repartidor asignado');
    (e as any).status = 409;
    (e as any).code = 'delivery_participants_incomplete';
    throw e;
  }
  return delivery;
}

async function enforceCallCooldown(
  admin: ReturnType<typeof adminClient>,
  tripId: string,
  callerId: string,
  column: 'trip_id' | 'delivery_id' = 'trip_id',
) {
  // Only attempts that could have reached the other participant may
  // throttle a retry. 'failed' includes SDK/bootstrap errors
  // before an invitation could ring; keeping them in the 30-second window
  // caused repeated 429s while Web ZEGO was unable to initialize.
  // A cancelled call MAY have rung, so it remains subject to cooldown.
  // Only a call still being set up ('initiated') throttles a retry; calls that
  // were answered, declined, cancelled or ended must not block calling again.
  const since = new Date(Date.now() - 10 * 1000).toISOString();
  const {count, error} = await admin
    .from('private_voice_calls')
    .select('id', {count: 'exact', head: true})
    .eq(column, tripId)
    .eq('caller_id', callerId)
    .eq('status', 'initiated')
    .gte('initiated_at', since);
  if (error) throw error;
  if ((count ?? 0) > 0) {
    const e = new Error('Espera unos segundos antes de volver a llamar');
    (e as any).status = 429;
    (e as any).code = 'call_cooldown';
    throw e;
  }
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', {headers: corsHeaders});
  }
  if (req.method !== 'POST') {
    return json({ok: false, code: 'method_not_allowed'}, 405);
  }

  try {
    const user = await requireUser(req);
    const body = await req.json().catch(() => ({}));
    const action = String(body?.action ?? '').trim().toLowerCase();
    const channel = normalizeChannel(body?.channel);
    const admin = adminClient();

    // Interruptor por alcance (entorno + país + zona) «zego_calls_enabled»: con las llamadas por
    // internet apagadas para esa cuenta no se conecta nada con ZEGO ni se crean llamadas.
    // El resto de acciones (event) sigue funcionando para cerrar llamadas viejas.
    if (action === 'bootstrap' || action === 'prepare') {
      const {data: callsOn} = await admin.rpc('feature_switch_enabled_v1', {
        p_key: 'zego_calls_enabled',
        p_user: user.id,
      });
      if (callsOn !== true) {
        if (action === 'bootstrap') {
          return json({
            ok: true,
            configured: false,
            disabled: true,
            appID: null,
            resourceID: null,
          });
        }
        return json({
          ok: false,
          code: 'calls_disabled',
          message: 'Las llamadas por internet están apagadas.',
        }, 503);
      }
    }

    const me = await userSummary(admin, user.id);

    const useStream = (action === 'bootstrap' || action === 'prepare') &&
      await resolveUseStream(admin, body, user.id, me.full_name);

    if (action === 'bootstrap') {
      if (useStream) {
        const userName = safeDisplayName(me.full_name);
        try {
          await upsertStreamUsers([{id: zegoUserId(user.id), name: userName}]);
        } catch (failure) {
          if ((failure as any)?.outage) await reportStream(admin, false, user.id, false, failure);
          throw failure;
        }
        await reportStream(admin, true, user.id, false);
        const token = await streamUserToken(user.id);
        await noteVoiceSession(admin, user.id, 'stream', body?.platform);
        return json({
          ok: true,
          provider: 'stream',
          configured: true,
          apiKey: streamApiKey(),
          token,
          userID: zegoUserId(user.id),
          userName,
          inviteTimeoutSeconds: callInviteTimeoutSeconds,
          maxCallSeconds,
          tokenExpiresInSeconds: tokenTtlSeconds,
        });
      }
      await noteVoiceSession(admin, user.id, 'zegocloud', body?.platform);
      const cfg = publicConfig();
      if (!cfg.configured) {
        return json({
          ok: true,
          provider: 'zegocloud',
          ...cfg,
        });
      }
      const token = await issueToken(user.id);
      return json({
        ok: true,
        provider: 'zegocloud',
        ...cfg,
        userID: zegoUserId(user.id),
        userName: safeDisplayName(me.full_name),
        token,
        tokenExpiresInSeconds: tokenTtlSeconds,
      });
    }

    if (action === 'peer_name') {
      // Name of the other participant of an active trip, by ZEGO userID
      // (a UUID without hyphens). Only reveals a first name or a role.
      const raw = String(body?.peerUserID ?? '').trim().toLowerCase();
      if (!/^[0-9a-f]{32}$/.test(raw)) {
        return json({ok: false, code: 'invalid_peer'}, 400);
      }
      const peerId = `${raw.slice(0, 8)}-${raw.slice(8, 12)}-${raw.slice(12, 16)}-${raw.slice(16, 20)}-${raw.slice(20)}`;
      const {data: shared} = await admin
        .from('trips')
        .select('id,passenger_id,driver_id')
        .eq('channel', channel)
        .in('status', [...activeTripStatuses])
        .or(`and(passenger_id.eq.${user.id},driver_id.eq.${peerId}),and(passenger_id.eq.${peerId},driver_id.eq.${user.id})`)
        .limit(1);
      let peerIsPassenger = false;
      let isDeliveryPair = false;
      if (shared && shared.length > 0) {
        peerIsPassenger = shared[0].passenger_id === peerId;
      } else {
        const {data: sharedDelivery} = await admin
          .from('delivery_requests')
          .select('id,customer_id,courier_id')
          .eq('channel', channel)
          .in('status', [...activeDeliveryStatuses])
          .or(`and(customer_id.eq.${user.id},courier_id.eq.${peerId}),and(customer_id.eq.${peerId},courier_id.eq.${user.id})`)
          .limit(1);
        if (!sharedDelivery || sharedDelivery.length === 0) {
          return json({ok: true, name: ''});
        }
        peerIsPassenger = sharedDelivery[0].customer_id === peerId;
        isDeliveryPair = true;
      }
      const peer = await userSummary(admin, peerId);
      return json({
        ok: true,
        name: String(peer.full_name ?? '').trim()
          ? safeDisplayName(peer.full_name)
          : (peerIsPassenger
              ? (isDeliveryPair ? 'Cliente' : 'Pasajero')
              : (isDeliveryPair ? 'Repartidor' : 'Conductor')),
      });
    }

    if (action === 'prepare') {
      if (!useStream && !configured()) {
        return json({
          ok: false,
          code: 'zego_not_configured',
          message: 'ZEGOCLOUD todavía no tiene credenciales configuradas.',
          ...publicConfig(),
        }, 503);
      }
      const deliveryId = String(body?.deliveryId ?? '').trim();
      const isDelivery = deliveryId !== '';
      const tripId = String(body?.tripId ?? '').trim();
      if (isDelivery
        ? !/^[0-9a-f-]{36}$/i.test(deliveryId)
        : !/^[0-9a-f-]{36}$/i.test(tripId)) {
        return json({ok: false, code: isDelivery ? 'invalid_delivery_id' : 'invalid_trip_id'}, 400);
      }

      // Un pedido/envío activo funciona como un viaje: cliente = «pasajero», repartidor = «conductor».
      let serviceId: string;
      let callerIsPassenger: boolean;
      let peerId: string;
      if (isDelivery) {
        const delivery = await resolveActiveDelivery(admin, deliveryId, user.id, channel);
        serviceId = delivery.id;
        callerIsPassenger = delivery.customer_id === user.id;
        // Antes de crear nada y de contar la espera entre llamadas.
        if (callerIsPassenger && !customerCallDeliveryStatuses.has(String(delivery.status))) {
          return json({
            ok: false,
            code: 'customer_call_too_early',
            message:
              'Podrás llamar cuando el repartidor tenga tu pedido. Mientras tanto, escríbele por el chat.',
          }, 409);
        }
        peerId = callerIsPassenger ? delivery.courier_id : delivery.customer_id;
        await enforceCallCooldown(admin, delivery.id, user.id, 'delivery_id');
      } else {
        const trip = await resolveActiveTrip(admin, tripId, user.id, channel);
        serviceId = trip.id;
        callerIsPassenger = trip.passenger_id === user.id;
        peerId = callerIsPassenger ? trip.driver_id : trip.passenger_id;
        await enforceCallCooldown(admin, trip.id, user.id);
      }
      const callerRole = callerIsPassenger ? 'passenger' : 'driver';
      const [peer, freshMe] = await Promise.all([
        userSummary(admin, peerId),
        userSummary(admin, user.id),
      ]);

      // Si la otra persona está en el otro proveedor no le sonaría: no se crea
      // nada y se le pide que vuelva a conectar.
      const {data: session, error: sessionError} = await admin
        .from('voice_call_sessions')
        .select('provider,last_seen_at')
        .eq('user_id', peerId)
        .maybeSingle();
      if (sessionError && useStream) throw sessionError;
      const peerFresh = !!session &&
        Date.now() - Date.parse(session.last_seen_at) <= streamPeerFreshMs;
      const peerMismatch = useStream
        ? !peerFresh || session?.provider !== 'stream'
        : peerFresh && session?.provider === 'stream';
      if (peerMismatch) {
        pushCall(admin, peerId, channel, {type: 'calls_refresh'});
        return json({
          ok: false,
          code: 'peer_calls_unavailable',
          message: 'La otra persona no puede recibir la llamada por internet ahora.',
        }, 409);
      }
      const callerLabel = String(freshMe.full_name ?? '').trim()
        ? safeDisplayName(freshMe.full_name)
        : (callerIsPassenger
          ? (isDelivery ? 'Cliente' : 'Pasajero')
          : (isDelivery ? 'Repartidor' : 'Conductor'));
      const peerUserName = String(peer.full_name ?? '').trim()
        ? safeDisplayName(peer.full_name)
        : (callerIsPassenger
          ? (isDelivery ? 'Repartidor Express' : 'Conductor Express')
          : (isDelivery ? 'Cliente Express' : 'Pasajero Express'));

      // Validate token generation BEFORE logging a new call. Token
      // failures must not create a phantom call or block a user's retry.
      const token = useStream
        ? await streamUserToken(user.id)
        : await issueToken(user.id);
      const zCallId = callId();
      const {data: callRow, error: callError} = await admin
        .from('private_voice_calls')
        .insert({
          trip_id: isDelivery ? null : serviceId,
          delivery_id: isDelivery ? serviceId : null,
          channel,
          call_id: zCallId,
          caller_id: user.id,
          callee_id: peerId,
          caller_role: callerRole,
          provider: useStream ? 'stream' : 'zegocloud',
          status: 'initiated',
          metadata: {
            privacy: 'phone_numbers_hidden',
            audio_recorded: false,
            max_call_seconds: maxCallSeconds,
          },
        })
        .select('id')
        .single();
      if (callError) throw callError;

      if (useStream) {
        const callerId = zegoUserId(user.id);
        const calleeId = zegoUserId(peerId);
        try {
          await upsertStreamUsers([
            {id: callerId, name: safeDisplayName(freshMe.full_name)},
            {id: calleeId, name: safeDisplayName(peer.full_name)},
          ]);
          // El timbre lo envía el servidor al crear la llamada.
          await streamPost(`/video/call/default/${zCallId}`, {
            ring: true,
            video: false,
            data: {
              created_by_id: callerId,
              video: false,
              members: [{user_id: callerId}, {user_id: calleeId}],
              custom: {app: 'express', callerName: callerLabel},
              settings_override: {
                audio: {
                  default_device: 'earpiece',
                  mic_default_on: true,
                  speaker_default_on: false,
                },
                // Stream exige la resolución aunque el video esté apagado.
                video: {
                  enabled: false,
                  camera_default_on: false,
                  // Vacío, la librería de Android no puede leer la llamada.
                  camera_facing: 'front',
                  target_resolution: {width: 240, height: 240},
                },
                limits: {max_duration_seconds: maxCallSeconds},
                ring: {
                  auto_cancel_timeout_ms: callInviteTimeoutSeconds * 1000,
                  incoming_call_timeout_ms: callInviteTimeoutSeconds * 1000,
                  missed_call_timeout_ms: callInviteTimeoutSeconds * 1000,
                },
              },
            },
          });
        } catch (failure) {
          const failedAt = new Date().toISOString();
          await admin.from('private_voice_calls')
            .update({status: 'failed', ended_at: failedAt, updated_at: failedAt})
            .eq('id', callRow.id);
          // En esta llamada no se cambia a ZEGO: solo se anota si es grave.
          if ((failure as any)?.outage) await reportStream(admin, false, user.id, true, failure);
          throw httpError(502, 'stream_unavailable', 'Stream no disponible');
        }
        await reportStream(admin, true, user.id, true);
        // Con la app en segundo plano o cerrada, el timbre lo pone este aviso.
        pushCall(admin, peerId, channel, {
          type: 'incoming_call',
          call_id: zCallId,
          caller_name: callerLabel,
          expires_at_millis: String(Date.now() + callInviteTimeoutSeconds * 1000),
        });
        return json({
          ok: true,
          provider: 'stream',
          configured: true,
          apiKey: streamApiKey(),
          token,
          callType: 'default',
          callID: zCallId,
          callLogID: callRow.id,
          userID: callerId,
          userName: safeDisplayName(freshMe.full_name),
          callerLabel,
          peerUserID: calleeId,
          peerUserName,
          inviteTimeoutSeconds: callInviteTimeoutSeconds,
          maxCallSeconds,
          tokenExpiresInSeconds: tokenTtlSeconds,
          privacy: {
            phoneNumbersShared: false,
            audioRecorded: false,
          },
        });
      }

      return json({
        ok: true,
        provider: 'zegocloud',
        ...publicConfig(),
        callLogID: callRow.id,
        callID: zCallId,
        userID: zegoUserId(user.id),
        userName: safeDisplayName(freshMe.full_name),
        callerLabel,
        peerUserID: zegoUserId(peerId),
        peerUserName,
        token,
        tokenExpiresInSeconds: tokenTtlSeconds,
        privacy: {
          phoneNumbersShared: false,
          audioRecorded: false,
        },
      });
    }

    if (action === 'status') {
      // Read-only: has this call already ended? Lets the side that is still
      // connected close its screen when the other side hung up.
      const zegoCallId = String(body?.callID ?? '').trim();
      if (!/^c_[0-9a-f]{32}$/.test(zegoCallId)) {
        return json({ok: false, code: 'invalid_call_id'}, 400);
      }
      const {data: row, error} = await admin
        .from('private_voice_calls')
        .select('caller_id,callee_id,ended_at')
        .eq('call_id', zegoCallId)
        .maybeSingle();
      if (error) throw error;
      if (!row) return json({ok: true, ended: false});
      if (row.caller_id !== user.id && row.callee_id !== user.id) {
        return json({ok: false, code: 'not_call_participant'}, 403);
      }
      return json({ok: true, ended: !!row.ended_at});
    }

    if (action === 'event') {
      let callLogId = String(body?.callLogID ?? '').trim();
      const zegoCallId = String(body?.callID ?? '').trim();
      const event = String(body?.event ?? '').trim().toLowerCase();
      if (!callLogId && /^c_[0-9a-f]{32}$/.test(zegoCallId)) {
        // The receiving side only knows the ZEGO room id.
        const {data: byRoom} = await admin
          .from('private_voice_calls')
          .select('id')
          .eq('call_id', zegoCallId)
          .maybeSingle();
        callLogId = String(byRoom?.id ?? '');
      }
      if (!/^[0-9a-f-]{36}$/i.test(callLogId)) {
        return json({ok: false, code: 'invalid_call_log_id'}, 400);
      }
      const allowedEvents = new Set([
        'accepted',
        'declined',
        'missed',
        'cancelled',
        'ended',
        'failed',
      ]);
      if (!allowedEvents.has(event)) {
        return json({ok: false, code: 'invalid_call_event'}, 400);
      }

      const {data: row, error} = await admin
        .from('private_voice_calls')
        .select('*')
        .eq('id', callLogId)
        .maybeSingle();
      if (error) throw error;
      if (!row) return json({ok: false, code: 'call_not_found'}, 404);
      if (row.caller_id !== user.id && row.callee_id !== user.id) {
        return json({ok: false, code: 'not_call_participant'}, 403);
      }

      // Both sides report the end of a call: keep the first closing event.
      if (row.ended_at) return json({ok: true});

      const now = new Date();
      const update: Record<string, unknown> = {
        status: event,
        updated_at: now.toISOString(),
      };
      if (event === 'accepted' && !row.answered_at) {
        update.answered_at = now.toISOString();
      }
      if (['declined', 'missed', 'cancelled', 'ended', 'failed'].includes(event)) {
        update.ended_at = now.toISOString();
        if (row.answered_at) {
          const answered = new Date(row.answered_at).getTime();
          update.duration_seconds = Math.max(
            0,
            Math.min(maxCallSeconds, Math.round((now.getTime() - answered) / 1000)),
          );
        }
      }
      const {error: updateError} = await admin
        .from('private_voice_calls')
        .update(update)
        .eq('id', callLogId);
      if (updateError) throw updateError;
      if (row.provider === 'stream' && !row.answered_at) {
        // Rechazada (quizá desde el aviso, sin Stream abierto): quien llama
        // deja de esperar.
        if (event === 'declined') {
          try {
            await streamPost(`/video/call/default/${row.call_id}/mark_ended`, {});
          } catch (_) {
            console.warn('stream mark_ended no disponible');
          }
        }
        // Contestada o cerrada: se quita el aviso en quien recibe.
        pushCall(admin, row.callee_id, row.channel, {
          type: 'call_ended',
          call_id: row.call_id,
        }, event);
      }
      return json({ok: true});
    }

    return json({ok: false, code: 'unsupported_action'}, 400);
  } catch (error) {
    console.error('zego-call error', error);
    const status = Number((error as any)?.status ?? 500);
    const code = String((error as any)?.code ?? 'zego_call_error');
    const rawMessage = error instanceof Error ? error.message : String(error);
    return json({
      ok: false,
      code,
      message:
        status >= 500
          ? 'No pudimos preparar la llamada privada.'
          : rawMessage,
    }, status);
  }
});
