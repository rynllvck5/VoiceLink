// Local test for the worker logic (no Cloudflare account needed).
// Run: node test.mjs

import { createHash } from 'node:crypto';
import assert from 'node:assert/strict';
import worker from './src/index.js';

const encoder = new TextEncoder();

function memoryKv() {
  const map = new Map();
  return {
    map,
    async get(key) {
      return map.has(key) ? map.get(key) : null;
    },
    async put(key, value) {
      map.set(key, String(value));
    },
    async list({ prefix = '', cursor } = {}) {
      const keys = [];
      for (const name of map.keys()) {
        if (!prefix || name.startsWith(prefix)) keys.push({ name });
      }
      return { keys, list_complete: true };
    },
  };
}

function b64url(bytes) {
  return Buffer.from(bytes).toString('base64').replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function decodeB64url(text) {
  return new Uint8Array(Buffer.from(text, 'base64'));
}

async function main() {
  const pair = await crypto.subtle.generateKey({ name: 'Ed25519' }, true, ['sign', 'verify']);
  const pkcs8 = await crypto.subtle.exportKey('pkcs8', pair.privateKey);
  const rawPub = await crypto.subtle.exportKey('raw', pair.publicKey);

  const KEYS = memoryKv();
  const env = {
    KEYS,
    SIGNING_PRIVATE_KEY: Buffer.from(pkcs8).toString('base64'),
    ADMIN_SECRET: 'test-admin-secret',
  };

  const keyA = 'VL-EARLY-ABCD-EFGH-JKLM';
  const hash = createHash('sha256').update(keyA.replace(/[^A-Z0-9]/g, '')).digest('hex');
  await KEYS.put('key:' + hash, JSON.stringify({ id: 'E01', batch: 'first', usedBy: null, activatedAt: null }));

  const call = async (path, init) => {
    const res = await worker.fetch(new Request('https://keys.test' + path, init), env);
    return { status: res.status, body: await res.json() };
  };
  const post = (path, body, headers = {}) =>
    call(path, {
      method: 'POST',
      headers: { 'content-type': 'application/json', ...headers },
      body: typeof body === 'string' ? body : JSON.stringify(body),
    });

  // 1. Health.
  let r = await call('/health');
  assert.equal(r.status, 200);
  assert.equal(r.body.ok, true);

  // 2. Unknown key.
  r = await post('/activate', { key: 'VL-EARLY-ZZZZ-ZZZZ-ZZZZ', deviceId: 'device-aaaa-1111' });
  assert.equal(r.status, 404);
  assert.equal(r.body.code, 'invalid_key');

  // 3. Bad body.
  r = await post('/activate', '{not json');
  assert.equal(r.status, 400);

  // 4. Good key, typed in lowercase without hyphens.
  r = await post('/activate', { key: 'vlearlyabcdefghjklm', deviceId: 'device-aaaa-1111' });
  assert.equal(r.status, 200);
  assert.equal(r.body.ok, true);
  assert.equal(r.body.keyId, 'E01');
  assert.ok(r.body.activatedAt);
  assert.ok(typeof r.body.ticket === 'string');

  // 5. Ticket verifies with the public key and names this device.
  const [payloadPart, sigPart] = r.body.ticket.split('.');
  const payloadBytes = decodeB64url(payloadPart);
  const sigBytes = decodeB64url(sigPart);
  const pubKey = await crypto.subtle.importKey('raw', rawPub, { name: 'Ed25519' }, false, ['verify']);
  const valid = await crypto.subtle.verify({ name: 'Ed25519' }, pubKey, sigBytes, payloadBytes);
  assert.equal(valid, true);
  const payload = JSON.parse(new TextDecoder().decode(payloadBytes));
  assert.equal(payload.v, 1);
  assert.equal(payload.plan, 'early');
  assert.equal(payload.deviceId, 'device-aaaa-1111');
  assert.equal(payload.keyId, 'E01');
  assert.equal(payload.exp, undefined);

  // Tampered payload fails the signature.
  const tampered = encoder.encode(JSON.stringify({ ...payload, deviceId: 'device-bbbb-2222' }));
  const tamperedOk = await crypto.subtle.verify({ name: 'Ed25519' }, pubKey, sigBytes, tampered);
  assert.equal(tamperedOk, false);

  // 6. Same key on a second phone is refused.
  r = await post('/activate', { key: keyA, deviceId: 'device-bbbb-2222' });
  assert.equal(r.status, 409);
  assert.equal(r.body.code, 'key_used');

  // 7. Same phone re-activates (same key).
  const firstActivatedAt = payload.iat;
  r = await post('/activate', { key: keyA, deviceId: 'device-aaaa-1111' });
  assert.equal(r.status, 200);
  assert.ok(r.body.ticket);

  // 8. Reset needs the admin secret.
  r = await post('/admin/reset', { key: keyA });
  assert.equal(r.status, 401);
  r = await post('/admin/reset', { key: keyA }, { Authorization: 'Bearer wrong' });
  assert.equal(r.status, 401);
  r = await post('/admin/reset', { key: keyA }, { Authorization: 'Bearer test-admin-secret' });
  assert.equal(r.status, 200);
  assert.equal(r.body.keyId, 'E01');

  // 9. After reset, the second phone can activate.
  r = await post('/activate', { key: keyA, deviceId: 'device-bbbb-2222' });
  assert.equal(r.status, 200);
  const rec = JSON.parse(KEYS.map.get('key:' + hash));
  assert.equal(rec.usedBy, 'device-bbbb-2222');
  assert.ok(rec.activatedAt);

  // 10. Admin find by support code (first 8 characters of the device ID).
  r = await post('/admin/find', { code: 'DEVICE-B' });
  assert.equal(r.status, 401);
  r = await post('/admin/find', { code: 'device-b' }, { Authorization: 'Bearer test-admin-secret' });
  assert.equal(r.status, 200);
  assert.equal(r.body.ok, true);
  assert.equal(r.body.matches.length, 1);
  assert.equal(r.body.matches[0].id, 'E01');
  assert.equal(r.body.matches[0].supportCode, 'DEVICE-B');
  r = await post('/admin/find', { code: 'NOPE0000' }, { Authorization: 'Bearer test-admin-secret' });
  assert.equal(r.status, 200);
  assert.equal(r.body.matches.length, 0);

  // 11. Unknown route.
  r = await call('/nope');
  assert.equal(r.status, 404);

  console.log('All worker tests passed. firstActivatedAt=' + firstActivatedAt);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
