import test from 'node:test';
import assert from 'node:assert/strict';
import {
  apnsBackgroundBlock, apnsBlock, fetchIosClientConfig, iosClientConfigFromPlist, iosOfferBody,
  merchantApnsBlock,
} from './apns.ts';

test('urgente: prioridad 10, caducidad igual al ttl y nivel active sin permiso de Apple', () => {
  const block = apnsBlock({ urgent: true, ttlSeconds: 120, threadId: 't1', now: 1_000_000 });
  assert.deepEqual(block.headers, {
    'apns-push-type': 'alert', 'apns-priority': '10', 'apns-expiration': '1120',
  });
  assert.deepEqual(block.payload.aps, {
    'interruption-level': 'active', sound: 'default', 'thread-id': 't1',
  });
});

test('no urgente: prioridad 5; reemplazo mudo con el mismo identificador', () => {
  const block = apnsBlock({ urgent: false, collapseId: 'c_1', sound: null, passive: true, now: 0 });
  assert.equal(block.headers['apns-priority'], '5');
  assert.equal(block.headers['apns-expiration'], '900');
  assert.equal(block.headers['apns-collapse-id'], 'c_1');
  assert.deepEqual(block.payload.aps, { 'interruption-level': 'passive' });
  assert.equal(apnsBackgroundBlock().payload.aps['content-available'], 1);
});

test('la oferta suma precio y recogida sin repetirlos', () => {
  assert.equal(
    iosOfferBody('Nueva solicitud', {
      price_label: 'Bs 15', pickup_address: 'Plaza', pickup_distance_label: '500 m',
    }),
    'Nueva solicitud\nBs 15 · Recoger: Plaza · a 500 m',
  );
  assert.equal(iosOfferBody('Viaje por Bs 15', { price_label: 'Bs 15' }), 'Viaje por Bs 15');
  assert.equal(iosOfferBody('Aviso', { price_label: 'Precio no disponible' }), 'Aviso');
  assert.equal(iosOfferBody('Aviso', {}), 'Aviso');
});

test('la configuración sale del plist; incompleto no vale', () => {
  const entry = (k, v) => `<key>${k}</key>\n\t<string>${v}</string>`;
  const plist = [
    entry('API_KEY', 'k'), entry('GOOGLE_APP_ID', '1:2:ios:3'), entry('GCM_SENDER_ID', '2'),
    entry('PROJECT_ID', 'p'), entry('STORAGE_BUCKET', 'b'),
  ].join('\n');
  assert.deepEqual(iosClientConfigFromPlist(plist), {
    apiKey: 'k', appId: '1:2:ios:3', messagingSenderId: '2', projectId: 'p', storageBucket: 'b',
  });
  assert.equal(iosClientConfigFromPlist(entry('API_KEY', 'k')), null);
});

test('restaurante: pedido nuevo suena propio; chat y comprobante no pisan al pedido', () => {
  const data = { kind: 'new', order_id: 'o1', title: '¡Pedido nuevo!', body: '#A' };
  const block = merchantApnsBlock(data, 10800, 0);
  assert.deepEqual(block.headers, {
    'apns-push-type': 'alert', 'apns-priority': '10', 'apns-expiration': '10800',
    'apns-collapse-id': 'o1',
  });
  assert.deepEqual(block.payload.aps, {
    'interruption-level': 'active', sound: 'pedido_aviso.caf', 'thread-id': 'o1',
    alert: { title: '¡Pedido nuevo!', body: '#A' },
  });
  const chat = merchantApnsBlock({ ...data, kind: 'chat' }, 3600, 0);
  assert.equal(chat.headers['apns-collapse-id'], 'o1/chat');
  assert.equal(chat.headers['apns-expiration'], '3600');
  assert.equal(chat.payload.aps.sound, 'default');
  assert.equal(merchantApnsBlock({ ...data, kind: 'receipt' }, 10, 0).headers['apns-collapse-id'], 'o1/receipt');
});

test('restaurante: close es mudo y sin alerta', () => {
  const block = merchantApnsBlock({ kind: 'close', order_id: 'o1' }, 10800, 0);
  assert.equal(block.headers['apns-push-type'], 'background');
  assert.equal(block.headers['apns-priority'], '5');
  assert.equal(block.headers['apns-expiration'], '10800');
  assert.deepEqual(block.payload.aps, { 'content-available': 1 });
});

test('la app iOS se busca por bundleId; sin ella no hay configuración', async () => {
  const entry = (k) => `<key>${k}</key><string>${k.toLowerCase()}</string>`;
  const plist = btoa(['API_KEY', 'GOOGLE_APP_ID', 'GCM_SENDER_ID', 'PROJECT_ID'].map(entry).join(''));
  const request = async (url) => ({
    ok: true,
    json: async () => url.endsWith('/iosApps')
      ? { apps: [{ bundleId: 'com.a', appId: '1:2:ios:3' }] }
      : { configFileContents: plist },
  });
  assert.equal((await fetchIosClientConfig('p', 't', 'com.a', request)).appId, 'google_app_id');
  assert.equal(await fetchIosClientConfig('p', 't', 'com.b', request), null);
});
