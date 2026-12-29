// Autorización de cada local con la aplicación Express Marketplace (OAuth de Mercado Pago).
// Lógica pura (sin red): `node --test supabase/functions/_shared/merchant_mp_oauth.test.mjs`.

export const MP_REDIRECT_URI = 'https://expressviajes.online/mercadopago/callback';

export function authorizationUrl(clientId: string, state: string): string {
  return 'https://auth.mercadopago.com/authorization?' + new URLSearchParams({
    client_id: clientId,
    response_type: 'code',
    platform_id: 'mp',
    state,
    redirect_uri: MP_REDIRECT_URI,
  }).toString();
}

export function newState(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  return Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
}

export async function stateHash(state: string): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(state));
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, '0')).join('');
}

export function parseTokens(data: any):
  {accessToken: string; refreshToken: string; expiresIn: number} | null {
  const accessToken = String(data?.access_token || '');
  const refreshToken = String(data?.refresh_token || '');
  const expiresIn = Number(data?.expires_in || 0);
  if (!accessToken || !refreshToken || !(expiresIn > 0)) return null;
  return {accessToken, refreshToken, expiresIn: Math.floor(expiresIn)};
}

/** POST /oauth/token. `grant` lleva code+redirect_uri o refresh_token. */
export async function requestTokens(
  app: {clientId: string; clientSecret: string},
  grant: Record<string, string>,
  fetcher: typeof fetch = fetch,
) {
  const res = await fetcher('https://api.mercadopago.com/oauth/token', {
    method: 'POST',
    headers: {'Content-Type': 'application/json', Accept: 'application/json'},
    body: JSON.stringify({client_id: app.clientId, client_secret: app.clientSecret, ...grant}),
  });
  if (!res.ok) return null;
  return parseTokens(await res.json().catch(() => null));
}
