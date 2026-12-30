import { campaignDelayMs, sharePending } from "./dispatch_policy.ts";
import {
  apnsBlock,
  fetchIosClientConfig,
  iosClientConfigFromPlist,
  iosOfferBody,
} from "../_shared/apns.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import webpush from "npm:web-push@3.6.7";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const supabase = createClient(supabaseUrl, serviceRoleKey, {
  auth: { persistSession: false, autoRefreshToken: false },
});

type PushConfig = {
  vapid_public_key: string | null;
  vapid_private_key: string | null;
  webhook_secret: string;
};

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

async function firebaseAccessToken(account: FirebaseServiceAccount) {
  const now = Math.floor(Date.now() / 1000);
  const tokenUri =
    account.token_uri || "https://oauth2.googleapis.com/token";

  const header = textToBase64Url(
    JSON.stringify({ alg: "RS256", typ: "JWT" }),
  );
  const payload = textToBase64Url(
    JSON.stringify({
      iss: account.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: tokenUri,
      iat: now,
      exp: now + 3600,
    }),
  );
  const unsigned = header + "." + payload;

  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemPkcs8Bytes(account.private_key),
    {
      name: "RSASSA-PKCS1-v1_5",
      hash: "SHA-256",
    },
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
    headers: {
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });

  if (!response.ok) {
    throw new Error(
      "No se pudo autenticar Firebase: " + (await response.text()),
    );
  }

  const payloadJson = await response.json();
  const accessToken = payloadJson?.access_token?.toString();
  if (!accessToken) {
    throw new Error("Firebase no devolvió access_token.");
  }

  return accessToken;
}

async function firebaseScopedAccessToken(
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
      "No se pudo autenticar Firebase Management: " +
        (await response.text()),
    );
  }
  const body = await response.json();
  const token = body?.access_token?.toString() ?? "";
  if (!token) throw new Error("Firebase Management no devolvió access_token.");
  return token;
}

async function resolveAndroidClientConfig(packageName: string) {
  const serviceAccountRaw =
    Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON") ?? "";
  if (!serviceAccountRaw) return null;

  const account = JSON.parse(serviceAccountRaw) as FirebaseServiceAccount;
  const accessToken = await firebaseScopedAccessToken(
    account,
    "https://www.googleapis.com/auth/firebase.readonly",
  );
  const listResponse = await fetch(
    "https://firebase.googleapis.com/v1beta1/projects/" +
      encodeURIComponent(account.project_id) +
      "/androidApps",
    { headers: { Authorization: "Bearer " + accessToken } },
  );
  if (!listResponse.ok) {
    console.error(
      "Firebase Android app list failed",
      listResponse.status,
      await listResponse.text(),
    );
    return null;
  }
  const list = await listResponse.json();
  const apps = Array.isArray(list?.apps) ? list.apps : [];
  const app = apps.find(
    (item: Record<string, unknown>) =>
      item?.packageName?.toString() === packageName,
  );
  if (!app?.appId) return null;

  const configResponse = await fetch(
    "https://firebase.googleapis.com/v1beta1/projects/-/androidApps/" +
      encodeURIComponent(app.appId.toString()) +
      "/config",
    { headers: { Authorization: "Bearer " + accessToken } },
  );
  if (!configResponse.ok) {
    console.error(
      "Firebase Android config failed",
      configResponse.status,
      await configResponse.text(),
    );
    return null;
  }
  const configEnvelope = await configResponse.json();
  const encoded = configEnvelope?.configFileContents?.toString() ?? "";
  if (!encoded) return null;
  const googleServices = JSON.parse(atob(encoded));
  const projectInfo = googleServices?.project_info ?? {};
  const clients = Array.isArray(googleServices?.client)
    ? googleServices.client
    : [];
  const client = clients.find(
    (item: Record<string, any>) =>
      item?.client_info?.android_client_info?.package_name === packageName,
  );
  const apiKeys = Array.isArray(client?.api_key) ? client.api_key : [];
  const apiKey = apiKeys[0]?.current_key?.toString() ?? "";
  const appId =
    client?.client_info?.mobilesdk_app_id?.toString() ?? "";
  const messagingSenderId =
    projectInfo?.project_number?.toString() ?? "";
  const projectId =
    projectInfo?.project_id?.toString() ?? account.project_id;
  const storageBucket =
    projectInfo?.storage_bucket?.toString() ?? "";
  if (!apiKey || !appId || !messagingSenderId || !projectId) return null;
  return { apiKey, appId, messagingSenderId, projectId, storageBucket };
}

type IosClientConfig = NonNullable<ReturnType<typeof iosClientConfigFromPlist>>;

async function resolveIosClientConfig(bundleId: string): Promise<IosClientConfig | null> {
  const serviceAccountRaw =
    Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON") ?? "";
  if (!serviceAccountRaw) return null;

  const account = JSON.parse(serviceAccountRaw) as FirebaseServiceAccount;
  const accessToken = await firebaseScopedAccessToken(
    account,
    "https://www.googleapis.com/auth/firebase.readonly",
  );
  return await fetchIosClientConfig(account.project_id, accessToken, bundleId);
}

// «Sin app iOS registrada» también se recuerda, pero poco tiempo.
let iosConfigCache: { value: IosClientConfig | null; until: number } | null = null;

async function iosClientConfig(bundleId: string): Promise<IosClientConfig | null> {
  const apiKey = Deno.env.get("FIREBASE_IOS_API_KEY") ?? "";
  const appId = Deno.env.get("FIREBASE_IOS_APP_ID") ?? "";
  const messagingSenderId = Deno.env.get("FIREBASE_MESSAGING_SENDER_ID") ?? "";
  let projectId = Deno.env.get("FIREBASE_PROJECT_ID") ?? "";
  if (!projectId) {
    try {
      projectId = JSON.parse(
        Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON") ?? "{}",
      )?.project_id?.toString() ?? "";
    } catch (_) {}
  }
  if (apiKey && appId && messagingSenderId && projectId) {
    const storageBucket = Deno.env.get("FIREBASE_STORAGE_BUCKET") ?? "";
    return { apiKey, appId, messagingSenderId, projectId, storageBucket };
  }
  if (iosConfigCache && iosConfigCache.until > Date.now()) return iosConfigCache.value;
  const value = await resolveIosClientConfig(bundleId);
  iosConfigCache = { value, until: Date.now() + (value ? 3600 : 300) * 1000 };
  return value;
}

async function getOrCreateConfig(): Promise<PushConfig> {
  const { data, error } = await supabase
    .from("push_server_config")
    .select("vapid_public_key,vapid_private_key,webhook_secret")
    .eq("id", true)
    .single();

  if (error) throw error;

  let config = data as PushConfig;
  if (!config.vapid_public_key || !config.vapid_private_key) {
    const keys = webpush.generateVAPIDKeys();

    const { data: updated, error: updateError } = await supabase
      .from("push_server_config")
      .update({
        vapid_public_key: keys.publicKey,
        vapid_private_key: keys.privateKey,
        updated_at: new Date().toISOString(),
      })
      .eq("id", true)
      .select("vapid_public_key,vapid_private_key,webhook_secret")
      .single();

    if (updateError) throw updateError;
    config = updated as PushConfig;
  }

  return config;
}

// Precio de la barra de oferta: CLP sin decimales con separador de miles; BOB con Bs.
function formatOfferPrice(amount: number, currency: string): string {
  if (!Number.isFinite(amount) || amount <= 0) return "Precio no disponible";
  if (currency === "CLP") {
    return "$ " + Math.round(amount).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ".");
  }
  const value = Number.isInteger(amount) ? String(amount) : amount.toFixed(2);
  return "Bs " + value;
}

// Textos de la tarjeta inferior de oferta (mismos formatos que la app).
function formatOfferKm(km: number): string {
  return km.toFixed(1).replace(".", ",") + " km";
}

function formatOfferPickupDistance(km: number): string {
  return km < 1 ? Math.round(km * 1000) + " m" : formatOfferKm(km);
}

// Mismo mapeo que _paymentLabel de la app del conductor.
function offerPaymentLabel(value: string): string {
  switch (value) {
    case "driver_qr": return "QR del conductor";
    case "pagorut": return "QR Bolivia";
    case "mercado_pago": return "Mercado Pago";
    case "santander": return "Banco Santander";
    case "mach": return "MACH";
    case "tenpo": return "Tenpo";
    case "card": return "Tarjeta";
    case "wallet": return "Billetera";
    default: return "Efectivo";
  }
}

function offerCategoryLabel(category: string, parcel: boolean): string {
  if (parcel) return "ENVÍOS";
  const value = category.trim();
  if (!value) return "TAXI";
  if (value === "motorcycle_comfort") return "MOTO PLUS";
  if (value === "motorcycle") return "MOTO EXPRESS";
  return value.toUpperCase();
}

// Mismo texto que la oferta dentro de la app (_rideCategoryLabel).
function offerServiceTag(category: string): string {
  const value = category.trim();
  if (value === "motorcycle_comfort") return "Moto Plus";
  if (value === "motorcycle") return "Moto Express";
  return value;
}

// Cupón o billetera: qué cobra el conductor y qué va a su billetera. Mismos textos
// que _driverCouponNote y _driverWalletNote de la app.
function offerMoneyNote(o: {
  fare: number;
  discount: number;
  free: boolean;
  method: string;
  wallet: number;
  currency: string;
}): string {
  if (!Number.isFinite(o.fare) || o.fare <= 0) return "";
  const money = (value: number) => value <= 0
    ? (o.currency === "CLP" ? "$ 0" : "Bs 0")
    : formatOfferPrice(value, o.currency);
  const lines: string[] = [];
  if (o.method === "wallet") {
    lines.push("No cobres: pagó con su billetera Express. " + money(o.fare) + " van a tu billetera.");
  } else if (o.wallet > 0 && (o.method === "cash" || o.method === "driver_qr")) {
    lines.push(
      "Cobra " + money(Math.max(0, o.fare - o.wallet)) +
        (o.method === "driver_qr" ? " por QR. " : " en efectivo. ") +
        money(o.wallet) + " de su billetera van a la tuya.",
    );
  }
  if (o.free) {
    lines.push("Viaje gratis con cupón: no cobres. " + money(o.fare) + " van a tu billetera.");
  } else if (o.discount > 0) {
    lines.push(
      "Cobras " + money(o.fare) + " y " + money(o.discount) +
        " del cupón van a tu billetera. Total " + money(o.fare + o.discount) + ".",
    );
  }
  return lines.join("\n");
}

// Envío pedido por un local: cuánto adelanta el conductor o quién le paga. Mismo texto que
// merchantCourierOfferText de la app.
function offerShopNote(o: {
  shop: boolean;
  type: string;
  fare: number;
  order: number;
  currency: string;
  shipment?: Record<string, unknown> | null;
}): string {
  if (!o.shop || !Number.isFinite(o.fare) || o.fare <= 0) return "";
  if (o.shipment) {
    // Envío de empresa: quién paga el envío (fare) y el valor del paquete, si hay.
    const value = Number(o.shipment.package_value ?? 0) || 0;
    const recipient = o.shipment.payer === "recipient";
    const money = (n: number) => formatOfferPrice(n, o.currency);
    const total = money(value + (recipient ? o.fare : 0));
    if (!recipient) {
      return value <= 0
        ? "La empresa te paga " + money(o.fare) + " al recoger. No cobres al destinatario."
        : "Al recoger la empresa te paga " + money(o.fare) + " y tú le pagas " +
          money(value) + " del paquete. Al entregar cobras " + total + ".";
    }
    return value <= 0
      ? "No hay pagos al recoger. Al entregar cobras " + total + " al destinatario."
      : "Adelantas " + money(value) + " del paquete a la empresa al recoger. " +
        "Al entregar cobras " + total + ".";
  }
  if (o.type !== "collect") {
    return "El local te paga " + formatOfferPrice(o.fare, o.currency) +
      " al recoger. No cobres al cliente.";
  }
  if (!Number.isFinite(o.order) || o.order <= 0) return "";
  return "Adelantas " + formatOfferPrice(o.order, o.currency) +
    " al local al recoger. Al entregar cobras " +
    formatOfferPrice(o.order + o.fare, o.currency) + ".";
}

// Distancia en línea recta (km) entre dos puntos.
function haversineKm(lat1: number, lng1: number, lat2: number, lng2: number): number {
  const rad = (v: number) => (v * Math.PI) / 180;
  const a = Math.sin(rad(lat2 - lat1) / 2) ** 2 +
    Math.cos(rad(lat1)) * Math.cos(rad(lat2)) * Math.sin(rad(lng2 - lng1) / 2) ** 2;
  return 6371 * 2 * Math.asin(Math.min(1, Math.sqrt(a)));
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

function corsHeaders() {
  return {
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Headers":
      "authorization, x-client-info, apikey, content-type, x-express-push-secret",
    "Access-Control-Allow-Methods": "GET,POST,OPTIONS",
  };
}

const readPushConfig = sharePending(getOrCreateConfig);

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders() });
  }

  try {
    if (req.method === "GET") {
      const url = new URL(req.url);
      if (url.searchParams.get("client_config") === "ios") {
        let resolved: IosClientConfig | null = null;
        if (url.searchParams.get("package") === "com.express.usuario1") {
          try {
            resolved = await iosClientConfig("com.express.usuario1");
          } catch (error) {
            console.error("Firebase iOS client config resolve failed", error);
          }
        }
        return new Response(
          JSON.stringify({
            found: resolved != null,
            ...(resolved ?? {}),
          }),
          {
            status: 200,
            headers: {
              ...corsHeaders(),
              "Content-Type": "application/json",
              // «No encontrada» no se guarda: cambia al registrar la app.
              "Cache-Control": resolved ? "public, max-age=3600" : "no-store",
            },
          },
        );
      }
      if (url.searchParams.get("client_config") === "android") {
        const packageName = url.searchParams.get("package") ?? "";
        // Exactly one Android app. Internal QA/Production is account-scoped,
        // not a different Firebase package or an environment-specific bundle.
        const expectedPackage = "com.express.usuario1";

        const apiKey =
          Deno.env.get("FIREBASE_ANDROID_API_KEY") ??
          Deno.env.get("FIREBASE_API_KEY") ??
          "";
        const appId =
          Deno.env.get("FIREBASE_ANDROID_APP_ID") ??
          Deno.env.get("FIREBASE_APP_ID") ??
          "";
        const messagingSenderId =
          Deno.env.get("FIREBASE_MESSAGING_SENDER_ID") ??
          "";
        let projectId = Deno.env.get("FIREBASE_PROJECT_ID") ?? "";
        const storageBucket = Deno.env.get("FIREBASE_STORAGE_BUCKET") ?? "";

        if (!projectId) {
          try {
            const accountRaw = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON") ?? "";
            if (accountRaw) {
              projectId = JSON.parse(accountRaw)?.project_id?.toString() ?? "";
            }
          } catch (_) {}
        }

        const packageAccepted = packageName === expectedPackage;
        const environmentConfigMatchesPackage = packageAccepted;

        let resolved = packageAccepted &&
            environmentConfigMatchesPackage &&
            apiKey.length > 0 &&
            appId.length > 0 &&
            messagingSenderId.length > 0 &&
            projectId.length > 0
          ? { apiKey, appId, messagingSenderId, projectId, storageBucket }
          : null;

        if (!resolved && packageAccepted && packageName) {
          try {
            resolved = await resolveAndroidClientConfig(packageName);
          } catch (error) {
            console.error("Firebase client config resolve failed", error);
          }
        }

        return new Response(
          JSON.stringify({
            found: resolved != null,
            apiKey: resolved?.apiKey,
            appId: resolved?.appId,
            messagingSenderId: resolved?.messagingSenderId,
            projectId: resolved?.projectId,
            storageBucket: resolved?.storageBucket || undefined,
          }),
          {
            status: 200,
            headers: {
              ...corsHeaders(),
              "Content-Type": "application/json",
              "Cache-Control": "public, max-age=3600",
            },
          },
        );
      }

      const config = await readPushConfig();
      return new Response(
        JSON.stringify({ publicKey: config.vapid_public_key }),
        {
          status: 200,
          headers: {
            ...corsHeaders(),
            "Content-Type": "application/json",
            "Cache-Control": "public, max-age=3600",
          },
        },
      );
    }

    if (req.method !== "POST") {
      return new Response("Method not allowed", {
        status: 405,
        headers: corsHeaders(),
      });
    }

    const suppliedSecret =
      req.headers.get("x-express-push-secret") ?? "";
    const config = suppliedSecret ? await readPushConfig() : null;
    if (!suppliedSecret || !config || !timingSafeEqual(suppliedSecret, config.webhook_secret ?? "")) {
      return new Response("Unauthorized", {
        status: 401,
        headers: corsHeaders(),
      });
    }

    const payload = await req.json();
    const userId = payload?.user_id?.toString();
    const title = payload?.title?.toString() ?? "Express";
    const body = payload?.body?.toString() ?? "";
    const type = payload?.type?.toString() ?? "general";
    const notificationId =
      payload?.notification_id?.toString() ?? null;
    const metadataRaw = payload?.metadata;
    const metadata: Record<string, unknown> =
      metadataRaw &&
          typeof metadataRaw === "object" &&
          !Array.isArray(metadataRaw)
        ? metadataRaw as Record<string, unknown>
        : {};
    const dataMetadata: Record<string, string> = {};
    for (
      const key of [
        "ride_request_id",
        "delivery_request_id",
        "offer_id",
        "trip_id",
        "zone_id",
        "mode",
        "deep_link",
        "channel",
        "pickup_address",
        "destination_address",
        "offer_timeout_seconds",
        "timeout_seconds",
      ]
    ) {
      const value = metadata[key];
      if (value !== undefined && value !== null && String(value).length > 0) {
        dataMetadata[key] = String(value);
      }
    }

    const campaignId =
      metadata["campaign_id"] !== undefined &&
          metadata["campaign_id"] !== null &&
          String(metadata["campaign_id"]).length > 0
        ? String(metadata["campaign_id"])
        : null;

    async function logDeliveryEvent(
      channel: string,
      event: string,
      providerStatus: string,
      details: Record<string, unknown> = {},
    ) {
      if (!notificationId) return;
      try {
        const { error } = await supabase
          .from("notification_delivery_events")
          .insert({
            notification_id: notificationId,
            campaign_id: campaignId,
            user_id: userId,
            channel,
            event,
            provider_status: providerStatus,
            details,
          });
        if (error) {
          console.error("Push analytics insert failed", error);
        }
      } catch (error) {
        // Analytics are best-effort: never fail an actual push because
        // telemetry could not be stored.
        console.error("Push analytics logging failed", error);
      }
    }

    if (!userId) {
      return new Response(
        JSON.stringify({ ok: false, error: "Missing user_id" }),
        {
          status: 400,
          headers: {
            ...corsHeaders(),
            "Content-Type": "application/json",
          },
        },
      );
    }

    const urgentTypes = new Set([
      "ride_request",
      "delivery_request",
      "ride_offer",
      "ride_offer_sent",
      "ride_assigned",
      "ride_offer_declined",
      "ride_cancelled",
      "trip_cancelled",
      "trip_status",
      "delivery_assigned",
      "delivery_cancelled",
      "passenger_on_way",
      "service_message",
      "emergency",
    ]);
    const urgent = urgentTypes.has(type);
    const delay = campaignDelayMs(type, campaignId, urgent);
    if (delay > 0) await new Promise((resolve) => setTimeout(resolve, delay));
    const runtimeChannel =
      String(metadata["channel"] ?? "production").toLowerCase() === "preview"
        ? "preview"
        : "production";

    // Seguimiento fijo del viaje: solo Android con build >= 203 (notificación
    // nativa que se actualiza sola). Web y builds viejos no reciben nada.
    const isTripTracking = type === "trip_tracking";
    const tripTrackingMinBuild = 203;
    // Avisos de estado del viaje que la notificación fija ya muestra al pasajero.
    const passengerTripTypes = new Set(["ride_assigned", "trip_status", "trip_completed"]);
    // Pedido de restaurante o súper en la tarjeta flotante: desde la build 206. Las
    // anteriores ignoran ese mensaje de solo datos, así que siguen con el aviso normal.
    const isMarketOffer = type === "delivery_request" &&
      String(metadata["delivery_request_id"] ?? "").length > 0;
    const marketCardMinBuild = 206;
    const needsAppBuild = isTripTracking || isMarketOffer || passengerTripTypes.has(type);
    const nativeTokenQuery = needsAppBuild
      ? supabase
        .from("native_push_tokens")
        .select("id,token,platform,channel,floating_offer_enabled,permission_checked_at,app_build")
        .eq("user_id", userId)
        .eq("channel", runtimeChannel)
        .eq("active", true)
      : supabase
        .from("native_push_tokens")
        .select("id,token,platform,channel,floating_offer_enabled,permission_checked_at")
        .eq("user_id", userId)
        .eq("channel", runtimeChannel)
        .eq("active", true);

    const [
      { data: subscriptionRows, error: subscriptionError },
      { data: nativeTokenRows, error: nativeTokenError },
    ] = await Promise.all([
      isTripTracking
        ? Promise.resolve({ data: [], error: null })
        : supabase
          .from("push_subscriptions")
          .select("id,endpoint,p256dh,auth")
          .eq("user_id", userId)
          .eq("active", true),
      nativeTokenQuery,
    ]);

    if (subscriptionError) throw subscriptionError;
    if (nativeTokenError) throw nativeTokenError;
    const subscriptions = subscriptionRows as
      | { id: string; endpoint: string; p256dh: string; auth: string }[]
      | null;
    const nativeTokens = (
      (nativeTokenRows ?? []) as unknown as Array<
        Record<string, unknown> & {
          id: string;
          token: string;
          platform: string;
          floating_offer_enabled?: boolean | null;
          permission_checked_at?: string | null;
          app_build?: number | null;
        }
      >
    ).filter((device) =>
      !isTripTracking || device.platform === "ios" ||
      Number(device.app_build ?? 0) >= tripTrackingMinBuild
    );

    // ¿Este aviso de estado es para el pasajero de un viaje activo (o recién
    // terminado)? Entonces la notificación fija ya lo cubre en builds >= 203.
    let coveredByTracking = false;
    if (
      passengerTripTypes.has(type) &&
      nativeTokens.some((d) => Number(d.app_build ?? 0) >= tripTrackingMinBuild)
    ) {
      const recent = new Date(Date.now() - 10 * 60 * 1000).toISOString();
      const { data: passengerTrip } = await supabase
        .from("trips")
        .select("id")
        .eq("passenger_id", userId)
        .or(
          "status.in.(driver_assigned,driver_arriving,driver_waiting,in_progress)," +
            "completed_at.gte." + recent,
        )
        .limit(1)
        .maybeSingle();
      coveredByTracking = Boolean(passengerTrip);
    }

    // Campos de la notificación fija del viaje (FCM solo datos, sin bloque notification).
    const tripTrackingFields = (): Record<string, string> => {
      const out: Record<string, string> = { type: "trip_tracking" };
      for (
        const key of [
          "trip_id", "phase", "title", "text", "subtext", "progress",
          "eta_minutes", "plate", "vehicle", "driver_name", "driver_rating",
          "fare_label", "destination", "waiting_since_millis", "alert",
          "service", "channel",
        ]
      ) {
        const value = metadata[key];
        out[key] = value === undefined || value === null ? "" : String(value);
      }
      return out;
    };

    let webDelivered = 0;
    let webInvalid = 0;

    // La suscripción web pertenece al usuario y cada cuenta está fijada a un
    // solo entorno (account_runtime_bindings). La notificación ya lleva el canal
    // de esa cuenta, así que una cuenta Preview solo recibe avisos Preview.
    if (subscriptions?.length) {
      webpush.setVapidDetails(
        "mailto:soporte@expressdelivery.pro",
        config.vapid_public_key!,
        config.vapid_private_key!,
      );

      const message = JSON.stringify({
        title,
        body,
        type,
        notification_id: notificationId,
        metadata,
        url: "/Expressdelivery/",
        urgent,
      });

      for (const subscription of subscriptions) {
        try {
          await webpush.sendNotification(
            {
              endpoint: subscription.endpoint,
              keys: {
                p256dh: subscription.p256dh,
                auth: subscription.auth,
              },
            },
            message,
            {
              TTL: urgent ? 120 : 900,
              urgency: urgent ? "high" : "normal",
            },
          );
          webDelivered++;
          await logDeliveryEvent(
            "web",
            "provider_accepted",
            "accepted",
            { subscription_id: subscription.id },
          );
        } catch (error) {
          const statusCode =
            typeof error === "object" &&
            error !== null &&
            "statusCode" in error
              ? Number(
                  (error as { statusCode?: number }).statusCode ?? 0,
                )
              : 0;

          if (statusCode === 404 || statusCode === 410) {
            webInvalid++;
            await logDeliveryEvent(
              "web",
              "provider_invalid",
              statusCode.toString(),
              { subscription_id: subscription.id },
            );
            await supabase
              .from("push_subscriptions")
              .update({
                active: false,
                updated_at: new Date().toISOString(),
              })
              .eq("id", subscription.id);
          } else {
            await logDeliveryEvent(
              "web",
              "provider_error",
              statusCode > 0 ? statusCode.toString() : "error",
              { subscription_id: subscription.id },
            );
            console.error("Web Push delivery failed", error);
          }
        }
      }
    }

    let nativeDelivered = 0;
    let nativeInvalid = 0;
    let nativeConfigured = false;

    // Si este token reporta permiso + preferencia del overlay y la comprobación
    // sigue fresca, mandar solo datos: Android dibuja la barra nativa y no genera
    // la notificación FCM automática que duplica la oferta. Es por dispositivo,
    // igual para Preview y Production. Estado desconocido, apagado o viejo = push.
    // Requiere push_token_overlay_state_20261018 (floating_offer_enabled,
    // permission_checked_at y set_push_token_overlay_state).
    // 7 días: con la app abierta en segundo plano todo el turno, la comprobación
    // de 24 h vencía y el conductor recibía el push normal ENCIMA de la barra.
    // Si Android ya no deja dibujar, la app muestra el aviso normal de respaldo.
    const overlayCheckMaxAgeMs = 7 * 24 * 3600 * 1000;
    const hasFreshOverlayCheck = (value?: string | null) => {
      const checkedAt = value ? Date.parse(value) : Number.NaN;
      const ageMs = Date.now() - checkedAt;
      return Number.isFinite(checkedAt) && ageMs >= 0 && ageMs <= overlayCheckMaxAgeMs;
    };
    const overlayEligible = (device: {
      floating_offer_enabled?: boolean | null;
      permission_checked_at?: string | null;
      app_build?: number | null;
    }) =>
      (type === "ride_request" ||
        (isMarketOffer && Number(device.app_build ?? 0) >= marketCardMinBuild)) &&
      device.floating_offer_enabled === true &&
      hasFreshOverlayCheck(device.permission_checked_at);

    let offerDataFields: Record<string, string> | null = null;
    async function buildOfferFields(): Promise<Record<string, string>> {
      if (offerDataFields) return offerDataFields;
      const rideRequestId = String(metadata["ride_request_id"] ?? "");
      const { data: rideRow } = await supabase
        .from("ride_requests")
        .select("proposed_fare,currency,pickup_address,destination_address,expires_at,service_mode,dispatch_style,pricing_mode")
        .eq("id", rideRequestId)
        .maybeSingle();
      const ride = rideRow as Record<string, unknown> | null;
      const fare = Number(ride?.proposed_fare ?? 0);
      // Sin precio del pasajero: lo pone el conductor en su oferta.
      const ownPrice = ride?.pricing_mode === "driver_offer" && ride?.proposed_fare == null;
      // Sin destino ni precio: los acuerdan pasajero y conductor.
      const agreed = ride?.pricing_mode === "agreed";
      const currency = String(ride?.currency ?? "BOB").toUpperCase();
      let expiresAt = ride?.expires_at ? Date.parse(String(ride.expires_at)) : 0;
      // Precio fijo uno a uno: la barra cuenta el turno de este conductor, igual
      // que la oferta dentro de la app, no la vigencia total de la solicitud.
      if (String(ride?.dispatch_style ?? "") === "sequential") {
        const { data: attempt } = await supabase
          .from("ride_dispatch_attempts")
          .select("expires_at")
          .eq("ride_request_id", rideRequestId)
          .eq("driver_id", userId)
          .eq("status", "pending")
          .maybeSingle();
        const turn = attempt?.expires_at ? Date.parse(String(attempt.expires_at)) : 0;
        if (turn > 0 && (expiresAt <= 0 || turn < expiresAt)) expiresAt = turn;
      }
      const routeAddress = (value: unknown) => {
        const label = String(value ?? "").trim();
        const normalized = label.toLocaleLowerCase("es");
        if (!label || ["origen", "destino", "punto seleccionado", "ubicación seleccionada", "ubicacion seleccionada", "origen no disponible", "destino no disponible", "mi ubicación", "mi ubicacion", "mi ubicación actual", "mi ubicacion actual", "ubicación actual", "ubicacion actual"].includes(normalized) || normalized.startsWith("ubicación seleccionada ·") || normalized.startsWith("ubicacion seleccionada ·") || normalized.startsWith("punto seleccionado ·")) {
          return "";
        }
        return label;
      };
      const pickupAddress = routeAddress(ride?.pickup_address);
      const destinationAddress = agreed ? "Sin destino" : routeAddress(ride?.destination_address);
      // Datos de la tarjeta inferior. Todo es opcional y de mejor esfuerzo: si una
      // consulta falla, la tarjeta se muestra con «—» y solo abre la oferta.
      const cardFields: Record<string, string> = {};
      try {
        const { data: extraRow } = await supabase
          .from("ride_requests")
          .select("route_distance_km,payment_method,pricing_mode,benefit_discount_amount,benefit_user_coupon_id,benefit_coupon_program_id,wallet_apply_amount,zone_id,category,channel,pickup_latitude,pickup_longitude,passenger_id,merchant_courier,merchant_service_type,merchant_order_amount,merchant_shipment")
          .eq("id", rideRequestId)
          .maybeSingle();
        const extra = extraRow as Record<string, unknown> | null;
        // Consultas independientes en paralelo para no retrasar la oferta.
        const passengerIdForCard = String(extra?.passenger_id ?? "");
        const [hereResult, passengerResult, scoresResult, identityResult, identityOn, shopResult] = await Promise.all([
          supabase
            .from("driver_profiles")
            .select("latitude,longitude,location_updated_at")
            .eq("id", userId)
            .maybeSingle(),
          passengerIdForCard
            ? supabase.from("users").select("full_name").eq("id", passengerIdForCard).maybeSingle()
            : Promise.resolve({ data: null }),
          passengerIdForCard
            ? supabase
              .from("ratings")
              .select("score")
              .eq("to_user_id", passengerIdForCard)
              .eq("rated_role", "passenger")
              .limit(500)
            : Promise.resolve({ data: [] }),
          // Marca azul y local que pide el envío: misma regla que
          // available_ride_requests_for_driver_v4.
          passengerIdForCard
            ? supabase
              .from("passenger_identity")
              .select("status,expiry_date")
              .eq("user_id", passengerIdForCard)
              .maybeSingle()
            : Promise.resolve({ data: null }),
          supabase.rpc("passenger_identity_enabled_v1"),
          supabase
            .from("marketplace_courier_requests")
            .select("merchant_id")
            .eq("ride_request_id", rideRequestId)
            .limit(1)
            .maybeSingle(),
        ]);
        const shopId = String((shopResult.data as { merchant_id?: unknown } | null)?.merchant_id ?? "");
        const { data: shop } = shopId
          ? await supabase.from("marketplace_merchants").select("name,image_url").eq("id", shopId).maybeSingle()
          : { data: null };
        if (extra) {
          const parcel = String(ride?.service_mode ?? "taxi") === "parcel";
          if (parcel) {
            cardFields.person_name = "Envíos";
            cardFields.person_sub = "Llevar un paquete";
          } else {
            const tag = offerServiceTag(String(extra.category ?? ""));
            if (tag) cardFields.service_tag = tag;
          }
          const sequential = String(ride?.dispatch_style ?? "") === "sequential";
          const tripKm = Number(extra.route_distance_km);
          if (Number.isFinite(tripKm) && tripKm > 0) {
            cardFields.trip_label = formatOfferKm(tripKm);
          }
          const payment = String(extra.payment_method ?? "").trim();
          if (payment && !agreed) cardFields.payment_label = offerPaymentLabel(payment);

          // Distancia a recoger: última ubicación del conductor (driver_profiles), si es reciente.
          const pickupLat = Number(extra.pickup_latitude);
          const pickupLng = Number(extra.pickup_longitude);
          if (Number.isFinite(pickupLat) && Number.isFinite(pickupLng) &&
              extra.pickup_latitude != null && extra.pickup_longitude != null) {
            const here = hereResult.data as Record<string, unknown> | null;
            const updatedAt = here?.location_updated_at ? Date.parse(String(here.location_updated_at)) : 0;
            const lat = Number(here?.latitude);
            const lng = Number(here?.longitude);
            if (here && here.latitude != null && here.longitude != null &&
                Number.isFinite(lat) && Number.isFinite(lng) &&
                updatedAt > 0 && Date.now() - updatedAt <= 10 * 60 * 1000) {
              cardFields.pickup_distance_label = formatOfferPickupDistance(
                haversineKm(lat, lng, pickupLat, pickupLng),
              );
            }
          }

          // Chip: categoría (o PRECIO FIJO) · ★ calificación · NOMBRE del pasajero.
          const chip: string[] = [
            sequential
              ? "PRECIO FIJO"
              : offerCategoryLabel(String(extra.category ?? ""), parcel),
          ];
          const passengerId = String(extra.passenger_id ?? "");
          if (passengerId) {
            const passenger = passengerResult.data as { full_name?: unknown } | null;
            const scores = scoresResult.data as Array<{ score: unknown }> | null;
            const values = (scores ?? [])
              .map((row: { score: unknown }) => Number(row.score))
              .filter((value: number) => Number.isFinite(value));
            if (values.length > 0) {
              const average = values.reduce((a: number, b: number) => a + b, 0) / values.length;
              chip.push("★ " + average.toFixed(1).replace(".", ","));
            }
            const firstName = String(passenger?.full_name ?? "").trim().split(/\s+/)[0] ?? "";
            if (firstName) chip.push(firstName.toLocaleUpperCase("es"));
            cardFields.person_name = firstName || "Pasajero";
            cardFields.person_sub = values.length > 0
              ? "★ " +
                (values.reduce((a: number, b: number) => a + b, 0) / values.length).toFixed(1) +
                " (" + values.length + ")"
              : "Sin calificaciones aún";
            const identity = identityResult.data as
              | { status?: unknown; expiry_date?: unknown }
              | null;
            const expiry = String(identity?.expiry_date ?? "");
            if (
              !shop && identityOn.data === true && identity?.status === "approved" &&
              (!expiry || expiry >= new Date().toISOString().slice(0, 10))
            ) cardFields.person_verified = "1";
          }
          // Envío pedido por un local: se ve el local, no la persona que lo pidió.
          const shopName = String((shop as { name?: unknown } | null)?.name ?? "").trim();
          if (shopName) {
            cardFields.person_name = shopName;
            cardFields.person_sub = "Llevar un paquete";
            cardFields.merchant_logo_url = String((shop as { image_url?: unknown }).image_url ?? "").trim();
          }
          cardFields.passenger_chip = chip.join(" · ");
          cardFields.dispatch_style = sequential ? "sequential" : "bidding";

          // Contraoferta: mismas reglas que la ventana de la app.
          const discount = Number(extra.benefit_discount_amount ?? 0) || 0;
          const pricingFixed = String(extra.pricing_mode ?? "") === "fixed";
          const fixedCoupon = pricingFixed && discount > 0;
          const couponFree = pricingFixed && discount <= 0 && fare > 0 &&
            (extra.benefit_user_coupon_id != null || extra.benefit_coupon_program_id != null);
          const priceOk = Number.isFinite(fare) && fare > 0;
          cardFields.price_caption = agreed
            ? "Precio:"
            : ownPrice
            ? "Solicitud"
            : fixedCoupon
            ? "Paga el pasajero"
            : couponFree
            ? "Express te paga"
            : parcel
            ? "Tarifa del envío"
            : sequential
            ? "Precio fijo"
            : "Ofrece";
          const note = [
            offerMoneyNote({
              fare,
              discount: fixedCoupon ? discount : 0,
              free: couponFree,
              method: payment,
              wallet: Number(extra.wallet_apply_amount ?? 0) || 0,
              currency,
            }),
            offerShopNote({
              shop: extra.merchant_courier === true,
              type: String(extra.merchant_service_type ?? ""),
              fare,
              order: Number(extra.merchant_order_amount ?? 0),
              currency,
              shipment: extra.merchant_shipment as Record<string, unknown> | null,
            }),
          ].filter(Boolean).join("\n");
          if (note) cardFields.note = note;
          let counterLabels: string[] = [];
          if (priceOk && !sequential && !fixedCoupon && !couponFree) {
            let steps: number[] = currency === "CLP" ? [250, 500, 750] : [1, 2, 3];
            let zoneId = extra.zone_id != null ? String(extra.zone_id) : null;
            if (!zoneId && Number.isFinite(pickupLat) && Number.isFinite(pickupLng)) {
              const { data: zone } = await supabase.rpc("service_zone_id_for_point", {
                p_lat: pickupLat,
                p_lng: pickupLng,
              });
              zoneId = zone ? String(zone) : null;
            }
            const { data: rpcSteps } = await supabase.rpc("driver_quick_offer_steps", {
              p_zone_id: zoneId,
              p_service_key: extra.category ?? null,
              p_channel: extra.channel ?? null,
              p_currency: currency,
            });
            if (Array.isArray(rpcSteps) && rpcSteps.length === 3) {
              const parsed = rpcSteps.map((value: unknown) => Number(value));
              if (parsed.every((value: number) => Number.isFinite(value) && value > 0)) {
                steps = parsed;
              }
            }
            counterLabels = steps.map((step) => "+ " + formatOfferPrice(step, currency));
            cardFields.counter_totals = steps
              .map((step) => formatOfferPrice(fare + step, currency)).join("|");
          }
          if (counterLabels.length === 3) cardFields.counter_labels = counterLabels.join("|");
          if (priceOk) {
            cardFields.fare_amount = String(ride?.proposed_fare);
            cardFields.accept_label = "ACEPTAR · " + formatOfferPrice(fare, currency);
            cardFields.accept_text = "Aceptar · " + formatOfferPrice(fare, currency);
            cardFields.card_actions = "full";
          }
        }
      } catch (_error) {
        // La tarjeta sigue funcionando solo con los datos básicos y abre la oferta.
      }
      offerDataFields = {
        ...cardFields,
        presentation: "overlay",
        offer_id: rideRequestId,
        service:
          String(ride?.service_mode ?? "taxi") === "parcel" ? "delivery" : "taxi",
        price_label: ownPrice ? "Pon tu precio"
          : agreed ? "lo acuerdan ustedes"
          : formatOfferPrice(fare, currency),
        route_label: [pickupAddress, destinationAddress].filter(Boolean).join(" → ")
          .slice(0, 160) || "Toca para ver los detalles",
        pickup_address: pickupAddress,
        destination_address: destinationAddress,
        expires_at_millis: String(expiresAt),
        display_seconds: "30",
      };
      return offerDataFields;
    }

    // Tarjeta de un pedido de restaurante o súper: precio fijo, se acepta o se rechaza.
    // null si el turno ya no es de este repartidor: entonces sale el aviso normal.
    let marketFields: Record<string, string> | null | undefined;
    async function buildMarketFields(): Promise<Record<string, string> | null> {
      if (marketFields !== undefined) return marketFields;
      marketFields = null;
      try {
        const deliveryId = String(metadata["delivery_request_id"] ?? "");
        const [deliveryResult, attemptResult, hereResult] = await Promise.all([
          supabase
            .from("delivery_requests")
            .select("proposed_fare,currency,pickup_address,dropoff_address,pickup_latitude,pickup_longitude,route_distance_km,payment_method,status,marketplace_order_id,dispatch_style")
            .eq("id", deliveryId)
            .maybeSingle(),
          supabase
            .from("delivery_dispatch_attempts")
            .select("expires_at")
            .eq("delivery_request_id", deliveryId)
            .eq("driver_id", userId)
            .eq("status", "pending")
            .maybeSingle(),
          supabase
            .from("driver_profiles")
            .select("latitude,longitude,location_updated_at")
            .eq("id", userId)
            .maybeSingle(),
        ]);
        const row = deliveryResult.data as Record<string, unknown> | null;
        const attempt = attemptResult.data as { expires_at?: unknown } | null;
        const expiresAt = attempt?.expires_at ? Date.parse(String(attempt.expires_at)) : 0;
        const fare = Number(row?.proposed_fare ?? 0);
        if (
          !row || row.status !== "searching" || !row.marketplace_order_id ||
          !(expiresAt > Date.now()) || !(fare > 0)
        ) return marketFields;

        const { data: order } = await supabase
          .from("marketplace_orders")
          .select("merchant_id")
          .eq("id", String(row.marketplace_order_id))
          .maybeSingle();
        const { data: shop } = order?.merchant_id
          ? await supabase
            .from("marketplace_merchants")
            .select("name,category_key,image_url")
            .eq("id", String(order.merchant_id))
            .maybeSingle()
          : { data: null };

        const currency = String(row.currency ?? "BOB").toUpperCase();
        const pickup = String(row.pickup_address ?? "").trim();
        const dropoff = String(row.dropoff_address ?? "").trim();
        const price = formatOfferPrice(fare, currency);
        const out: Record<string, string> = {
          presentation: "overlay",
          offer_id: deliveryId,
          service: "market",
          dispatch_style: "sequential",
          person_sub: "Recoger pedido",
          price_caption: "Tarifa del pedido",
          service_tag: shop?.category_key === "markets" ? "Supermercado" : "Restaurante",
          price_label: price,
          fare_amount: String(row.proposed_fare),
          accept_text: "Aceptar · " + price,
          card_actions: "full",
          route_label: [pickup, dropoff].filter(Boolean).join(" → ").slice(0, 160),
          pickup_address: pickup,
          destination_address: dropoff,
          expires_at_millis: String(expiresAt),
          display_seconds: "30",
        };
        const shopName = String(shop?.name ?? "").trim();
        if (shopName) out.person_name = shopName;
        // Vacío: el local no tiene logo y la tarjeta muestra sus iniciales.
        out.merchant_logo_url = String(shop?.image_url ?? "").trim();
        const km = Number(row.route_distance_km);
        if (Number.isFinite(km) && km > 0) out.trip_label = formatOfferKm(km);
        const method = String(row.payment_method ?? "").trim();
        if (method) out.payment_label = offerPaymentLabel(method);
        const here = hereResult.data as Record<string, unknown> | null;
        const seenAt = here?.location_updated_at
          ? Date.parse(String(here.location_updated_at))
          : 0;
        if (
          here?.latitude != null && here.longitude != null &&
          row.pickup_latitude != null && row.pickup_longitude != null &&
          Date.now() - seenAt <= 10 * 60 * 1000
        ) {
          out.pickup_distance_label = formatOfferPickupDistance(haversineKm(
            Number(here.latitude),
            Number(here.longitude),
            Number(row.pickup_latitude),
            Number(row.pickup_longitude),
          ));
        }
        marketFields = out;
      } catch (error) {
        console.error("Market offer card failed", error);
      }
      return marketFields;
    }

    const serviceAccountRaw =
      Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON") ?? "";

    if (nativeTokens?.length && serviceAccountRaw) {
      nativeConfigured = true;
      const serviceAccount =
        JSON.parse(serviceAccountRaw) as FirebaseServiceAccount;
      const accessToken = await firebaseAccessToken(serviceAccount);
      const projectId = serviceAccount.project_id;

      // iPhone no tiene la notificación fija del viaje: el aviso de estado llega
      // siempre, y el del seguimiento solo si no hubo uno de estado. Los dos se
      // piden en la misma operación, así que la fila ya está guardada.
      let statusNotice: Promise<boolean> | undefined;
      const statusNoticeSent = () =>
        statusNotice ??= (async () => {
          const { data } = await supabase
            .from("notifications")
            .select("id")
            .eq("user_id", userId)
            .in("type", [...passengerTripTypes, "trip_cancelled", "ride_cancelled"])
            .gte("created_at", new Date(Date.now() - 30 * 1000).toISOString())
            .limit(1);
          return (data?.length ?? 0) > 0;
        })();

      // iPhone: siempre aviso visible (nunca el de solo datos de la tarjeta).
      const sendIos = async (device: { id: string; token: string }) => {
        let iosTitle = title;
        let iosBody = body;
        let data: Record<string, string> = {
          type,
          title,
          body,
          notification_id: notificationId ?? "",
          url: "/Expressdelivery/",
          ...dataMetadata,
        };
        let ttlSeconds = urgent ? 120 : 900;
        let iosUrgent = urgent;
        if (isTripTracking) {
          const tripFields = tripTrackingFields();
          if (tripFields.alert !== "1" || await statusNoticeSent()) return;
          data = tripFields;
          iosTitle = tripFields.title || title;
          iosBody = tripFields.text || body;
          ttlSeconds = 60;
          iosUrgent = true;
        } else if (
          (type === "ride_request" && metadata["ride_request_id"]) || isMarketOffer
        ) {
          try {
            const fields = isMarketOffer
              ? await buildMarketFields() ?? {}
              : await buildOfferFields();
            iosBody = iosOfferBody(body, fields);
          } catch (error) {
            // Sin precio ni recogida, pero el aviso sale igual.
            console.error("iOS offer body failed", error);
          }
        }

        const response = await fetch(
          "https://fcm.googleapis.com/v1/projects/" +
            encodeURIComponent(projectId) +
            "/messages:send",
          {
            method: "POST",
            headers: {
              Authorization: "Bearer " + accessToken,
              "Content-Type": "application/json",
            },
            body: JSON.stringify({
              message: {
                token: device.token,
                notification: { title: iosTitle, body: iosBody },
                data,
                apns: apnsBlock({
                  urgent: iosUrgent,
                  ttlSeconds,
                  threadId: String(
                    metadata["trip_id"] ?? metadata["ride_request_id"] ??
                      metadata["delivery_request_id"] ?? "",
                  ),
                }),
              },
            }),
          },
        );
        if (response.ok) {
          nativeDelivered++;
          await logDeliveryEvent(
            "ios",
            "provider_accepted",
            response.status.toString(),
            { token_id: device.id },
          );
          return;
        }
        const detail = await response.text();
        const invalid = response.status === 404 ||
          detail.includes("UNREGISTERED") ||
          detail.includes("registration-token-not-registered");
        await logDeliveryEvent(
          "ios",
          invalid ? "provider_invalid" : "provider_error",
          response.status.toString(),
          { token_id: device.id },
        );
        if (invalid) {
          nativeInvalid++;
          await supabase
            .from("native_push_tokens")
            .update({ active: false, updated_at: new Date().toISOString() })
            .eq("id", device.id);
        } else {
          console.error("FCM iOS delivery failed", response.status, detail);
        }
      };

      for (const device of nativeTokens) {
        if (device.platform === "ios") {
          await sendIos(device);
          continue;
        }
        if (device.platform !== "android") continue;

        // Con la notificación fija (build >= 203) el aviso suelto de estado al
        // pasajero sería un duplicado: se omite solo en ese teléfono.
        if (
          coveredByTracking &&
          Number(device.app_build ?? 0) >= tripTrackingMinBuild
        ) {
          continue;
        }

        if (isTripTracking) {
          const tripFields = tripTrackingFields();
          const alert = tripFields.alert === "1";
          const trackingResponse = await fetch(
            "https://fcm.googleapis.com/v1/projects/" +
              encodeURIComponent(projectId) +
              "/messages:send",
            {
              method: "POST",
              headers: {
                Authorization: "Bearer " + accessToken,
                "Content-Type": "application/json",
              },
              body: JSON.stringify({
                message: {
                  token: device.token,
                  data: tripFields,
                  android: {
                    priority: alert ? "HIGH" : "NORMAL",
                    ttl: "60s",
                  },
                },
              }),
            },
          );
          if (trackingResponse.ok) {
            nativeDelivered++;
            continue;
          }
          const trackingDetail = await trackingResponse.text();
          if (
            trackingResponse.status === 404 ||
            trackingDetail.includes("UNREGISTERED") ||
            trackingDetail.includes("registration-token-not-registered")
          ) {
            nativeInvalid++;
            await supabase
              .from("native_push_tokens")
              .update({ active: false, updated_at: new Date().toISOString() })
              .eq("id", device.id);
          } else {
            console.error("FCM trip tracking failed", trackingResponse.status, trackingDetail);
          }
          continue;
        }

        const eligible = overlayEligible(device);
        const deviceFields: Record<string, string> = !eligible
          ? {}
          : isMarketOffer
          ? await buildMarketFields() ?? {}
          : await buildOfferFields();
        // Un pedido sin datos de tarjeta sale como aviso normal, nunca en silencio.
        const dataOnly = eligible && deviceFields.presentation === "overlay";

        const fcmResponse = await fetch(
          "https://fcm.googleapis.com/v1/projects/" +
            encodeURIComponent(projectId) +
            "/messages:send",
          {
            method: "POST",
            headers: {
              Authorization: "Bearer " + accessToken,
              "Content-Type": "application/json",
            },
            body: JSON.stringify({
              message: {
                token: device.token,
                ...(dataOnly ? {} : { notification: { title, body } }),
                data: {
                  type,
                  title,
                  body,
                  notification_id: notificationId ?? "",
                  url: "/Expressdelivery/",
                  ...dataMetadata,
                  ...deviceFields,
                },
                android: {
                  priority: urgent ? "HIGH" : "NORMAL",
                  ttl: urgent ? "120s" : "900s",
                  ...(dataOnly ? {} : { notification: {
                    channel_id: "express_urgent",
                    icon: "ic_stat_express",
                    color: "#0B57D0",
                    sound: "default",
                    notification_priority: urgent
                      ? "PRIORITY_HIGH"
                      : "PRIORITY_DEFAULT",
                    default_vibrate_timings: urgent,
                    visibility: "PUBLIC",
                  } }),
                },
              },
            }),
          },
        );

        if (fcmResponse.ok) {
          nativeDelivered++;
          await logDeliveryEvent(
            "android",
            "provider_accepted",
            fcmResponse.status.toString(),
            { token_id: device.id },
          );
          continue;
        }

        const detail = await fcmResponse.text();
        const invalidToken =
          fcmResponse.status === 404 ||
          detail.includes("UNREGISTERED") ||
          detail.includes("registration-token-not-registered");

        if (invalidToken) {
          nativeInvalid++;
          await logDeliveryEvent(
            "android",
            "provider_invalid",
            fcmResponse.status.toString(),
            { token_id: device.id },
          );
          await supabase
            .from("native_push_tokens")
            .update({
              active: false,
              updated_at: new Date().toISOString(),
            })
            .eq("id", device.id);
        } else {
          await logDeliveryEvent(
            "android",
            "provider_error",
            fcmResponse.status.toString(),
            { token_id: device.id },
          );
          console.error(
            "FCM delivery failed",
            fcmResponse.status,
            detail,
          );
        }
      }
    }

    return new Response(
      JSON.stringify({
        ok: true,
        delivered: webDelivered + nativeDelivered,
        web_delivered: webDelivered,
        web_invalid: webInvalid,
        native_delivered: nativeDelivered,
        native_invalid: nativeInvalid,
        native_configured: nativeConfigured,
      }),
      {
        status: 200,
        headers: {
          ...corsHeaders(),
          "Content-Type": "application/json",
        },
      },
    );
  } catch (error) {
    console.error(error);
    return new Response(
      JSON.stringify({
        ok: false,
        error:
          error instanceof Error ? error.message : String(error),
      }),
      {
        status: 500,
        headers: {
          ...corsHeaders(),
          "Content-Type": "application/json",
        },
      },
    );
  }
});
