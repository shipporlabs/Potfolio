import type { Env } from './index';
import { cg } from './coingecko';
import US from '../data/stocks_us.json';

type Stock = { symbol: string; name: string; exchange: string; sector: string; domain?: string; td?: string; tdExchange?: string; contract?: string; decimals?: number; price?: number; changePct?: number; priceAt?: string; logo?: string };

const LISTS: Record<string, Stock[]> = { US: US as Stock[] };
const TOKENIZED = 'https://api.coinbase.com/v1/tokenized-stocks';

/** Coinbase tokenized tickers carry a lowercase suffix (AAPLc, older AAPLx).
 *  Strip it so they match the plain exchange ticker in our lists. */
const norm = (t: string) => {
  let x = t.trim();
  if (x.length > 1 && /[a-z]$/.test(x) && /[A-Z]/.test(x.slice(0, -1))) x = x.slice(0, -1);
  return x.toUpperCase().replace(/[^A-Z0-9]/g, '');
};

async function cached<T>(key: string, ttl: number, ctx: ExecutionContext, fn: () => Promise<T>): Promise<T> {
  const cache = caches.default;
  const req = new Request(`https://cache.potfolio/${key}`);
  const hit = await cache.match(req);
  if (hit) return (await hit.json()) as T;
  const data = await fn();
  if (!(Array.isArray(data) && data.length === 0)) ctx.waitUntil(cache.put(req, new Response(JSON.stringify(data), { headers: { 'cache-control': `max-age=${ttl}` } })));
  return data;
}

/** Only stocks that can be bought: Coinbase tokenized stocks on Base. */
export async function getStocks(market: string, env: Env, ctx: ExecutionContext): Promise<Stock[]> {
  if (market !== 'US') return [];
  return cached('tokenized-v2', 180, ctx, async () => withCoinGecko((await mergeTokenized(LISTS.US)).filter((s) => s.contract), env, ctx));
}

/** Adds CoinGecko's on-chain 24h change (and a price where Coinbase has none). Optional: skipped without a key. */
async function withCoinGecko(list: Stock[], env: Env, ctx: ExecutionContext): Promise<Stock[]> {
  if (!env.COINGECKO_API_KEY || !list.length) return list;
  const prices: Record<string, string> = {};
  const changes: Record<string, string> = {};
  for (let i = 0; i < list.length; i += 100) {
    const addresses = list.slice(i, i + 100).map((s) => s.contract).join(',');
    try {
      const j = await cg(`/onchain/simple/networks/base/token_price/${addresses}?include_24hr_price_change=true`, 60, env, ctx);
      for (const [a, v] of Object.entries(j?.data?.attributes?.token_prices ?? {})) prices[a.toLowerCase()] = String(v);
      for (const [a, v] of Object.entries(j?.data?.attributes?.h24_price_change_percentage ?? {})) changes[a.toLowerCase()] = String(v);
    } catch (e) {
      console.error('CoinGecko stock prices', e);
    }
  }
  return list.map((s) => {
    const change = parseFloat(changes[s.contract!] ?? '');
    const price = parseFloat(prices[s.contract!] ?? '');
    return { ...s, price: s.price ?? (price > 0 ? price : undefined), changePct: Number.isFinite(change) ? change : s.changePct };
  });
}

/** Coinbase tokenized stocks on Base: contract + Chainlink reference price. */
async function mergeTokenized(base: Stock[]): Promise<Stock[]> {
  try {
    const r = await fetch(`${TOKENIZED}?page_size=500`);
    if (!r.ok) return base;
    const body: any = await r.json();
    const recs: any[] = Array.isArray(body) ? body : (Object.values(body).find((v) => Array.isArray(v)) as any[]) ?? [];
    const by = new Map<string, any>();
    for (const rec of recs) by.set(norm(String(rec.ticker ?? rec.symbol ?? '')), rec);
    const merged = base.map((s) => {
      const rec = by.get(norm(s.symbol));
      if (!rec) return s;
      const nav = Number(typeof rec.nav_price === 'object' ? rec.nav_price?.value : rec.nav_price);
      return { ...s, contract: String(rec.contract_address ?? '').toLowerCase(), decimals: Number(rec.decimals ?? 18), price: nav > 0 ? nav : s.price, priceAt: rec.nav_price_updated_at, logo: `${TOKENIZED}/images/${rec.symbol ?? s.symbol}` };
    });
    // Tokenized stocks not in our curated list still appear, so the list stays complete.
    const known = new Set(base.map((s) => norm(s.symbol)));
    for (const [t, rec] of by) {
      if (known.has(t) || !rec.contract_address) continue;
      const nav = Number(typeof rec.nav_price === 'object' ? rec.nav_price?.value : rec.nav_price);
      merged.push({ symbol: t, name: String(rec.name ?? t), exchange: 'US', sector: 'other', contract: String(rec.contract_address).toLowerCase(), decimals: Number(rec.decimals ?? 18), price: nav > 0 ? nav : undefined, priceAt: rec.nav_price_updated_at, logo: `${TOKENIZED}/images/${rec.symbol ?? t}` });
    }
    return merged;
  } catch {
    return base;
  }
}

export async function getHistory(symbol: string, market: string, env: Env, ctx: ExecutionContext): Promise<{ points: number[]; reason?: string }> {
  // Daily closes of the token itself, from CoinGecko. Twelve Data is the fallback.
  const contract = env.COINGECKO_API_KEY ? (await getStocks(market, env, ctx)).find((x) => x.symbol === symbol)?.contract : undefined;
  if (contract) {
    try {
      const j = await cg(`/onchain/networks/base/tokens/${contract}/ohlcv/day?limit=30`, 300, env, ctx);
      const points = ((j?.data?.attributes?.ohlcv_list ?? []) as number[][]).slice().sort((a, b) => a[0] - b[0]).map((c) => Number(c[4])).filter((n) => n > 0);
      if (points.length > 1) return { points };
    } catch (e) {
      console.error('CoinGecko stock chart', e);
    }
  }
  if (!env.TWELVE_DATA_KEY) return { points: [], reason: 'no_key' };
  if (!symbol) return { points: [], reason: 'no_data' };
  const s = (LISTS[market] ?? []).find((x) => x.symbol === symbol);
  const u = new URL('https://api.twelvedata.com/time_series');
  u.searchParams.set('symbol', s?.td ?? symbol);
  if (s?.tdExchange) u.searchParams.set('exchange', s.tdExchange);
  u.searchParams.set('interval', '1day');
  u.searchParams.set('outputsize', '30');
  u.searchParams.set('apikey', env.TWELVE_DATA_KEY);
  try {
    const j: any = await (await fetch(u)).json();
    const points = ((j?.values ?? []) as any[]).map((v) => Number(v.close)).filter((n) => n > 0).reverse();
    if (points.length) return { points };
    // Twelve Data's free plan covers US listings; most other exchanges need a paid plan.
    const msg = String(j?.message ?? '');
    const reason = j?.code === 429 ? 'rate_limited' : j?.code === 403 || /available starting with|upgrade|plan/i.test(msg) ? 'plan' : 'no_data';
    return { points, reason };
  } catch {
    return { points: [], reason: 'no_data' };
  }
}
