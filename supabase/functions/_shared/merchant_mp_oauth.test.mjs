import test from 'node:test';
import assert from 'node:assert/strict';
import {MP_REDIRECT_URI, authorizationUrl, newState, parseTokens, requestTokens, stateHash} from './merchant_mp_oauth.ts';

test('la dirección de autorización lleva la app, el estado y el regreso guardado', () => {
  const u = new URL(authorizationUrl('123', 'abc'));
  assert.equal(u.origin + u.pathname, 'https://auth.mercadopago.com/authorization');
  assert.equal(u.searchParams.get('client_id'), '123');
  assert.equal(u.searchParams.get('state'), 'abc');
  assert.equal(u.searchParams.get('redirect_uri'), MP_REDIRECT_URI);
});

test('el estado es aleatorio y se guarda como resumen', async () => {
  const a = newState();
  assert.match(a, /^[0-9a-f]{64}$/);
  assert.notEqual(a, newState());
  assert.notEqual(await stateHash(a), a);
});

test('sin renovación o sin vencimiento no se acepta', () => {
  assert.equal(parseTokens({access_token: 'x', expires_in: 10}), null);
  assert.equal(parseTokens({access_token: 'x', refresh_token: 'y'}), null);
  assert.deepEqual(parseTokens({access_token: 'x', refresh_token: 'y', expires_in: 15552000}),
    {accessToken: 'x', refreshToken: 'y', expiresIn: 15552000});
});

test('un rechazo de Mercado Pago devuelve nulo', async () => {
  const app = {clientId: '1', clientSecret: '2'};
  const no = async () => ({ok: false});
  assert.equal(await requestTokens(app, {grant_type: 'refresh_token'}, no), null);
});
