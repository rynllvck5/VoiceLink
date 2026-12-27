// VoiceLink Share Music key server.
//
// Runs on Cloudflare Workers with one KV namespace (binding: KEYS).
// KV stores only SHA-256 hashes of keys (key: "key:<hash>"), never the plain
// key. A key is stored as:
//   { "id": "E01", "batch": "first", "usedBy": null, "activatedAt": null }
//
// Endpoints:
//   GET  /health         -> { ok: true }
//   POST /activate       { key, deviceId } -> { ok, ticket, activatedAt, keyId }
//   POST /admin/reset    { key }  (Authorization: Bearer <ADMIN_SECRET>)
//   POST /admin/find     { code } (Authorization: Bearer <ADMIN_SECRET>)
//                        -> keys used by a phone with this support code
//
// Tickets are Ed25519-signed JSON: base64url(payload) + "." + base64url(sig).
// The app verifies them offline with the matching public key.

const encoder = new TextEncoder();

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method === 'GET' && url.pathname === '/health') {
      return json({ ok: true, service: 'voicelink-keys' });
    }
    if (request.method === 'POST' && url.pathname === '/activate') {
      return activate(request, env);
    }
    if (request.method === 'POST' && url.pathname === '/admin/reset') {
      return adminReset(request, env);
    }
    if (request.method === 'POST' && url.pathname === '/admin/find') {
      return adminFind(request, env);
    }
    return json({ ok: false, code: 'not_found' }, 404);
  },
};

async function activate(request, env) {
  const body = await readJson(request);
  if (!body) {
    return json({ ok: false, code: 'bad_request' }, 400);
  }
  const normalized = normalizeKey(String(body.key ?? ''));
  const deviceId = String(body.deviceId ?? '');
  if (!/^[A-Z0-9]{12,40}$/.test(normalized)) {
    return json({ ok: false, code: 'invalid_key' }, 404);
  }
  if (!/^[A-Za-z0-9-]{8,64}$/.test(deviceId)) {
    return json({ ok: false, code: 'bad_request' }, 400);
  }

  const kvKey = 'key:' + (await sha256Hex(normalized));
  const raw = await env.KEYS.get(kvKey);
  if (!raw) {
    return json({ ok: false, code: 'invalid_key' }, 404);
  }

  let record;
  try {
    record = JSON.parse(raw);
  } catch {
    return json({ ok: false, code: 'server_error' }, 500);
  }
  if (record.revoked === true) {
    return json({ ok: false, code: 'key_revoked' }, 403);
  }
  if (record.usedBy && record.usedBy !== deviceId) {
    return json({ ok: false, code: 'key_used' }, 409);
  }

  const now = new Date().toISOString();
  record.usedBy = deviceId;
  record.activatedAt = record.activatedAt || now;
  record.lastActivatedAt = now;
  await env.KEYS.put(kvKey, JSON.stringify(record));

  let ticket;
  try {
    ticket = await signTicket(env, {
      v: 1,
      plan: 'early',
      deviceId,
      keyId: record.id,
      iat: Math.floor(Date.now() / 1000),
    });
  } catch {
    return json({ ok: false, code: 'server_error' }, 500);
  }

  return json({
    ok: true,
    ticket,
    keyId: record.id,
    activatedAt: record.activatedAt,
  });
}

async function adminReset(request, env) {
  const secret = env.ADMIN_SECRET;
  const auth = request.headers.get('Authorization') || '';
  if (!secret || auth !== 'Bearer ' + secret) {
    return json({ ok: false, code: 'unauthorized' }, 401);
  }
  const body = await readJson(request);
  if (!body) {
    return json({ ok: false, code: 'bad_request' }, 400);
  }
  const normalized = normalizeKey(String(body.key ?? ''));
  if (!/^[A-Z0-9]{12,40}$/.test(normalized)) {
    return json({ ok: false, code: 'invalid_key' }, 404);
  }
  const kvKey = 'key:' + (await sha256Hex(normalized));
  const raw = await env.KEYS.get(kvKey);
  if (!raw) {
    return json({ ok: false, code: 'invalid_key' }, 404);
  }
  let record;
  try {
    record = JSON.parse(raw);
  } catch {
    return json({ ok: false, code: 'server_error' }, 500);
  }
  record.usedBy = null;
  record.activatedAt = null;
  record.lastActivatedAt = null;
  await env.KEYS.put(kvKey, JSON.stringify(record));
  return json({ ok: true, keyId: record.id });
}

// Find keys used by a phone, from the first 8 characters of its device ID.
// The owner then knows which key to reset and give to the user again.
async function adminFind(request, env) {
  const secret = env.ADMIN_SECRET;
  const auth = request.headers.get('Authorization') || '';
  if (!secret || auth !== 'Bearer ' + secret) {
    return json({ ok: false, code: 'unauthorized' }, 401);
  }
  const body = await readJson(request);
  if (!body) {
    return json({ ok: false, code: 'bad_request' }, 400);
  }
  const code = String(body.code ?? '').trim().toUpperCase();
  if (!/^[A-Z0-9-]{4,64}$/.test(code)) {
    return json({ ok: false, code: 'bad_request' }, 400);
  }
  const matches = [];
  let cursor;
  do {
    const list = await env.KEYS.list({ prefix: 'key:', cursor });
    for (const item of list.keys) {
      const raw = await env.KEYS.get(item.name);
      if (!raw) continue;
      let record;
      try {
        record = JSON.parse(raw);
      } catch {
        continue;
      }
      const usedBy = String(record.usedBy ?? '');
      if (usedBy && usedBy.toUpperCase().startsWith(code)) {
        matches.push({
          id: record.id,
          supportCode: usedBy.slice(0, 8).toUpperCase(),
          activatedAt: record.activatedAt,
          lastActivatedAt: record.lastActivatedAt,
        });
      }
    }
    cursor = list.list_complete ? undefined : list.cursor;
  } while (cursor);
  return json({ ok: true, matches });
}

async function signTicket(env, payload) {
  const privateKey = await importPrivateKey(env.SIGNING_PRIVATE_KEY);
  const payloadBytes = encoder.encode(JSON.stringify(payload));
  const signature = await crypto.subtle.sign(
    { name: 'Ed25519' },
    privateKey,
    payloadBytes,
  );
  return b64url(payloadBytes) + '.' + b64url(new Uint8Array(signature));
}

async function importPrivateKey(base64Pkcs8) {
  if (!base64Pkcs8) {
    throw new Error('SIGNING_PRIVATE_KEY is missing');
  }
  const binary = atob(base64Pkcs8);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return crypto.subtle.importKey(
    'pkcs8',
    bytes,
    { name: 'Ed25519' },
    false,
    ['sign'],
  );
}

function normalizeKey(raw) {
  return raw.toUpperCase().replace(/[^A-Z0-9]/g, '');
}

async function sha256Hex(text) {
  const digest = await crypto.subtle.digest('SHA-256', encoder.encode(text));
  return [...new Uint8Array(digest)]
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

function b64url(input) {
  const bytes = input instanceof Uint8Array ? input : new Uint8Array(input);
  let binary = '';
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

async function readJson(request) {
  try {
    const data = await request.json();
    return data && typeof data === 'object' ? data : null;
  } catch {
    return null;
  }
}

function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
    },
  });
}
