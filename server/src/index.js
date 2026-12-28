// VoiceLink Share Music key server.
//
// Runs on Cloudflare Workers with one KV namespace (binding: KEYS).
// KV stores only SHA-256 hashes of keys (key: "key:<hash>"), never the plain
// key. A key is stored as:
//   {
//     "id": "E01", "batch": "first",
//     "usedBy": null, "activatedAt": null,
//     "lastActivatedAt": null, "lastValidatedAt": null
//   }
//
// Endpoints:
//   GET  /health         -> { ok: true }
//   POST /activate       { key, deviceId } -> { ok, ticket, activatedAt, keyId }
//   POST /revalidate     { key?, keyId?, deviceId }
//                        -> { ok, ticket, activatedAt, keyId, validatedAt,
//                             activeUntil, revalidateAfterDays, revalidateSoon }
//   POST /admin/reset    { key }  (Authorization: Bearer <ADMIN_SECRET>)
//   POST /admin/find     { code } (Authorization: Bearer <ADMIN_SECRET>)
//                        -> keys used by a phone with this support code
//
// Tickets are Ed25519-signed JSON: base64url(payload) + "." + base64url(sig).
// The app verifies them offline with the matching public key.
//
// Revalidation and reclamation:
//   - The app calls /revalidate about every 7 days when it has internet.
//     The Worker is the authority: it updates lastValidatedAt and sends a
//     new ticket.
//   - A key with no validation or activation for 30 days is inactive. The
//     daily cron (scheduled) reclaims such keys, and so do /activate and
//     /revalidate when they touch an inactive key. Reclaiming sets usedBy,
//     activatedAt, lastActivatedAt and lastValidatedAt back to null, so the
//     key is free for another user. This works even when the old phone is
//     uninstalled.

const encoder = new TextEncoder();

const DAY_MS = 24 * 60 * 60 * 1000;

/** Days without validation before a key is free again. */
export const ACTIVE_WINDOW_DAYS = 30;

/** Days between app revalidation checks. */
export const REVALIDATE_AFTER_DAYS = 7;

/** Show a "please revalidate" notice when this many days are left. */
export const WARN_BEFORE_DAYS = 7;

const ACTIVE_WINDOW_MS = ACTIVE_WINDOW_DAYS * DAY_MS;

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method === 'GET' && url.pathname === '/health') {
      return json({ ok: true, service: 'voicelink-keys' });
    }
    if (request.method === 'POST' && url.pathname === '/activate') {
      return activate(request, env);
    }
    if (request.method === 'POST' && url.pathname === '/revalidate') {
      return revalidate(request, env);
    }
    if (request.method === 'POST' && url.pathname === '/admin/reset') {
      return adminReset(request, env);
    }
    if (request.method === 'POST' && url.pathname === '/admin/find') {
      return adminFind(request, env);
    }
    return json({ ok: false, code: 'not_found' }, 404);
  },

  // Daily cron: reclaim keys whose phone stopped using the app.
  async scheduled(event, env) {
    await reclaimInactive(env);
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

  const nowMs = Date.now();
  const now = new Date(nowMs).toISOString();
  if (isInactive(record, nowMs)) {
    // The old phone stopped using the app. Free the key for this phone.
    reclaim(record, now);
  }
  if (record.usedBy && record.usedBy !== deviceId) {
    return json({ ok: false, code: 'key_used' }, 409);
  }

  record.usedBy = deviceId;
  record.activatedAt = record.activatedAt || now;
  record.lastActivatedAt = now;
  record.lastValidatedAt = now;
  await env.KEYS.put(kvKey, JSON.stringify(record));

  let ticket;
  try {
    ticket = await signTicket(env, {
      v: 1,
      plan: 'early',
      deviceId,
      keyId: record.id,
      iat: Math.floor(nowMs / 1000),
    });
  } catch {
    return json({ ok: false, code: 'server_error' }, 500);
  }

  return json({
    ok: true,
    ticket,
    keyId: record.id,
    activatedAt: record.activatedAt,
    ...validity(record, nowMs),
  });
}

// The app calls this about every 7 days. The key stays with the same phone
// and gets a new ticket. If the key was reclaimed, revoked or given to
// another phone, the answer tells the app to stop Share Music.
async function revalidate(request, env) {
  const body = await readJson(request);
  if (!body) {
    return json({ ok: false, code: 'bad_request' }, 400);
  }
  const deviceId = String(body.deviceId ?? '');
  if (!/^[A-Za-z0-9-]{8,64}$/.test(deviceId)) {
    return json({ ok: false, code: 'bad_request' }, 400);
  }
  const normalized = normalizeKey(String(body.key ?? ''));
  const keyId = String(body.keyId ?? '').trim().toUpperCase();

  let kvKey = null;
  let raw = null;
  if (/^[A-Z0-9]{12,40}$/.test(normalized)) {
    // Fast path: the phone saved its key.
    kvKey = 'key:' + (await sha256Hex(normalized));
    raw = await env.KEYS.get(kvKey);
  } else if (/^[A-Z0-9]{1,16}$/.test(keyId)) {
    // Older installs saved only the ticket (with keyId). Find the key by ID.
    const found = await findByKeyId(env, keyId);
    if (found) {
      kvKey = found.kvKey;
      raw = found.raw;
    }
  } else {
    return json({ ok: false, code: 'bad_request' }, 400);
  }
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

  const nowMs = Date.now();
  const now = new Date(nowMs).toISOString();
  if (record.usedBy !== deviceId) {
    if (!record.usedBy) {
      return json({ ok: false, code: 'key_reclaimed' }, 410);
    }
    if (isInactive(record, nowMs)) {
      reclaim(record, now);
      await env.KEYS.put(kvKey, JSON.stringify(record));
      return json({ ok: false, code: 'key_reclaimed' }, 410);
    }
    return json({ ok: false, code: 'key_used' }, 409);
  }
  if (isInactive(record, nowMs)) {
    // Too long without validation: free the key.
    reclaim(record, now);
    await env.KEYS.put(kvKey, JSON.stringify(record));
    return json({ ok: false, code: 'key_reclaimed' }, 410);
  }

  record.lastValidatedAt = now;
  await env.KEYS.put(kvKey, JSON.stringify(record));

  let ticket;
  try {
    ticket = await signTicket(env, {
      v: 1,
      plan: 'early',
      deviceId,
      keyId: record.id,
      iat: Math.floor(nowMs / 1000),
    });
  } catch {
    return json({ ok: false, code: 'server_error' }, 500);
  }

  return json({
    ok: true,
    ticket,
    keyId: record.id,
    activatedAt: record.activatedAt,
    ...validity(record, nowMs),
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
  reclaim(record, new Date().toISOString());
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
          lastValidatedAt: record.lastValidatedAt ?? null,
        });
      }
    }
    cursor = list.list_complete ? undefined : list.cursor;
  } while (cursor);
  return json({ ok: true, matches });
}

// Reclaim every key that has been inactive for too long. Used by the daily
// cron, so keys come back even when the phone is uninstalled.
async function reclaimInactive(env) {
  const nowMs = Date.now();
  const now = new Date(nowMs).toISOString();
  let reclaimed = 0;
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
      if (!isInactive(record, nowMs)) continue;
      reclaim(record, now);
      await env.KEYS.put(item.name, JSON.stringify(record));
      reclaimed++;
    }
    cursor = list.list_complete ? undefined : list.cursor;
  } while (cursor);
  return reclaimed;
}

async function findByKeyId(env, keyId) {
  let cursor;
  do {
    const list = await env.KEYS.list({ prefix: 'key:', cursor });
    for (const item of list.keys) {
      const raw = await env.KEYS.get(item.name);
      if (!raw) continue;
      try {
        const record = JSON.parse(raw);
        if (String(record.id ?? '').toUpperCase() === keyId) {
          return { kvKey: item.name, raw };
        }
      } catch {
        continue;
      }
    }
    cursor = list.list_complete ? undefined : list.cursor;
  } while (cursor);
  return null;
}

function lastActivityMs(record) {
  for (const value of [
    record.lastValidatedAt,
    record.lastActivatedAt,
    record.activatedAt,
  ]) {
    if (!value) continue;
    const ms = Date.parse(value);
    if (Number.isFinite(ms)) return ms;
  }
  return null;
}

function isInactive(record, nowMs) {
  if (!record.usedBy) return false;
  const ms = lastActivityMs(record);
  if (ms === null) return false; // No dates: keep it safe.
  return nowMs - ms >= ACTIVE_WINDOW_MS;
}

function reclaim(record, nowIso) {
  record.usedBy = null;
  record.activatedAt = null;
  record.lastActivatedAt = null;
  record.lastValidatedAt = null;
  record.reclaimedAt = nowIso;
}

function validity(record, nowMs) {
  const last = lastActivityMs(record) ?? nowMs;
  const activeUntilMs = last + ACTIVE_WINDOW_MS;
  return {
    validatedAt: record.lastValidatedAt ?? null,
    activeUntil: new Date(activeUntilMs).toISOString(),
    revalidateAfterDays: REVALIDATE_AFTER_DAYS,
    revalidateSoon: activeUntilMs - nowMs <= WARN_BEFORE_DAYS * DAY_MS,
  };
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
