import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

// AVISO DE LLUVIA para Trinidad, Beni. Solo informa: no toca tarifas ni viajes.
// Fuente (2026-12-16): reporte real del aeropuerto de Trinidad (METAR SLTR, aviationweather.gov).
// La base lo consulta cada 5 minutos con pg_cron (weather_metar_tick_v1) y deja el resultado en weather_status;
// esta función solo lo lee. Si el aeropuerto no reporta (de noche) el estado queda en «no llueve».
const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

// Si la tarea programada deja de correr, no se muestra un aviso viejo.
const MAX_AGE_MS = 20 * 60 * 1000;

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: cors });
  const url = Deno.env.get('SUPABASE_URL');
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !service) return json({ ok: false, error: 'not_configured' }, 503);
  const admin = createClient(url, service);
  const { data: w } = await admin.from('weather_status').select('*').eq('id', true).maybeSingle();
  if (!w || Date.now() - Date.parse(w.checked_at) > MAX_AGE_MS) return json({ ok: false, error: 'unavailable' });
  return json({
    ok: true,
    raining_now: w.raining_now === true,
    rain_soon: w.rain_soon === true,
    precipitation_mm: 0,
    checked_at: w.checked_at,
    observed_at: w.obs_time,
    source: w.source,
  });
});
