/**
 * Encrypted wallet backups, so a user's Base wallet follows their account
 * across domains, browsers, phones and redeploys.
 *
 * The app encrypts the private key on the device (AES-256-GCM) with a key that
 * only this Worker can derive (HMAC of WALLET_BACKUP_SECRET and the user's uid),
 * and stores the ciphertext here. Backups are never overwritten or deleted:
 * every wallet a user ever had stays restorable.
 *
 * KV:  wallet:bk:<uid>:<address>  -> {address, iv, ct, createdAt}
 *      wallet:primary:<uid>        -> address
 */
export interface BackupEnv {
  KV: KVNamespace;
  WALLET_BACKUP_SECRET?: string;
}

export class BackupError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

const b64 = (buf: ArrayBuffer) => btoa(String.fromCharCode(...new Uint8Array(buf)));
const isAddr = (a: unknown): a is string => typeof a === 'string' && /^0x[0-9a-fA-F]{40}$/.test(a);
const isB64 = (s: unknown, min: number, max: number): s is string =>
  typeof s === 'string' && s.length >= min && s.length <= max && /^[A-Za-z0-9+/=]+$/.test(s);

async function backupKey(uid: string, env: BackupEnv): Promise<string> {
  if (!env.WALLET_BACKUP_SECRET || env.WALLET_BACKUP_SECRET.length < 32) throw new BackupError(503, 'Wallet backup isn’t set up yet.');
  const k = await crypto.subtle.importKey('raw', new TextEncoder().encode(env.WALLET_BACKUP_SECRET), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  return b64(await crypto.subtle.sign('HMAC', k, new TextEncoder().encode(`potfolio-wallet-backup:v1:${uid}`)));
}

export async function getBackups(uid: string, env: BackupEnv) {
  const key = await backupKey(uid, env);
  const list = await env.KV.list({ prefix: `wallet:bk:${uid}:` });
  const wallets: unknown[] = [];
  for (const k of list.keys) {
    const v = await env.KV.get(k.name, 'json');
    if (v) wallets.push(v);
  }
  const primary = await env.KV.get(`wallet:primary:${uid}`);
  return { key, primary, wallets };
}

export async function putBackup(uid: string, body: any, env: BackupEnv) {
  await backupKey(uid, env); // fails early when not configured
  const { address, iv, ct } = body ?? {};
  if (!isAddr(address) || !isB64(iv, 12, 32) || !isB64(ct, 40, 200)) throw new BackupError(400, 'Bad backup');
  const addr = address.toLowerCase();
  const k = `wallet:bk:${uid}:${addr}`;
  if (!(await env.KV.get(k))) await env.KV.put(k, JSON.stringify({ address: addr, iv, ct, createdAt: Date.now() }));
  const pk = `wallet:primary:${uid}`;
  const primary = await env.KV.get(pk);
  // The first wallet becomes primary; later ones only when the user switches to them.
  if (!primary || body.makePrimary === true) await env.KV.put(pk, addr);
  return { ok: true, primary: (!primary || body.makePrimary === true) ? addr : primary };
}
