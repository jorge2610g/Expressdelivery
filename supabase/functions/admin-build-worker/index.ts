import { createClient } from "npm:@supabase/supabase-js@2";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5";

// Firma oficial de Express Admin (com.expressdelivery.admin).
// Solo la llama android-release.yml desde main de jorge2610g/Adminexpress.
const REPOSITORY_ID = "1396996500";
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
    audience: "supabase-admin-build-worker",
  });
  if (
    String(payload.repository_id) !== REPOSITORY_ID ||
    String(payload.actor_id) !== OWNER_ID ||
    payload.ref !== "refs/heads/main" ||
    !String(payload.workflow_ref).endsWith(WORKFLOW) ||
    !["push", "workflow_dispatch"].includes(String(payload.event_name))
  ) throw new Error("Repositorio, rama, workflow o actor no autorizado");
}

const service = () =>
  createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false, autoRefreshToken: false } },
  );

async function signing() {
  const admin = service();
  const { data: config, error } = await admin.rpc("admin_app_signing_config_for_worker");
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

// La app busca aquí sus actualizaciones. Primero se sube el APK y después se anuncia.
function release(body: Record<string, unknown>) {
  const build = Number(body.build);
  const version = String(body.version ?? "");
  if (!Number.isInteger(build) || build < 1 || !/^\d+\.\d+\.\d+$/.test(version)) {
    throw new Error("Versión inválida");
  }
  return { build, version, path: `Express-Admin-${version}-${build}.apk` };
}

async function uploadUrl(body: Record<string, unknown>) {
  const admin = service();
  const { build, path } = release(body);
  const { data: done, error: readError } = await admin
    .from("admin_app_releases").select("build").eq("build", build).maybeSingle();
  if (readError) throw readError;
  // Una versión ya anunciada no se cambia: se sube el número de build.
  if (done) return { published: true };
  const { data, error } = await admin.storage.from("admin-app").createSignedUploadUrl(path, { upsert: true });
  if (error) throw error;
  return { published: false, url: data.signedUrl };
}

async function publish(body: Record<string, unknown>) {
  const admin = service();
  const { build, version, path } = release(body);
  const { data: files, error: listError } = await admin.storage.from("admin-app").list("", { search: path, limit: 5 });
  if (listError) throw listError;
  const size = Number(files.find((f) => f.name === path)?.metadata?.size ?? 0);
  if (!size || size !== Number(body.size_bytes)) throw new Error("El APK no se subió completo");
  const { error } = await admin.from("admin_app_releases").insert({
    build,
    version,
    path,
    sha256: String(body.sha256),
    size_bytes: size,
    notes: String(body.notes ?? "").slice(0, 600),
  });
  if (error) throw error;
  return { ok: true, build, version };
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
    const body = await req.json();
    const { action } = body;
    if (action === "signing") return json(await signing());
    if (action === "upload") return json(await uploadUrl(body));
    if (action === "publish") return json(await publish(body));
    return json({ error: "Acción desconocida" }, 400);
  } catch (error) {
    console.error("admin-build-worker", (error as Error).message);
    return json({ error: "No se pudo completar" }, 500);
  }
});
