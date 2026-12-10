/**
 * CoinCircuit (sandbox first): a permanent funding address per user, on Base or Solana.
 *
 *  GET  /coincircuit/status                  { enabled, sandbox }
 *  POST /coincircuit/funding {chain}         { address, chain }  (signed-in users only)
 *  POST /coincircuit/webhook                 delivery receiver (HMAC-SHA256 checked, deduped)
 *
 * Off by default: nothing happens until COINCIRCUIT_API_KEY is set. Use a test key with the sandbox base URL
 * (https://sandbox-api.coincircuit.io, the default here) and a live key with https://api.coincircuit.io.
 *
 * Important: CoinCircuit is a merchant balance. Funds sent to these addresses are credited to Potfolio's
 * CoinCircuit balance, not to the user's own wallet. This module only issues addresses and records
 * deliveries. It does not credit users or pay anything out, and the Paycrest cash-out is untouched.
 * Response shapes below are read defensively because they were not verified against the live sandbox.
 */
export interface CcEnv {
  COINCIRCUIT_API_KEY?: string; // secret: sandbox test key or live key, sent as x-api-key
  COINCIRCUIT_BASE?: string; // default https://sandbox-api.coincircuit.io
  COINCIRCUIT_WEBHOOK_SECRET?: string; // secret: webhook signing secret from the dashboard
}

export class CcError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

const DEFAULT_BASE = 'https://sandbox-api.coincircuit.io';
const CHAINS = new Set(['base', 'solana']);

export const ccEnabled = (env: CcEnv) => !!env.COINCIRCUIT_API_KEY;
export const ccSandbox = (env: CcEnv) => (env.COINCIRCUIT_BASE ?? DEFAULT_BASE).includes('sandbox');

async function cc(method: 'GET' | 'POST', path: string, env: CcEnv, body?: unknown): Promise<any> {
  if (!env.COINCIRCUIT_API_KEY) throw new CcError(503, 'Funding by address is not switched on yet.');
  let r: Response;
  try {
    r = await fetch(`${(env.COINCIRCUIT_BASE ?? DEFAULT_BASE).replace(/\/$/, '')}/api/v1${path}`, {
      method,
      headers: { 'x-api-key': env.COINCIRCUIT_API_KEY, 'content-type': 'application/json', accept: 'application/json' },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
  } catch {
    throw new CcError(503, 'Funding is unavailable right now. Try again in a moment.');
  }
  if (r.status === 429) throw new CcError(429, 'Funding is busy. Try again in a few seconds.');
  const j: any = await r.json().catch(() => ({}));
  if (!r.ok) throw new CcError(r.status === 401 ? 503 : r.status >= 500 ? 503 : 502, 'Funding is unavailable right now. Try again in a moment.');
  return j?.data ?? j;
}

type Saved = { customerId: string; accountId: string; addresses: Record<string, string> };

const findAddress = (d: any, chain: string): string | null => {
  const direct = d?.address ?? d?.details?.address ?? d?.identity?.address;
  if (typeof direct === 'string') return direct;
  const list: any[] = d?.identities ?? d?.items ?? [];
  const hit = list.find((i) => (i?.chain ?? i?.details?.chain) === chain) ?? list[0];
  const a = hit?.address ?? hit?.details?.address;
  return typeof a === 'string' ? a : null;
};

/** One customer + deposit account per user (cached in KV), one static address per chain. */
export async function fundingAddress(uid: string, chain: string, env: CcEnv & { KV: KVNamespace }): Promise<{ address: string; chain: string }> {
  if (!CHAINS.has(chain)) throw new CcError(400, 'Pick Base or Solana.');
  const key = `cc:user:${uid}:${ccSandbox(env) ? 'sbx' : 'live'}`;
  const saved: Saved = JSON.parse((await env.KV.get(key)) ?? 'null') ?? { customerId: '', accountId: '', addresses: {} };
  if (saved.addresses[chain]) return { address: saved.addresses[chain], chain };
  if (!saved.customerId) {
    const c = await cc('POST', '/customers', env, { metadata: { potfolioUser: uid } });
    if (typeof c?.id !== 'string') throw new CcError(502, 'Funding is unavailable right now.');
    saved.customerId = c.id;
  }
  if (!saved.accountId) {
    const a = await cc('POST', '/deposits/accounts', env, { customerId: saved.customerId });
    if (typeof a?.id !== 'string') throw new CcError(502, 'Funding is unavailable right now.');
    saved.accountId = a.id;
  }
  const idn = await cc('POST', `/deposits/accounts/${encodeURIComponent(saved.accountId)}/identities`, env, { type: 'static_deposit_address', chain });
  const address = findAddress(idn, chain);
  if (!address) throw new CcError(502, 'Funding is unavailable right now.');
  saved.addresses[chain] = address;
  await env.KV.put(key, JSON.stringify(saved));
  return { address, chain };
}

const hex = (b: ArrayBuffer) => [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, '0')).join('');

async function hmac(secret: string, msg: string): Promise<string> {
  const k = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  return hex(await crypto.subtle.sign('HMAC', k, new TextEncoder().encode(msg)));
}

function same(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}

/** Verifies and records a delivery once. The exact signed string is not documented, so both
 *  `body` and `timestamp.body` are accepted. Returns false for a bad signature. */
export async function handleCcWebhook(req: Request, raw: string, env: CcEnv & { KV: KVNamespace }): Promise<boolean> {
  const secret = env.COINCIRCUIT_WEBHOOK_SECRET;
  if (!secret) return false;
  const sig = (req.headers.get('x-coincircuit-signature') ?? '').replace(/^sha256=/, '').toLowerCase();
  const ts = req.headers.get('x-coincircuit-timestamp') ?? '';
  const ok = same(sig, await hmac(secret, raw)) || same(sig, await hmac(secret, `${ts}.${raw}`));
  if (!ok) return false;
  const id = req.headers.get('x-coincircuit-delivery-id') ?? '';
  if (id) {
    if (await env.KV.get(`cc:evt:${id}`)) return true; // already handled
    await env.KV.put(`cc:evt:${id}`, JSON.stringify({ event: req.headers.get('x-coincircuit-event'), at: Date.now() }), { expirationTtl: 60 * 60 * 24 * 30 });
  }
  return true;
}
