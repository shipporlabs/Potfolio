/**
 * CoinGecko market data and on-chain trader data (Analyst plan, pro host).
 *
 *  GET /crypto/markets?ids=bitcoin,solana   prices, 24h change, 7d sparkline (cached 60s)
 *  GET /crypto/chart?id=solana&days=7       price history for one coin (cached 2 min)
 *  GET /traders?network=solana&token=<mint> top traders of a token by realised profit (cached 5 min)
 *  GET /traders/trades?network=&address=    recent buys and sells of one wallet (cached 60s)
 *
 * The API key stays on the Worker (secret COINGECKO_API_KEY); the app never sees it.
 * Wallet-level data is public on-chain activity. Nothing here moves money or signs for anyone.
 */
export interface CgEnv {
  COINGECKO_API_KEY?: string; // secret: Analyst key, sent as x-cg-pro-api-key
  COINGECKO_BASE?: string; // optional override, default https://pro-api.coingecko.com/api/v3
}

export class CgError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

const DEFAULT = 'https://pro-api.coingecko.com/api/v3';
const NETWORKS = new Set(['solana', 'base', 'eth']);
const EVM = /^0x[0-9a-fA-F]{40}$/;
const SOL = /^[1-9A-HJ-NP-Za-km-z]{32,44}$/;
const IDS = /^[a-z0-9-]{1,60}(,[a-z0-9-]{1,60}){0,24}$/;

export async function cg(path: string, ttl: number, env: CgEnv, ctx: ExecutionContext): Promise<any> {
  if (!env.COINGECKO_API_KEY) throw new CgError(503, 'Market data is not set up yet.');
  const url = `${(env.COINGECKO_BASE ?? DEFAULT).replace(/\/$/, '')}${path}`;
  const cache = (globalThis as any).caches?.default as Cache | undefined;
  const key = new Request(url); // the key goes in a header, so it is never part of the cache key
  if (cache) {
    const hit = await cache.match(key);
    if (hit) return hit.json();
  }
  let r: Response;
  try {
    r = await fetch(url, { headers: { accept: 'application/json', 'x-cg-pro-api-key': env.COINGECKO_API_KEY } });
  } catch {
    throw new CgError(503, 'Market data is unavailable right now. Try again in a moment.');
  }
  if (r.status === 429) throw new CgError(429, 'Market data is busy. Try again in a few seconds.');
  if (r.status === 404) throw new CgError(404, 'No data found for that.');
  if (r.status === 400) throw new CgError(400, 'That request was not valid.');
  if (!r.ok) throw new CgError(r.status >= 500 ? 503 : 502, 'Market data is unavailable right now. Try again in a moment.');
  const body: any = await r.json();
  if (cache) {
    ctx.waitUntil(cache.put(key, new Response(JSON.stringify(body), { headers: { 'content-type': 'application/json', 'cache-control': `public, max-age=${ttl}` } })));
  }
  return body;
}

const num = (v: unknown): number | null => {
  const n = typeof v === 'string' ? parseFloat(v) : typeof v === 'number' ? v : NaN;
  return Number.isFinite(n) ? n : null;
};

function checkNetwork(n: string): string {
  if (!NETWORKS.has(n)) throw new CgError(400, 'Pick Solana or Base.');
  return n;
}
function checkAddress(network: string, a: string): string {
  const ok = network === 'solana' ? SOL.test(a) : EVM.test(a);
  if (!ok) throw new CgError(400, 'That address does not look right.');
  return a;
}

export async function cryptoMarkets(idsParam: string, env: CgEnv, ctx: ExecutionContext) {
  const ids = idsParam || 'bitcoin,ethereum,solana,usd-coin';
  if (!IDS.test(ids)) throw new CgError(400, 'Pick coins to show.');
  const rows: any[] = await cg(`/coins/markets?vs_currency=usd&ids=${ids}&sparkline=true&price_change_percentage=24h`, 60, env, ctx);
  const coins = rows
    .map((c) => ({
      id: c.id,
      symbol: String(c.symbol ?? '').toUpperCase(),
      name: c.name,
      image: c.image,
      price: num(c.current_price),
      change24h: num(c.price_change_percentage_24h) ?? 0,
      marketCap: num(c.market_cap),
      spark: ((c.sparkline_in_7d?.price as unknown[]) ?? []).map(num).filter((x): x is number => x !== null),
    }))
    .filter((c) => c.price !== null);
  return { coins, at: Date.now() };
}

export async function cryptoChart(id: string, days: string, env: CgEnv, ctx: ExecutionContext) {
  if (!/^[a-z0-9-]{1,60}$/.test(id)) throw new CgError(400, 'Pick a coin first.');
  const d = ['1', '7', '30', '90', '365'].includes(days) ? days : '7';
  const j = await cg(`/coins/${id}/market_chart?vs_currency=usd&days=${d}`, 120, env, ctx);
  const prices = ((j.prices as [number, number][]) ?? []).filter((p) => Array.isArray(p) && num(p[1]) !== null);
  // keep the payload small: at most ~120 points
  const step = Math.max(1, Math.ceil(prices.length / 120));
  return { id, days: Number(d), points: prices.filter((_, i) => i % step === 0).map((p) => ({ t: p[0], p: p[1] })) };
}

export async function topTraders(network: string, token: string, env: CgEnv, ctx: ExecutionContext) {
  checkNetwork(network);
  // accept a CoinGecko coin id (jupiter-exchange-solana) and look up its contract on that network
  if (!EVM.test(token) && !SOL.test(token) && /^[a-z0-9-]{1,60}$/.test(token)) {
    const coin = await cg(`/coins/${token}?localization=false&tickers=false&market_data=false&community_data=false&developer_data=false`, 3600, env, ctx);
    const addr = coin?.platforms?.[network];
    if (!addr) throw new CgError(404, `That coin has no ${network === 'solana' ? 'Solana' : 'Base'} token.`);
    token = String(addr);
  }
  checkAddress(network, token);
  const j = await cg(`/onchain/networks/${network}/tokens/${token}/top_traders?traders=20&sort=realized_pnl_usd_desc&include_address_label=true`, 300, env, ctx);
  const list: any[] = j?.data?.attributes?.traders ?? [];
  const traders = list
    .map((t) => {
      const buy = num(t.total_buy_usd) ?? 0;
      const sell = num(t.total_sell_usd) ?? 0;
      return {
        address: String(t.address),
        name: t.name ?? t.label ?? null,
        realizedPnl: num(t.realized_pnl_usd) ?? 0,
        unrealizedPnl: num(t.unrealized_pnl_usd),
        buys: Number(t.total_buy_count ?? 0),
        sells: Number(t.total_sell_count ?? 0),
        totalBuyUsd: buy,
        totalSellUsd: sell,
        // profit as a share of what the wallet put in; the API has no win-rate field
        returnPct: buy > 0 ? ((num(t.realized_pnl_usd) ?? 0) / buy) * 100 : null,
        explorer: t.explorer_url ?? null,
      };
    })
    .filter((t) => t.address);
  return { network, token, traders, note: 'Past results. Beta data: wallets may be bots, funds or exchanges.' };
}

export async function walletTrades(network: string, address: string, env: CgEnv, ctx: ExecutionContext) {
  checkNetwork(network);
  checkAddress(network, address);
  const j = await cg(`/onchain/networks/${network}/wallets/${address}/trades?per_page=20`, 60, env, ctx);
  const trades = ((j?.data as any[]) ?? [])
    .map((t) => t.attributes ?? {})
    .filter((a) => a.tx_hash)
    .map((a) => ({
      at: a.block_timestamp,
      kind: a.kind === 'sell' ? 'sell' : 'buy',
      tx: a.tx_hash,
      dex: a.pool_dex ?? null,
      fromToken: a.from_token_address,
      toToken: a.to_token_address,
      fromAmount: num(a.from_token_amount),
      toAmount: num(a.to_token_amount),
      usd: num(a.volume_in_usd),
    }));
  return { network, address, trades };
}
