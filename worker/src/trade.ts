/**
 * Real trading on Base mainnet.
 *
 *  GET  /trade/quote?side=buy|sell&token=0x…&amount=<raw sell amount>&taker=0x…
 *       Firm quote (KyberSwap aggregator; 0x as fallback): an unsigned transaction
 *       the user's own wallet signs. Only Coinbase tokenized stocks <-> USDC.
 *  POST /gas/topup  (auth)  { address }
 *       Sends a tiny amount of ETH for network fees from Potfolio's gas wallet,
 *       so users who only hold USDC can still trade. Rate-limited.
 */
import { createPublicClient, createWalletClient, http, parseEther, isAddress, getAddress } from 'viem';
import { privateKeyToAccount } from 'viem/accounts';
import { base } from 'viem/chains';

export interface TradeEnv {
  KV: KVNamespace;
  ZEROX_API_KEY?: string; // optional fallback, from dashboard.0x.org (tokenized stocks must be enabled by 0x)
  GAS_WALLET_KEY?: string; // secret, 0x… private key of a wallet holding a little ETH on Base
  BASE_RPC_URL?: string; // optional, defaults to https://mainnet.base.org
  SWAP_FEE_BPS?: string; // optional Potfolio fee, e.g. "25" = 0.25%
  FEE_RECIPIENT?: string; // optional address that receives the fee (in USDC)
}

export const USDC_BASE = '0x833589fcd6edb6e08f4c7c32d4f71b54bda02913';
const TOKENIZED = 'https://api.coinbase.com/v1/tokenized-stocks';

// Gas top-up policy: top up below MIN, send TOPUP, at most PER_USER per 30 days and DAILY overall.
const MIN_ETH = parseEther('0.00002');
const TOPUP_ETH = parseEther('0.00005');
const PER_USER = 12;
const DAILY = 300;

export class TradeError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

const rpc = (env: TradeEnv) => env.BASE_RPC_URL || 'https://mainnet.base.org';

/** Contract addresses of Coinbase tokenized stocks, cached for 10 minutes. */
async function tokenAllowlist(env: TradeEnv): Promise<Set<string>> {
  const cached = await env.KV.get('trade:tokens');
  if (cached) return new Set(JSON.parse(cached));
  const r = await fetch(`${TOKENIZED}?page_size=500`);
  if (!r.ok) throw new TradeError(502, 'Couldn’t load the tokenized stock list. Try again.');
  const body: any = await r.json();
  const recs: any[] = Array.isArray(body) ? body : (Object.values(body).find((v) => Array.isArray(v)) as any[]) ?? [];
  const list = recs.map((x) => String(x.contract_address ?? '').toLowerCase()).filter((a) => isAddress(a));
  await env.KV.put('trade:tokens', JSON.stringify(list), { expirationTtl: 600 });
  return new Set(list);
}

const KYBER = 'https://aggregator-api.kyberswap.com/base/api/v1';
const SLIPPAGE_BPS = 100; // 1%

/** Firm quote: KyberSwap first (routes tokenized stocks on Base), 0x as fallback. */
export async function tradeQuote(url: URL, env: TradeEnv) {
  const side = url.searchParams.get('side');
  const token = (url.searchParams.get('token') ?? '').toLowerCase();
  const amount = url.searchParams.get('amount') ?? '';
  const taker = url.searchParams.get('taker') ?? '';
  if (side !== 'buy' && side !== 'sell') throw new TradeError(400, 'side must be buy or sell');
  if (!isAddress(token) || !isAddress(taker)) throw new TradeError(400, 'Bad token or wallet address');
  if (!/^[0-9]{1,40}$/.test(amount) || BigInt(amount) <= 0n) throw new TradeError(400, 'Bad amount');
  if (!(await tokenAllowlist(env)).has(token)) throw new TradeError(400, 'Only tokenized stocks can be traded here.');
  const sellToken = side === 'buy' ? USDC_BASE : token;
  const buyToken = side === 'buy' ? token : USDC_BASE;
  try {
    return await kyberQuote(side, token, sellToken, buyToken, amount, getAddress(taker), env);
  } catch (e) {
    if (env.ZEROX_API_KEY) {
      try {
        return await zeroxQuote(side, token, sellToken, buyToken, amount, getAddress(taker), env);
      } catch {}
    }
    throw e;
  }
}

async function kyberQuote(side: string, token: string, sellToken: string, buyToken: string, amount: string, taker: `0x${string}`, env: TradeEnv) {
  const headers = { 'x-client-id': 'potfolio', 'content-type': 'application/json' };
  const q = new URLSearchParams({ tokenIn: sellToken, tokenOut: buyToken, amountIn: amount });
  const fee = Number(env.SWAP_FEE_BPS ?? '0');
  const takeFee = fee > 0 && env.FEE_RECIPIENT && isAddress(env.FEE_RECIPIENT);
  if (takeFee) {
    q.set('feeAmount', String(Math.min(fee, 100)));
    q.set('isInBps', 'true');
    q.set('chargeFeeBy', side === 'buy' ? 'currency_in' : 'currency_out'); // always in USDC
    q.set('feeReceiver', env.FEE_RECIPIENT!);
  }
  const r = await fetch(`${KYBER}/routes?${q}`, { headers });
  const j: any = await r.json().catch(() => ({}));
  const summary = j?.data?.routeSummary;
  if (!r.ok || !summary) throw new TradeError(409, j?.message ? `No route: ${j.message}` : 'No price for this stock right now. Try a smaller amount or later.');
  const b = await fetch(`${KYBER}/route/build`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ routeSummary: summary, sender: taker, recipient: taker, slippageTolerance: SLIPPAGE_BPS, deadline: Math.floor(Date.now() / 1000) + 600, source: 'potfolio' }),
  });
  const bj: any = await b.json().catch(() => ({}));
  const d = bj?.data;
  if (!b.ok || !d?.data || !d?.routerAddress) throw new TradeError(502, bj?.message ? `Couldn’t build the trade: ${bj.message}` : 'Couldn’t build the trade. Try again.');
  const out = BigInt(d.amountOut ?? summary.amountOut ?? '0');
  const router = String(d.routerAddress).toLowerCase();
  const allowance = await readAllowance(env, sellToken, taker, router);
  const gas = Number(d.gas ?? summary.gas ?? 0);
  const route: string[] = [];
  for (const path of summary.route ?? []) for (const hop of path ?? []) if (hop?.exchange) route.push(String(hop.exchange));
  const feeAmt = takeFee ? (side === 'buy' ? (BigInt(amount) * BigInt(Math.min(fee, 100))) / 10000n : (out * BigInt(Math.min(fee, 100))) / 10000n) : 0n;
  return {
    side,
    token,
    sellToken,
    buyToken,
    sellAmount: String(d.amountIn ?? amount),
    buyAmount: out.toString(),
    minBuyAmount: ((out * BigInt(10000 - SLIPPAGE_BPS)) / 10000n).toString(),
    allowanceSpender: allowance < BigInt(amount) ? router : null,
    balanceIssue: null,
    fees: { integratorFee: feeAmt > 0n ? { amount: feeAmt.toString(), token: USDC_BASE } : null },
    route: [...new Set(route)],
    venue: 'kyberswap',
    transaction: { to: router, data: d.data, value: String(d.transactionValue ?? '0'), gas: gas > 0 ? String(Math.ceil(gas)) : null },
  };
}

async function readAllowance(env: TradeEnv, token: string, owner: string, spender: string): Promise<bigint> {
  try {
    const client = createPublicClient({ chain: base, transport: http(rpc(env)) });
    return await client.readContract({
      address: token as `0x${string}`,
      abi: [{ type: 'function', name: 'allowance', stateMutability: 'view', inputs: [{ name: 'o', type: 'address' }, { name: 's', type: 'address' }], outputs: [{ type: 'uint256' }] }],
      functionName: 'allowance',
      args: [owner as `0x${string}`, spender as `0x${string}`],
    });
  } catch {
    return 0n;
  }
}

async function zeroxQuote(side: string, token: string, sellToken: string, buyToken: string, amount: string, taker: `0x${string}`, env: TradeEnv) {
  const q = new URLSearchParams({ chainId: '8453', sellToken, buyToken, sellAmount: amount, taker, slippageBps: String(SLIPPAGE_BPS) });
  const fee = Number(env.SWAP_FEE_BPS ?? '0');
  if (fee > 0 && env.FEE_RECIPIENT && isAddress(env.FEE_RECIPIENT)) {
    q.set('swapFeeBps', String(Math.min(fee, 100)));
    q.set('swapFeeRecipient', env.FEE_RECIPIENT);
    q.set('swapFeeToken', USDC_BASE);
  }
  const r = await fetch(`https://api.0x.org/swap/allowance-holder/quote?${q}`, { headers: { '0x-api-key': env.ZEROX_API_KEY!, '0x-version': 'v2' } });
  const body: any = await r.json().catch(() => ({}));
  if (!r.ok || body?.liquidityAvailable === false) throw new TradeError(409, 'No price for this stock right now.');
  const tx = body?.transaction ?? {};
  return {
    side,
    token,
    sellToken: body.sellToken,
    buyToken: body.buyToken,
    sellAmount: body.sellAmount,
    buyAmount: body.buyAmount,
    minBuyAmount: body.minBuyAmount,
    allowanceSpender: body?.issues?.allowance?.spender ?? null,
    balanceIssue: body?.issues?.balance ?? null,
    fees: body.fees ?? null,
    route: (body?.route?.fills ?? []).map((f: any) => f.source),
    venue: '0x',
    transaction: { to: tx.to, data: tx.data, value: tx.value ?? '0', gas: tx.gas ?? null },
  };
}

export async function gasTopup(uid: string, body: any, env: TradeEnv) {
  if (!env.GAS_WALLET_KEY) throw new TradeError(503, 'Network fees aren’t covered yet.');
  const address = String(body?.address ?? '');
  if (!isAddress(address)) throw new TradeError(400, 'Bad wallet address');
  const addr = getAddress(address);

  // A user's first wallet is locked to their account, so one account can't fund many wallets.
  const bound = await env.KV.get(`gas:wallet:${uid}`);
  if (bound && bound !== addr) throw new TradeError(403, 'This account is linked to a different wallet.');
  if (!bound) await env.KV.put(`gas:wallet:${uid}`, addr);

  const client = createPublicClient({ chain: base, transport: http(rpc(env)) });
  const bal = await client.getBalance({ address: addr });
  if (bal >= MIN_ETH) return { sent: false, balance: bal.toString() };

  const userKey = `gas:count:${uid}`;
  const used = Number((await env.KV.get(userKey)) ?? '0');
  if (used >= PER_USER) throw new TradeError(429, 'You’ve used your free network fees for now. Add a little ETH on Base to keep trading.');
  const day = `gas:day:${new Date().toISOString().slice(0, 10)}`;
  const today = Number((await env.KV.get(day)) ?? '0');
  if (today >= DAILY) throw new TradeError(429, 'Free network fees are paused for today. Try again tomorrow.');

  const account = privateKeyToAccount(env.GAS_WALLET_KEY.trim() as `0x${string}`);
  const wallet = createWalletClient({ account, chain: base, transport: http(rpc(env)) });
  const hash = await wallet.sendTransaction({ to: addr, value: TOPUP_ETH });
  await env.KV.put(userKey, String(used + 1), { expirationTtl: 60 * 60 * 24 * 30 });
  await env.KV.put(day, String(today + 1), { expirationTtl: 60 * 60 * 48 });
  // Wait so the app's next transaction can use the ETH.
  await client.waitForTransactionReceipt({ hash, timeout: 30_000 }).catch(() => undefined);
  return { sent: true, hash };
}
