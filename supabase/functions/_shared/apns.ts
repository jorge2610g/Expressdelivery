// Avisos para iPhone por FCM (bloque `apns`) y configuración de Firebase iOS.
// Las usan `express-push-dispatch`, `zego-call` y `merchant-push`; se prueban con
// node en `apns.test.mjs`. Android ignora el bloque `apns`.

// La app de iPhone todavía no tiene el permiso de Apple para avisos urgentes
// (`com.apple.developer.usernotifications.time-sensitive`). Al añadirlo en
// `Runner.entitlements`, cambiar a true.
export const iosHasTimeSensitiveEntitlement = false;

export function apnsBlock(options: {
  urgent: boolean;
  ttlSeconds?: number;
  expiresAtMillis?: number;
  threadId?: string;
  collapseId?: string;
  sound?: string | null;
  passive?: boolean;
  now?: number;
}) {
  const now = options.now ?? Date.now();
  const expiration = options.expiresAtMillis !== undefined
    ? Math.floor(options.expiresAtMillis / 1000)
    : Math.floor(now / 1000) + (options.ttlSeconds ?? 900);
  const headers: Record<string, string> = {
    "apns-push-type": "alert",
    "apns-priority": options.urgent ? "10" : "5",
    "apns-expiration": String(expiration),
  };
  // Apple admite 64 bytes como máximo.
  if (options.collapseId) headers["apns-collapse-id"] = options.collapseId.slice(0, 64);
  const aps: Record<string, unknown> = {
    "interruption-level": options.passive
      ? "passive"
      : options.urgent && iosHasTimeSensitiveEntitlement
      ? "time-sensitive"
      : "active",
  };
  if (options.sound !== null) aps.sound = options.sound ?? "default";
  if (options.threadId) aps["thread-id"] = options.threadId;
  return { headers, payload: { aps } };
}

// Aviso mudo que solo despierta la app (no muestra nada).
export function apnsBackgroundBlock() {
  return {
    headers: { "apns-push-type": "background", "apns-priority": "5" },
    payload: { aps: { "content-available": 1 } },
  };
}

// Lo que Android dibuja en la tarjeta de oferta, en iPhone va en el texto.
export function iosOfferBody(body: string, fields: Record<string, string>) {
  const price = (fields.price_label ?? "").trim();
  const pickup = (fields.pickup_address ?? "").trim();
  const distance = (fields.pickup_distance_label ?? "").trim();
  const extra: string[] = [];
  if (price && price !== "Precio no disponible" && !body.includes(price)) extra.push(price);
  if (pickup && !body.includes(pickup)) extra.push("Recoger: " + pickup);
  if (distance) extra.push("a " + distance);
  return [body.trim(), extra.join(" · ")].filter(Boolean).join("\n");
}

// `GoogleService-Info.plist` (XML) → datos públicos para iniciar Firebase.
export function iosClientConfigFromPlist(xml: string) {
  const values: Record<string, string> = {};
  for (const match of xml.matchAll(/<key>([^<]+)<\/key>\s*<string>([^<]*)<\/string>/g)) {
    values[match[1]] = match[2].trim();
  }
  const config = {
    apiKey: values.API_KEY ?? "",
    appId: values.GOOGLE_APP_ID ?? "",
    messagingSenderId: values.GCM_SENDER_ID ?? "",
    projectId: values.PROJECT_ID ?? "",
    storageBucket: values.STORAGE_BUCKET ?? "",
  };
  return config.apiKey && config.appId && config.messagingSenderId && config.projectId
    ? config
    : null;
}

// App iOS de Firebase de este `bundleId`, por la API de administración (el token
// necesita `firebase.readonly`). null si no está registrada.
export async function fetchIosClientConfig(
  projectId: string,
  accessToken: string,
  bundleId: string,
  request: typeof fetch = fetch,
) {
  const get = async (path: string) => {
    const response = await request(
      "https://firebase.googleapis.com/v1beta1/projects/" + path,
      { headers: { Authorization: "Bearer " + accessToken } },
    );
    if (!response.ok) throw new Error("Firebase iOS respondió " + response.status);
    return await response.json();
  };
  const list = await get(encodeURIComponent(projectId) + "/iosApps");
  const apps: Array<Record<string, unknown>> = Array.isArray(list?.apps) ? list.apps : [];
  const app = apps.find((item) => String(item?.bundleId ?? "") === bundleId);
  if (!app?.appId) return null;
  const envelope = await get("-/iosApps/" + encodeURIComponent(String(app.appId)) + "/config");
  const encoded = String(envelope?.configFileContents ?? "");
  return encoded ? iosClientConfigFromPlist(atob(encoded)) : null;
}

// Aviso de la app de restaurantes (Express Aliados). Android recibe solo datos.
export function merchantApnsBlock(data: Record<string, string>, ttlSeconds: number, now?: number) {
  if (data.kind === "close") {
    const block = apnsBackgroundBlock();
    const expiration = Math.floor((now ?? Date.now()) / 1000) + ttlSeconds;
    return { ...block, headers: { ...block.headers, "apns-expiration": String(expiration) } };
  }
  const orderId = data.order_id ?? "";
  const block = apnsBlock({
    urgent: true,
    ttlSeconds,
    threadId: orderId,
    collapseId: orderId && (data.kind === "chat" || data.kind === "receipt")
      ? `${orderId}/${data.kind}`
      : orderId,
    sound: data.kind === "new" ? "pedido_aviso.caf" : "default",
    now,
  });
  block.payload.aps.alert = { title: data.title ?? "", body: data.body ?? "" };
  return block;
}
