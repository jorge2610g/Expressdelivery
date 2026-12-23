import { createClient } from "npm:@supabase/supabase-js@2";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5";

// Firma oficial de Express Restaurante (com.expressdelivery.restaurante).
// Solo la llama android-release.yml desde main de jorge2610g/Express_Restaurante.
const REPOSITORY_ID = "1418456281";
const OWNER_ID = "197861476";
const WORKFLOW = "/.github/workflows/android-release.yml@refs/heads/main";
const ISSUER = "https://token.actions.githubusercontent.com";
const jwks = createRemoteJWKSet(new URL(ISSUER + "/.well-known/jwks"));

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });

async function verifyGithub(req: Request) {
  const auth = req.headers.get("authorization") ?? "";
  if (!auth.startsWith("Bearer ")) throw new Error("Falta token OIDC");
  const { payload } = await jwtVerify(auth.slice(7), jwks, {
    issuer: ISSUER,
    audience: "supabase-merchant-build-worker",
  });
  if (
    String(payload.repository_id) !== REPOSITORY_ID ||
    String(payload.actor_id) !== OWNER_ID ||
    payload.ref !== "refs/heads/main" ||
    !String(payload.workflow_ref).endsWith(WORKFLOW) ||
    !["push", "workflow_dispatch"].includes(String(payload.event_name))
  ) throw new Error("Repositorio, rama, workflow o actor no autorizado");
}

async function signing() {
  const admin = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false, autoRefreshToken: false } },
  );
  const { data: config, error } = await admin.rpc("merchant_app_signing_config_for_worker");
  if (error || !config?.store_password) throw new Error("Firma sin contraseña");
  const bucket = admin.storage.from("android-signing");
  const path = config.keystore_path as string;
  const { data: files, error: listError } = await bucket.list("", { search: path, limit: 20 });
  if (listError) throw listError;
  if (files.some((f) => f.name === path)) {
    const { data, error } = await bucket.createSignedUrl(path, 600);
    if (error) throw error;
    return { ...config, mode: "existing", url: data.signedUrl };
  }
  // upsert:false: una firma ya creada nunca se reemplaza.
  const { data, error: upError } = await bucket.createSignedUploadUrl(path, { upsert: false });
  if (upError) throw upError;
  return { ...config, mode: "create", url: data.signedUrl };
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "Método no permitido" }, 405);
  try {
    await verifyGithub(req);
  } catch (error) {
    console.error("Acceso rechazado", (error as Error).message);
    return json({ error: "No autorizado" }, 401);
  }
  try {
    const { action } = await req.json();
    if (action === "signing") return json(await signing());
    return json({ error: "Acción desconocida" }, 400);
  } catch (error) {
    console.error("merchant-build-worker", (error as Error).message);
    return json({ error: "No se pudo completar" }, 500);
  }
});
