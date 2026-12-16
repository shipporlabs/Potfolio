/**
 * Potfolio API — Cloudflare Worker (free plan friendly).
 *
 *  GET  /stocks?market=US|NG|EU|UK|KE   stock lists (+ live prices where available)
 *  GET  /history?symbol=&market=        daily closes (needs TWELVE_DATA_KEY)
 *  GET  /logo?u=<image url>              logo proxy with CORS, so Flutter web can draw it
 *  GET  /logo/s?sym=&d=&m=               best logo for a ticker (several sources, cached)
 *  POST /share               (auth)      save a public read-only pot snapshot, returns { id }
 *  GET  /share/:id                       read a shared pot snapshot
 *  POST /insights                        educational AI answers about stocks and the person's mix (no advice)
 *  POST /ai/chat {messages}              Ask Potfolio AI (education only, signed-in users)
 *  POST /guardian                        AI allocation via Workers AI, validated
 *  POST /checkout/sessions   (auth)      create a Light checkout session (signed)
 *  GET  /checkout/view/:secret           proxy Light public checkout view
 *  POST /checkout/pay/:secret            proxy Light public checkout pay
 *  POST /webhooks/light                  credit balances on checkout_session.completed
 *  GET  /balance             (auth)      USDC credited to the signed-in user
 *  GET  /trade/quote                     0x quote to buy/sell a tokenized stock with USDC (Base mainnet)
 *  POST /gas/topup           (auth)      tiny ETH top-up so USDC-only wallets can pay network fees
 *  /offramp/*                            cash out USDC to bank / mobile money via Paycrest (see offramp.ts)
 *  GET  /clubs, /clubs/players?club_id=  football club valuations (Mirai, read-only)
 *  GET /coincircuit/status, POST /coincircuit/funding|webhook   CoinCircuit funding addresses (sandbox first, off until COINCIRCUIT_API_KEY is set)
 *  GET  /clubs/media, /clubs/img          club badges and player photos (TheSportsDB, secret THESPORTSDB_KEY)
 *  GET  /crypto/markets, /crypto/chart   CoinGecko prices and charts (secret COINGECKO_API_KEY)
 *  GET  /traders, /traders/trades        top on-chain traders of a token and a wallet's recent trades (CoinGecko)
 *  GET|POST /wallet/backup                encrypted wallet backups per account (see wallet_backup.ts)
 */
import { verifyFirebaseUser } from './auth';
import { lightFetch, lightPublic } from './light';
import { getStocks, getHistory } from './stocks';
import { runGuardian } from './guardian';
import { runChat } from './chat';
import { runInsights } from './insights';
import { tradeQuote, tradeDiag, gasTopup, TradeError, type TradeEnv } from './trade';
import { cryptoMarkets, cryptoChart, topTraders, walletTrades, CgError, type CgEnv } from './coingecko';
import { getClubs, getPlayers, ClubError, type ClubsEnv } from './clubs';
import { ccEnabled, ccSandbox, createCheckout, checkoutStatus, fundingAddress, handleCcWebhook, CcError, type CcEnv } from './coincircuit';
import { solBalances, SolError, type SolEnv } from './solana';
import { clubMedia, clubImage, SdbError, type SdbEnv } from './sportsdb';
import { getBackups, putBackup, BackupError, type BackupEnv } from './wallet_backup';
import { institutions, verify, rate as offrampRate, createOrder, orderStatus, OfframpError, type OfframpEnv } from './offramp';

export interface Env extends TradeEnv, OfframpEnv, BackupEnv, ClubsEnv, CgEnv, SdbEnv, CcEnv, SolEnv {
  AI: Ai;
  KV: KVNamespace;
  FIREBASE_PROJECT_ID: string;
  LIGHT_BASE_URL: string; // https://sandbox.sendlight.xyz or https://live.sendlight.xyz
  LIGHT_API_KEY: string; // secret: lk_test_… / lk_live_…
  LIGHT_SIGNING_KEY: string; // secret: Ed25519 private key, PEM (PKCS#8)
  TWELVE_DATA_KEY?: string; // optional secret for non-US prices and charts
  ALLOWED_ORIGINS?: string; // comma separated, '*' by default
}

const json = (data: unknown, status = 200, extra: HeadersInit = {}) =>
  new Response(JSON.stringify(data), { status, headers: { 'content-type': 'application/json', ...extra } });

function cors(req: Request, env: Env): Record<string, string> {
  const origin = req.headers.get('origin') ?? '*';
  const allowed = (env.ALLOWED_ORIGINS ?? '*').split(',').map((s) => s.trim());
  const ok = allowed.includes('*') || allowed.includes(origin);
  return {
    'access-control-allow-origin': ok ? origin : allowed[0],
    'access-control-allow-methods': 'GET,POST,OPTIONS',
    'access-control-allow-headers': 'content-type,authorization',
    'access-control-max-age': '86400',
    vary: 'origin',
  };
}

async function requireUser(req: Request, env: Env): Promise<string> {
  return (await requireAccount(req, env)).uid;
}

async function requireAccount(req: Request, env: Env): Promise<{ uid: string; email?: string }> {
  const h = req.headers.get('authorization') ?? '';
  const token = h.startsWith('Bearer ') ? h.slice(7) : '';
  if (!token) throw new HttpError(401, 'Sign in required');
  try {
    return await verifyFirebaseUser(token, env.FIREBASE_PROJECT_ID);
  } catch {
    throw new HttpError(401, 'Invalid session');
  }
}

const LOGO_HOSTS = ['api.coinbase.com', 'www.google.com', 'icons.duckduckgo.com', 'financialmodelingprep.com', 'assets.parqet.com', 'logo.clearbit.com'];

/** Fetches a company logo server-side and returns it with CORS headers, cached for a week.
 *  Only a few known image hosts are allowed, so this can't be used as an open proxy. */
async function fetchLogo(target: string): Promise<{ buf: ArrayBuffer; type: string } | null> {
  let u: URL;
  try {
    u = new URL(target);
  } catch {
    return null;
  }
  if (u.protocol !== 'https:' || !LOGO_HOSTS.includes(u.hostname)) return null;
  try {
    let r = await fetch(u.toString(), { headers: { accept: 'image/*,application/json', 'user-agent': 'Mozilla/5.0 Potfolio' }, cf: { cacheTtl: 604800 } } as RequestInit);
    let type = r.headers.get('content-type') ?? '';
    if (r.ok && type.includes('json')) {
      // Some image endpoints answer with JSON that points at the real file.
      const j: any = await r.json().catch(() => ({}));
      const next = j?.url ?? j?.image_url ?? j?.data?.url ?? j?.data?.image_url;
      if (typeof next !== 'string' || !next.startsWith('https://')) return null;
      r = await fetch(next, { headers: { accept: 'image/*' }, cf: { cacheTtl: 604800 } } as RequestInit);
      type = r.headers.get('content-type') ?? '';
    }
    if (!r.ok || !type.startsWith('image/')) return null;
    const buf = await r.arrayBuffer();
    if (buf.byteLength < 200) return null; // blank / placeholder pixels
    return { buf, type };
  } catch {
    return null;
  }
}

/** Tries each source in order and returns the first real image, cached for 30 days. */
async function logoResponse(cacheId: string, sources: string[], ctx: ExecutionContext): Promise<Response> {
  const cache = caches.default;
  const key = new Request(`https://cache.potfolio/logo2/${encodeURIComponent(cacheId)}`);
  const hit = await cache.match(key);
  if (hit) return new Response(hit.body, hit);
  for (const src of sources) {
    const got = await fetchLogo(src);
    if (!got) continue;
    const out = new Response(got.buf, { headers: { 'content-type': got.type, 'cache-control': 'public, max-age=2592000, immutable' } });
    ctx.waitUntil(cache.put(key, out.clone()));
    return out;
  }
  throw new HttpError(404, 'Logo not found');
}

/** Logo sources for a ticker: issuer image, then stock-logo CDNs (US), then the company site icon. */
function logoSources(sym: string, domain: string, market: string, first?: string): string[] {
  const t = sym.toUpperCase().replace(/[^A-Z0-9.]/g, '');
  const d = domain.toLowerCase().replace(/[^a-z0-9.-]/g, '');
  const out: string[] = [];
  if (first) out.push(first);
  if (t && market === 'US') {
    out.push(`https://financialmodelingprep.com/image-stock/${t}.png`);
    out.push(`https://assets.parqet.com/logos/symbol/${t}?format=png`);
  }
  if (d) {
    out.push(`https://logo.clearbit.com/${d}`);
    out.push(`https://www.google.com/s2/favicons?domain=${d}&sz=128`);
  }
  return out;
}

async function proxyLogo(target: string, ctx: ExecutionContext): Promise<Response> {
  // Old links point at Coinbase's image endpoint; fall back to the ticker's other sources.
  const m = /api\.coinbase\.com\/v1\/tokenized-stocks\/images\/([A-Za-z0-9.]+)/.exec(target);
  const sym = m ? m[1].replace(/[a-z]$/, '') : '';
  return logoResponse(target, sym ? logoSources(sym, '', 'US', target) : [target], ctx);
}

/** Short, unguessable id for share links. */
function shareId(): string {
  const a = 'abcdefghijkmnopqrstuvwxyz23456789';
  const b = crypto.getRandomValues(new Uint8Array(10));
  return [...b].map((x) => a[x % a.length]).join('');
}

/** Keep only the fields the public page shows, with sane limits. Amounts only when the owner chose to show them. */
function cleanShare(b: any) {
  const str = (v: unknown, n: number) => (typeof v === 'string' ? v.slice(0, n) : undefined);
  const num = (v: unknown) => (typeof v === 'number' && Number.isFinite(v) ? Math.round(v * 100) / 100 : undefined);
  const show = b?.showAmounts === true;
  const allocations = (Array.isArray(b?.allocations) ? b.allocations : []).slice(0, 10).map((a: any) => ({
    symbol: str(a?.symbol, 12) ?? '',
    name: str(a?.name, 60) ?? '',
    weight: Math.max(0, Math.min(100, Math.round(Number(a?.weight) || 0))),
    logo: typeof a?.logo === 'string' && a.logo.startsWith('https://') ? a.logo.slice(0, 500) : undefined,
  }));
  const progress = num(b?.progress);
  return {
    name: str(b?.name, 60) ?? 'My pot',
    goal: str(b?.goal, 30),
    template: str(b?.template, 20),
    frequency: b?.frequency === 'weekly' ? 'weekly' : b?.frequency === 'monthly' ? 'monthly' : undefined,
    targetDate: str(b?.targetDate, 40),
    createdAt: str(b?.createdAt, 40),
    progress: progress === undefined ? undefined : Math.max(0, Math.min(1, progress)),
    reached: b?.reached === true,
    showAmounts: show,
    target: show ? num(b?.target) : undefined,
    invested: show ? num(b?.invested) : undefined,
    perPeriod: show ? num(b?.perPeriod) : undefined,
    value: show ? num(b?.value) : undefined,
    allocations,
  };
}

class HttpError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

export default {
  async fetch(req: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
    const c = cors(req, env);
    if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: c });
    const url = new URL(req.url);
    const p = url.pathname;
    try {
      let res: Response;
      if (req.method === 'GET' && p === '/stocks') {
        res = json({ stocks: await getStocks((url.searchParams.get('market') ?? 'US').toUpperCase(), env, ctx) });
      } else if (req.method === 'GET' && p === '/history') {
        res = json(await getHistory(url.searchParams.get('symbol') ?? '', (url.searchParams.get('market') ?? 'US').toUpperCase(), env, ctx), 200, { 'cache-control': 'public, max-age=900' });
      } else if (req.method === 'GET' && p === '/logo') {
        res = await proxyLogo(url.searchParams.get('u') ?? '', ctx);
      } else if (req.method === 'GET' && p === '/logo/s') {
        const sym = url.searchParams.get('sym') ?? '';
        const d = url.searchParams.get('d') ?? '';
        const mk = (url.searchParams.get('m') ?? 'US').toUpperCase();
        const first = url.searchParams.get('u') ?? undefined;
        res = await logoResponse(`${mk}:${sym}:${d}`, logoSources(sym, d, mk, first), ctx);
      } else if (req.method === 'POST' && p === '/share') {
        const uid = await requireUser(req, env);
        const snap = cleanShare(await req.json());
        const id = shareId();
        await env.KV.put(`share:${id}`, JSON.stringify({ ...snap, owner: uid, sharedAt: new Date().toISOString() }), { expirationTtl: 60 * 60 * 24 * 180 });
        res = json({ id });
      } else if (req.method === 'GET' && p.startsWith('/share/')) {
        const id = p.split('/').pop() ?? '';
        const raw = /^[a-z0-9]{6,16}$/.test(id) ? await env.KV.get(`share:${id}`) : null;
        if (!raw) throw new HttpError(404, 'This pot isn’t shared any more.');
        const { owner, ...pub } = JSON.parse(raw);
        res = json(pub, 200, { 'cache-control': 'public, max-age=60' });
      } else if (req.method === 'POST' && p === '/insights') {
        res = json(await runInsights(await req.json(), env));
      } else if (req.method === 'POST' && p === '/guardian') {
        res = json(await runGuardian(await req.json(), env));
      } else if (req.method === 'POST' && p === '/checkout/sessions') {
        const uid = await requireUser(req, env);
        const { amountUsd } = (await req.json()) as { amountUsd: number };
        if (!(amountUsd >= 1 && amountUsd <= 10000)) throw new HttpError(400, 'Amount must be between $1 and $10,000');
        // Short, unique reference (Light requires it unique per checkout); the uid is kept in KV.
        const reference = `pf_${crypto.randomUUID().replace(/-/g, '')}`;
        const session = (await lightFetch(env, 'POST', '/v1/checkout_sessions', {
          receive: { currency: 'USDC', amount: String(Math.round(amountUsd * 1e6)) },
          reference,
        })) as { id: string; client_secret: string };
        await env.KV.put(`session:${session.id}`, JSON.stringify({ uid, amountUsd, reference }), { expirationTtl: 60 * 60 * 24 * 30 });
        await env.KV.put(`ref:${reference}`, uid, { expirationTtl: 60 * 60 * 24 * 30 });
        res = json({ id: session.id, clientSecret: session.client_secret });
      } else if (req.method === 'GET' && p.startsWith('/checkout/view/')) {
        res = json(await lightPublic(env, 'GET', `/v1/checkout/${encodeURIComponent(p.split('/').pop()!)}`));
      } else if (req.method === 'POST' && p.startsWith('/checkout/pay/')) {
        res = json(await lightPublic(env, 'POST', `/v1/checkout/${encodeURIComponent(p.split('/').pop()!)}/pay`, await req.json()));
      } else if (req.method === 'POST' && p === '/webhooks/light') {
        ctx.waitUntil(handleWebhook(await req.json(), env));
        res = json({ received: true });
      } else if (req.method === 'GET' && p === '/balance') {
        const uid = await requireUser(req, env);
        const micro = Number((await env.KV.get(`bal:${uid}`)) ?? '0');
        res = json({ usdc: micro / 1e6 });
      } else if (req.method === 'GET' && p === '/trade/quote') {
        res = json(await tradeQuote(url, env), 200, { 'cache-control': 'no-store' });
      } else if (req.method === 'GET' && p === '/trade/diag') {
        res = json(await tradeDiag(url, env), 200, { 'cache-control': 'no-store' });
      } else if (req.method === 'POST' && p === '/gas/topup') {
        const uid = await requireUser(req, env);
        res = json(await gasTopup(uid, await req.json(), env));
      } else if (req.method === 'GET' && p === '/clubs') {
        res = json(await getClubs(env, ctx), 200, { 'cache-control': 'public, max-age=5' });
      } else if (req.method === 'GET' && p === '/clubs/players') {
        res = json(await getPlayers(url.searchParams.get('club_id') ?? '', env, ctx), 200, { 'cache-control': 'public, max-age=30' });
      } else if (req.method === 'GET' && p === '/sol/balances') {
        res = json(await solBalances(url.searchParams.get('address') ?? '', env), 200, { 'cache-control': 'public, max-age=15' });
      } else if (req.method === 'GET' && p === '/coincircuit/status') {
        res = json({ enabled: ccEnabled(env), sandbox: ccSandbox(env) }, 200, { 'cache-control': 'public, max-age=60' });
      } else if (req.method === 'POST' && p === '/coincircuit/funding') {
        const { uid, email } = await requireAccount(req, env);
        const { chain } = (await req.json()) as { chain?: string };
        res = json(await fundingAddress(uid, email, String(chain ?? ''), env), 200, { 'cache-control': 'no-store' });
      } else if (req.method === 'POST' && p === '/coincircuit/checkout') {
        const { uid, email } = await requireAccount(req, env);
        const { amountUsd, note } = (await req.json()) as { amountUsd?: number; note?: string };
        res = json(await createCheckout(uid, email, Number(amountUsd), String(note ?? ''), env), 200, { 'cache-control': 'no-store' });
      } else if (req.method === 'GET' && p.startsWith('/coincircuit/checkout/')) {
        const uid = await requireUser(req, env);
        res = json(await checkoutStatus(uid, p.split('/').pop() ?? '', env), 200, { 'cache-control': 'no-store' });
      } else if (req.method === 'POST' && p === '/ai/chat') {
        const uid = await requireUser(req, env);
        res = json(await runChat(uid, await req.json(), env), 200, { 'cache-control': 'no-store' });
      } else if (req.method === 'POST' && p === '/coincircuit/webhook') {
        const raw = await req.text();
        if (!(await handleCcWebhook(req, raw, env))) throw new HttpError(401, 'Bad signature');
        res = json({ ok: true });
      } else if (req.method === 'GET' && p === '/clubs/media') {
        res = json(await clubMedia(url.searchParams.get('name') ?? '', url.searchParams.get('players') === '1', url.origin, env, ctx), 200, { 'cache-control': 'public, max-age=3600' });
      } else if (req.method === 'GET' && p === '/clubs/img') {
        res = await clubImage(url.searchParams.get('u') ?? '');
      } else if (req.method === 'GET' && p === '/crypto/markets') {
        res = json(await cryptoMarkets(url.searchParams.get('ids') ?? '', env, ctx), 200, { 'cache-control': 'public, max-age=60' });
      } else if (req.method === 'GET' && p === '/crypto/chart') {
        res = json(await cryptoChart(url.searchParams.get('id') ?? '', url.searchParams.get('days') ?? '7', env, ctx), 200, { 'cache-control': 'public, max-age=120' });
      } else if (req.method === 'GET' && p === '/traders') {
        res = json(await topTraders(url.searchParams.get('network') ?? 'solana', url.searchParams.get('token') ?? '', env, ctx), 200, { 'cache-control': 'public, max-age=300' });
      } else if (req.method === 'GET' && p === '/traders/trades') {
        res = json(await walletTrades(url.searchParams.get('network') ?? 'solana', url.searchParams.get('address') ?? '', env, ctx), 200, { 'cache-control': 'public, max-age=60' });
      } else if (req.method === 'GET' && p === '/wallet/backup') {
        const uid = await requireUser(req, env);
        res = json(await getBackups(uid, env), 200, { 'cache-control': 'no-store' });
      } else if (req.method === 'POST' && p === '/wallet/backup') {
        const uid = await requireUser(req, env);
        res = json(await putBackup(uid, await req.json(), env), 200, { 'cache-control': 'no-store' });
      } else if (req.method === 'GET' && p === '/offramp/institutions') {
        res = json(await institutions(url, env));
      } else if (req.method === 'POST' && p === '/offramp/verify') {
        await requireUser(req, env);
        res = json(await verify(await req.json(), env));
      } else if (req.method === 'GET' && p === '/offramp/rate') {
        res = json(await offrampRate(url, env), 200, { 'cache-control': 'no-store' });
      } else if (req.method === 'POST' && p === '/offramp/orders') {
        const uid = await requireUser(req, env);
        res = json(await createOrder(uid, await req.json(), env));
      } else if (req.method === 'GET' && p.startsWith('/offramp/orders/')) {
        const uid = await requireUser(req, env);
        res = json(await orderStatus(uid, decodeURIComponent(p.slice('/offramp/orders/'.length)), env), 200, { 'cache-control': 'no-store' });
      } else if (p === '/' || p === '/health') {
        res = json({ ok: true, service: 'potfolio-api' });
      } else {
        throw new HttpError(404, 'Not found');
      }
      Object.entries(c).forEach(([k, v]) => res.headers.set(k, v));
      return res;
    } catch (e) {
      const status = e instanceof HttpError || e instanceof TradeError || e instanceof OfframpError || e instanceof BackupError || e instanceof ClubError || e instanceof CgError || e instanceof SdbError || e instanceof SolError || e instanceof CcError ? e.status : 500;
      const message = e instanceof Error ? e.message : 'Server error';
      return json({ error: message }, status, c);
    }
  },
};

/**
 * Light webhooks: never trust the payload alone. Re-read the session from
 * Light with our API key, then credit once per session (idempotent).
 */
async function handleWebhook(body: any, env: Env) {
  const type: string = body?.type ?? '';
  if (type !== 'checkout_session.completed') return;
  const obj = body?.data?.object ?? body?.data ?? {};
  const id: string | undefined = obj?.id ?? obj?.checkout_session ?? body?.checkout_session;
  if (!id) return;
  if (await env.KV.get(`credited:${id}`)) return;
  const session = (await lightFetch(env, 'GET', `/v1/checkout_sessions/${encodeURIComponent(id)}`)) as any;
  if (session?.status !== 'completed') return;
  const meta = await env.KV.get(`session:${id}`);
  const ref = String(session?.reference ?? '');
  const uid = meta ? JSON.parse(meta).uid : ((await env.KV.get(`ref:${ref}`)) ?? (ref.includes(':') ? ref.split(':')[0] : ''));
  if (!uid) return;
  const micro = Number(session?.receive?.amount ?? 0);
  const prev = Number((await env.KV.get(`bal:${uid}`)) ?? '0');
  await env.KV.put(`bal:${uid}`, String(prev + micro));
  await env.KV.put(`credited:${id}`, '1');
}
