import { createClient } from "npm:@supabase/supabase-js@2";
import { fetchIosClientConfig, merchantApnsBlock } from "../_shared/apns.ts";

// Avisos de las apps Android de restaurantes y del panel (app=admin). Separada de express-push-dispatch (viajes y pasajeros).
// GET  ?client_config=android|ios[&app=admin]  → datos públicos de Firebase de esta app.
// POST con x-express-push-secret (solo la base) → envía a los teléfonos del local o del administrador.
const APPS = {
  restaurante: { id: "com.expressdelivery.restaurante", tokens: "merchant_push_tokens" },
  admin: { id: "com.expressdelivery.admin", tokens: "admin_push_tokens" },
};
type App = (typeof APPS)[keyof typeof APPS];
const appFor = (name: unknown): App => name === "admin" ? APPS.admin : APPS.restaurante;
const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false, autoRefreshToken: false } },
);

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });

type FirebaseServiceAccount = {
  project_id: string;
  client_email: string;
  private_key: string;
  token_uri?: string;
};

function bytesToBase64Url(bytes: Uint8Array) {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary)
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/g, "");
}

function textToBase64Url(value: string) {
  return bytesToBase64Url(new TextEncoder().encode(value));
}

function pemPkcs8Bytes(pem: string) {
  const clean = pem
    .replace("-----BEGIN PRIVATE KEY-----", "")
    .replace("-----END PRIVATE KEY-----", "")
    .replace(/\s+/g, "");
  const raw = atob(clean);
  return Uint8Array.from(raw, (char) => char.charCodeAt(0));
}

async function firebaseToken(
  account: FirebaseServiceAccount,
  scope: string,
) {
  const now = Math.floor(Date.now() / 1000);
  const tokenUri =
    account.token_uri || "https://oauth2.googleapis.com/token";
  const header = textToBase64Url(
    JSON.stringify({ alg: "RS256", typ: "JWT" }),
  );
  const payload = textToBase64Url(
    JSON.stringify({
      iss: account.client_email,
      scope,
      aud: tokenUri,
      iat: now,
      exp: now + 3600,
    }),
  );
  const unsigned = header + "." + payload;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemPkcs8Bytes(account.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = new Uint8Array(
    await crypto.subtle.sign(
      "RSASSA-PKCS1-v1_5",
      key,
      new TextEncoder().encode(unsigned),
    ),
  );
  const assertion = unsigned + "." + bytesToBase64Url(signature);
  const response = await fetch(tokenUri, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!response.ok) {
    throw new Error(
      "No se pudo autenticar Firebase: " +
        (await response.text()),
    );
  }
  const body = await response.json();
  const token = body?.access_token?.toString() ?? "";
  if (!token) throw new Error("Firebase no devolvió access_token.");
  return token;
}

function timingSafeEqual(a: string, b: string) {
  const left = new TextEncoder().encode(a);
  const right = new TextEncoder().encode(b);
  let diff = left.length ^ right.length;
  const length = Math.max(left.length, right.length);
  for (let i = 0; i < length; i++) {
    diff |= (left[i] ?? 0) ^ (right[i] ?? 0);
  }
  return diff === 0;
}

function account(): FirebaseServiceAccount {
  const raw = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON");
  if (!raw) throw new Error("Falta la cuenta de Firebase");
  return JSON.parse(raw);
}

async function clientConfig(target: App) {
  const acc = account();
  const token = await firebaseToken(acc, "https://www.googleapis.com/auth/firebase.readonly");
  const get = async (path: string) => {
    const r = await fetch("https://firebase.googleapis.com/v1beta1/projects/" + path, {
      headers: { Authorization: "Bearer " + token },
    });
    if (!r.ok) throw new Error("Firebase respondió " + r.status);
    return await r.json();
  };
  const { apps = [] } = await get(encodeURIComponent(acc.project_id) + "/androidApps");
  const app = apps.find((a: Record<string, string>) => a.packageName === target.id);
  if (!app) return null;
  const { configFileContents } = await get("-/androidApps/" + encodeURIComponent(app.appId) + "/config");
  const file = JSON.parse(atob(configFileContents));
  // deno-lint-ignore no-explicit-any
  const client = file.client.find((c: any) => c.client_info?.android_client_info?.package_name === target.id);
  return {
    apiKey: client.api_key[0].current_key,
    appId: client.client_info.mobilesdk_app_id,
    messagingSenderId: file.project_info.project_number,
    projectId: file.project_info.project_id,
  };
}

async function iosClientConfig(target: App) {
  const acc = account();
  const token = await firebaseToken(acc, "https://www.googleapis.com/auth/firebase.readonly");
  const config = await fetchIosClientConfig(acc.project_id, token, target.id);
  if (!config) return null;
  const { apiKey, appId, messagingSenderId, projectId } = config;
  return { apiKey, appId, messagingSenderId, projectId };
}

async function send(target: App, tokens: string[], data: Record<string, string>) {
  const acc = account();
  const access = await firebaseToken(acc, "https://www.googleapis.com/auth/firebase.messaging");
  const ttlSeconds = data.kind === "chat" ? 3600 : 10800;
  const results = await Promise.all(tokens.map(async (token) => {
    const r = await fetch(
      "https://fcm.googleapis.com/v1/projects/" + encodeURIComponent(acc.project_id) + "/messages:send",
      {
        method: "POST",
        headers: { Authorization: "Bearer " + access, "Content-Type": "application/json" },
        // Android, solo datos: la app arma el aviso con el sonido que eligió el local y lo repite
        // hasta atenderlo. El iPhone de un local necesita el bloque apns (el panel admin no).
        body: JSON.stringify({
          message: {
            token,
            data,
            android: { priority: "HIGH", ttl: `${ttlSeconds}s` },
            ...(target === APPS.restaurante ? { apns: merchantApnsBlock(data, ttlSeconds) } : {}),
          },
        }),
      },
    );
    if (r.ok) return true;
    const detail = await r.text();
    if (r.status === 404 || detail.includes("UNREGISTERED")) {
      await supabase.from(target.tokens).delete().eq("token", token);
    } else console.error("FCM", r.status, detail.slice(0, 300));
    return false;
  }));
  return results.filter(Boolean).length;
}

Deno.serve(async (req: Request) => {
  try {
    if (req.method === "GET") {
      const query = new URL(req.url).searchParams;
      const platform = query.get("client_config");
      if (platform !== "android" && platform !== "ios") return json({ error: "No encontrado" }, 404);
      const target = appFor(query.get("app"));
      const config = platform === "ios" ? await iosClientConfig(target) : await clientConfig(target);
      return config ? json(config) : json({ error: "App sin registrar en Firebase" }, 404);
    }
    if (req.method !== "POST") return json({ error: "Método no permitido" }, 405);
    const supplied = req.headers.get("x-express-push-secret") ?? "";
    const { data: config } = await supabase.from("push_server_config").select("webhook_secret").eq("id", true).single();
    if (!supplied || !config?.webhook_secret || !timingSafeEqual(supplied, config.webhook_secret)) {
      return json({ error: "No autorizado" }, 401);
    }
    const { app, tokens, data } = await req.json();
    const text = Object.fromEntries(Object.entries(data ?? {}).map(([k, v]) => [k, String(v ?? "")]));
    return json({ enviados: await send(appFor(app), tokens ?? [], text), de: tokens?.length ?? 0 });
  } catch (error) {
    console.error("merchant-push", (error as Error).message);
    return json({ error: "No se pudo completar" }, 500);
  }
});
