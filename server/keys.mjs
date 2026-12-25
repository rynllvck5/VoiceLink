// Makes the early-access Share Music keys.
//
// Usage:
//   node keys.mjs generate [count] [firstCount]
//     Writes ../.freebuff/early_keys.csv        (plain keys - keep private)
//            ../.freebuff/kv_seed.json          (hashed keys - upload to KV)
//     Defaults: 75 keys, first 50 marked "first", the rest "reserve".
//   node keys.mjs hash <KEY>
//     Prints the KV key name (SHA-256 hex) for a key.
//
// Plain keys are never written inside this folder or the repo.

import { createHash, randomInt } from 'node:crypto';
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // no I, O, 0, 1
const HERE = dirname(fileURLToPath(import.meta.url));
const PRIVATE_DIR = join(HERE, '..', '.freebuff');

function normalizeKey(raw) {
  return raw.toUpperCase().replace(/[^A-Z0-9]/g, '');
}

function keyHash(key) {
  return createHash('sha256').update(normalizeKey(key)).digest('hex');
}

function group() {
  let out = '';
  for (let i = 0; i < 12; i++) {
    out += ALPHABET[randomInt(ALPHABET.length)];
  }
  return `${out.slice(0, 4)}-${out.slice(4, 8)}-${out.slice(8, 12)}`;
}

function generate(count, firstCount) {
  const seen = new Set();
  const rows = [];
  for (let i = 0; i < count; i++) {
    let key;
    do {
      key = `VL-EARLY-${group()}`;
    } while (seen.has(key));
    seen.add(key);
    const isFirst = i < firstCount;
    rows.push({
      no: i + 1,
      batch: isFirst ? 'first' : 'reserve',
      id: (isFirst ? 'E' : 'R') + String(isFirst ? i + 1 : i - firstCount + 1).padStart(2, '0'),
      key,
    });
  }

  mkdirSync(PRIVATE_DIR, { recursive: true });

  const csv = ['no,batch,id,key']
    .concat(rows.map((r) => `${r.no},${r.batch},${r.id},${r.key}`))
    .join('\n');
  const csvPath = join(PRIVATE_DIR, 'early_keys.csv');
  writeFileSync(csvPath, csv + '\n', 'utf8');

  const seed = rows.map((r) => ({
    key: 'key:' + keyHash(r.key),
    value: JSON.stringify({
      id: r.id,
      batch: r.batch,
      usedBy: null,
      activatedAt: null,
    }),
  }));
  const seedPath = join(PRIVATE_DIR, 'kv_seed.json');
  writeFileSync(seedPath, JSON.stringify(seed, null, 2) + '\n', 'utf8');

  console.log(`Made ${rows.length} keys (${firstCount} first, ${rows.length - firstCount} reserve).`);
  console.log(`Plain keys: ${csvPath}`);
  console.log(`Hashed seed: ${seedPath}`);
}

function recordKey(key) {
  console.log(`Key : ${normalizeKey(key)}`);
  console.log(`Hash: ${keyHash(key)}`);
}

const [command, arg1, arg2] = process.argv.slice(2);
if (command === 'generate') {
  const count = Number.parseInt(arg1 ?? '75', 10);
  const firstCount = Number.parseInt(arg2 ?? '50', 10);
  if (!Number.isInteger(count) || !Number.isInteger(firstCount) || firstCount < 0 || firstCount > count) {
    console.error('Usage: node keys.mjs generate [count] [firstCount]');
    process.exit(1);
  }
  generate(count, firstCount);
} else if (command === 'hash' && arg1) {
  recordKey(arg1);
} else {
  console.error('Usage: node keys.mjs generate [count] [firstCount]');
  console.error('       node keys.mjs hash <KEY>');
  process.exit(1);
}
