/**
 * Cash out USDC to a local bank or mobile-money account through Paycrest
 * (https://paycrest.io), an offramp network on Base.
 *
 *  GET  /offramp/institutions?currency=NGN        banks / mobile money providers
 *  POST /offramp/verify   { institution, accountIdentifier }        -> { accountName }
 *  GET  /offramp/rate?amount=10&currency=NGN      -> { rate, receive }
 *  POST /offramp/orders   (auth) { amount, currency, institution, accountIdentifier, accountName, returnAddress }
 *       -> { id, receiveAddress, total, rate, receive, validUntil }   (the app then sends `total` USDC there)
 *  GET  /offramp/orders/:id (auth)                 -> { status }
 */
export interface OfframpEnv {
  KV: KVNamespace;
  PAYCREST_API_KEY?: string; // secret, from https://app.paycrest.io (sender account)
}

export class OfframpError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

const API = 'https://api.paycrest.io/v1';
const CURRENCIES = new Set(['NGN', 'KES', 'GHS', 'UGX', 'TZS', 'MWK']);

async function pc(env: OfframpEnv, path: string, init?: RequestInit) {
  if (!env.PAYCREST_API_KEY) throw new OfframpError(503, 'Cash out to bank isn’t switched on yet.');
  const r = await fetch(`${API}${path}`, {
    ...init,
    headers: { 'API-Key': env.PAYCREST_API_KEY, 'content-type': 'application/json', ...(init?.headers ?? {}) },
  });
  const j: any = await r.json().catch(() => ({}));
  if (!r.ok || (j?.status && j.status !== 'success')) {
    const msg = j?.message ? String(j.message) : '';
    // Until the business check with the payout partner is done, orders are refused.
    if (/kyb|verification/i.test(msg)) throw new OfframpError(503, 'Cash out to bank is coming soon. You can still send to a crypto wallet.');
    throw new OfframpError(r.status >= 500 ? 502 : 400, msg || 'The payout service didn’t respond. Try again.');
  }
  return j?.data;
}

const cur = (v: string | null) => {
  const c = (v ?? 'NGN').toUpperCase();
  if (!CURRENCIES.has(c)) throw new OfframpError(400, 'Unsupported currency');
  return c;
};

export async function institutions(url: URL, env: OfframpEnv) {
  const c = cur(url.searchParams.get('currency'));
  const key = `offramp:inst:${c}`;
  const cached = await env.KV.get(key);
  if (cached) return JSON.parse(cached);
  const data = await pc(env, `/institutions/${c}`);
  const list = (Array.isArray(data) ? data : []).map((i: any) => ({ name: String(i.name), code: String(i.code), type: String(i.type ?? 'bank') }));
  list.sort((a: any, b: any) => a.name.localeCompare(b.name));
  await env.KV.put(key, JSON.stringify({ institutions: list }), { expirationTtl: 60 * 60 * 6 });
  return { institutions: list };
}

export async function verify(body: any, env: OfframpEnv) {
  const institution = String(body?.institution ?? '');
  const accountIdentifier = String(body?.accountIdentifier ?? '').replace(/\s/g, '');
  if (!institution || !/^[0-9+]{6,20}$/.test(accountIdentifier)) throw new OfframpError(400, 'Enter a valid account number.');
  const data = await pc(env, '/verify-account', { method: 'POST', body: JSON.stringify({ institution, accountIdentifier }) });
  const name = typeof data === 'string' ? data : data?.accountName ?? data?.account_name;
  if (!name || String(name).trim().length < 3) throw new OfframpError(400, 'We couldn’t confirm that account. Check the number and bank.');
  return { accountName: String(name) };
}

async function rateFor(env: OfframpEnv, amount: number, currency: string) {
  const data = await pc(env, `/rates/USDC/${amount}/${currency}`);
  const rate = Number(typeof data === 'object' ? data?.rate : data);
  if (!(rate > 0)) throw new OfframpError(502, 'No rate available right now.');
  return rate;
}

export async function rate(url: URL, env: OfframpEnv) {
  const amount = Number(url.searchParams.get('amount') ?? '0');
  if (!(amount >= 0.5 && amount <= 10000)) throw new OfframpError(400, 'Amount must be between $0.50 and $10,000.');
  const c = cur(url.searchParams.get('currency'));
  const r = await rateFor(env, amount, c);
  return { rate: r, receive: Math.floor(amount * r * 100) / 100, currency: c };
}

export async function createOrder(uid: string, body: any, env: OfframpEnv) {
  const amount = Math.floor(Number(body?.amount ?? 0) * 100) / 100;
  if (!(amount >= 0.5 && amount <= 10000)) throw new OfframpError(400, 'Amount must be between $0.50 and $10,000.');
  const currency = cur(body?.currency);
  const institution = String(body?.institution ?? '');
  const accountIdentifier = String(body?.accountIdentifier ?? '').replace(/\s/g, '');
  const accountName = String(body?.accountName ?? '').slice(0, 100);
  const returnAddress = String(body?.returnAddress ?? '');
  if (!institution || !accountIdentifier || !accountName) throw new OfframpError(400, 'Missing bank details.');
  if (!/^0x[0-9a-fA-F]{40}$/.test(returnAddress)) throw new OfframpError(400, 'Bad wallet address.');
  const r = await rateFor(env, amount, currency);
  const reference = `pf_${uid.slice(0, 8)}_${Date.now().toString(36)}`;
  const data = await pc(env, '/sender/orders', {
    method: 'POST',
    body: JSON.stringify({
      amount,
      token: 'USDC',
      network: 'base',
      rate: r,
      recipient: { institution, accountIdentifier, accountName, memo: 'Potfolio cash out' },
      reference,
      returnAddress,
    }),
  });
  const id = String(data?.id ?? '');
  const receiveAddress = String(data?.receiveAddress ?? '');
  if (!id || !/^0x[0-9a-fA-F]{40}$/.test(receiveAddress)) throw new OfframpError(502, 'The payout service returned an incomplete order.');
  const total = amount + Number(data?.senderFee ?? 0) + Number(data?.transactionFee ?? 0);
  await env.KV.put(`offramp:order:${id}`, uid, { expirationTtl: 60 * 60 * 24 * 30 });
  return {
    id,
    receiveAddress,
    amount,
    total: Math.ceil(total * 1e6) / 1e6,
    fee: Math.round((total - amount) * 1e6) / 1e6,
    rate: r,
    receive: Math.floor(amount * r * 100) / 100,
    currency,
    validUntil: data?.validUntil ?? null,
  };
}

export async function orderStatus(uid: string, id: string, env: OfframpEnv) {
  if ((await env.KV.get(`offramp:order:${id}`)) !== uid) throw new OfframpError(404, 'Order not found');
  const data = await pc(env, `/sender/orders/${encodeURIComponent(id)}`);
  return { status: String(data?.status ?? 'pending'), txHash: data?.txHash ?? null };
}
