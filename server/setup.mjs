// Makes the signing key pair for Share Music tickets.
//
// Usage: node setup.mjs
//
// Writes server/.dev.vars (private key + admin secret, local only) and
// prints the public key to paste into the app (AppConfig.shareMusicPublicKey).
// The private key must also be set on Cloudflare:
//   npx wrangler secret put SIGNING_PRIVATE_KEY
//   npx wrangler secret put ADMIN_SECRET

import { generateKeyPairSync, randomBytes, randomUUID } from 'node:crypto';
import { existsSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const DEV_VARS = join(HERE, '.dev.vars');

if (existsSync(DEV_VARS)) {
  console.error('.dev.vars already exists. Delete it first if you really want new keys.');
  console.error('Warning: a new signing key breaks all tickets already activated.');
  process.exit(1);
}

const { publicKey, privateKey } = generateKeyPairSync('ed25519');
const publicRaw = publicKey.export({ format: 'der', type: 'spki' }).subarray(-32);
const privatePkcs8 = privateKey.export({ format: 'der', type: 'pkcs8' });

const privateB64 = privatePkcs8.toString('base64');
const publicB64 = publicRaw.toString('base64');
const adminSecret = randomBytes(24).toString('base64url');

writeFileSync(
  DEV_VARS,
  `# Local development only. Do not commit.\n` +
    `SIGNING_PRIVATE_KEY=${privateB64}\n` +
    `ADMIN_SECRET=${adminSecret}\n`,
  'utf8',
);

console.log('Wrote server/.dev.vars (SIGNING_PRIVATE_KEY, ADMIN_SECRET).');
console.log('');
console.log('Public key for the app (AppConfig.shareMusicPublicKey):');
console.log(publicB64);
console.log('');
console.log('Admin secret for resetting keys (also in server/.dev.vars):');
console.log(adminSecret);
console.log('');
console.log('Instance id (keep with the keys, not secret):', randomUUID());
