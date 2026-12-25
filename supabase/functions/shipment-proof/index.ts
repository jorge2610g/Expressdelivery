// Foto de entrega para quien tiene un enlace de seguimiento vigente de un envío (la de recogida nunca sale por aquí).
// POST { token } -> { url } (firmada por 5 minutos). El bucket `parcel-evidence` es privado; la
// base decide la ruta (`shared_shipment_proof_path_v1`, solo service_role) y aquí solo se firma.
import { createClient } from "npm:@supabase/supabase-js@2";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false, autoRefreshToken: false } },
);

// Solo la web de pasajeros abre la página pública desde un navegador.
const cors = {
  "Access-Control-Allow-Origin": "https://expressviajes.online",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json", "Cache-Control": "no-store" },
  });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
  if (req.method !== "POST") return json({ error: "method" }, 405);
  const body = await req.json().catch(() => null) as { token?: unknown } | null;
  const token = typeof body?.token === "string" ? body.token : "";
  if (!/^[0-9a-fA-F]{64}$/.test(token)) return json({ error: "not_found" }, 404);
  const { data: path, error } = await supabase.rpc("shared_shipment_proof_path_v1", {
    p_token: token,
  });
  if (error || typeof path !== "string" || !path) return json({ error: "not_found" }, 404);
  const signed = await supabase.storage.from("parcel-evidence").createSignedUrl(path, 300);
  if (signed.error) return json({ error: "not_found" }, 404);
  return json({ url: signed.data.signedUrl });
});
