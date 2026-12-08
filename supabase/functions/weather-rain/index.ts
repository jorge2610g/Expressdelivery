import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

// AVISO DE LLUVIA para Trinidad, Beni. Solo informa: no toca tarifas ni viajes.
// Fuente: MET Norway (api.met.no), gratis, sin clave, uso comercial permitido con atribución.
// Guarda el último resultado 15 minutos para no consultar al proveedor por cada usuario.
const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

const LAT = -14.8333;
const LON = -64.9;
const CACHE_MS = 15 * 60 * 1000;
// Por hora. 0.2 mm es una llovizna casi imperceptible que el modelo pronostica casi cada tarde en el trópico
// y daba «Está lloviendo» sin llover. Desde 1 mm/h ya es lluvia de verdad.
const RAIN_MM = 1.0;

// APAGADO por orden del propietario (2026-12-08): el pronóstico de MET Norway no sirve para saber si llueve en el momento.
// Mientras esté en false no se consulta al proveedor ni se escribe nada: la app no muestra el aviso y el recargo
// por lluvia no se aplica. Se vuelve a encender cuando haya una fuente que mida la lluvia de verdad.
const ENABLED = false;

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (!ENABLED) return json({ ok: false, error: 'disabled' });
  const url = Deno.env.get('SUPABASE_URL');
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !service) return json({ ok: false, error: 'not_configured' }, 503);
  const admin = createClient(url, service);

  const { data: cached } = await admin.from('weather_status').select('*').eq('id', true).maybeSingle();
  const out = (r: any) => json({
    ok: true, raining_now: r.raining_now === true, rain_soon: r.rain_soon === true,
    precipitation_mm: Number(r.precipitation_mm) || 0, checked_at: r.checked_at,
  });
  if (cached && Date.now() - Date.parse(cached.checked_at) < CACHE_MS) return out(cached);

  try {
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), 10_000);
    const res = await fetch(
      `https://api.met.no/weatherapi/locationforecast/2.0/compact?lat=${LAT}&lon=${LON}`,
      { headers: { 'User-Agent': 'ExpressViajes/1.0 https://expressviajes.online' }, signal: ctrl.signal },
    );
    clearTimeout(timer);
    if (!res.ok) throw new Error(`met_${res.status}`);
    const body: any = await res.json();
    const series: any[] = body?.properties?.timeseries ?? [];
    const mm = (i: number) => Number(series[i]?.data?.next_1_hours?.details?.precipitation_amount) || 0;
    const now = mm(0);
    const soon = Math.max(mm(1), mm(2));
    const row = {
      id: true, checked_at: new Date().toISOString(), raining_now: now >= RAIN_MM,
      rain_soon: soon >= RAIN_MM, precipitation_mm: now, source: 'met.no',
    };
    await admin.from('weather_status').upsert(row);
    return out(row);
  } catch {
    // Sin respuesta del proveedor: se devuelve lo último que se sabía (o nada).
    return cached ? out(cached) : json({ ok: false, error: 'unavailable' }, 200);
  }
});
