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
import { createPublicClient, createWalletClient, http, fallback, parseEther, isAddress, getAddress } from 'viem';
import { privateKeyToAccount } from 'viem/accounts';
import { base } from 'viem/chains';

export interface TradeEnv {
  KV: KVNamespace;
  ZEROX_API_KEY?: string; // optional fallback, from dashboard.0x.org (tokenized stocks must be enabled by 0x)
  GAS_WALLET_KEY?: string; // secret, 0x… private key of a wallet holding a little ETH on Base
  BASE_RPC_URL?: string; // optional, defaults to https://mainnet.base.org
  SWAP_FEE_BPS?: string; // optional Potfolio fee, e.g. "25" = 0.25%
  FEE_RECIPIENT?: string; // optional address that receives the fee (in USDC)
  LIFI_API_KEY?: string; // optional, raises LI.FI rate limits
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

// Public Base RPCs rate-limit Cloudflare's shared IPs, so rotate through several.
// Set BASE_RPC_URL (Alchemy, QuickNode, ...) for a dedicated one tried first.
const PUBLIC_RPCS = ['https://base-rpc.publicnode.com', 'https://base.llamarpc.com', 'https://1rpc.io/base', 'https://base.drpc.org', 'https://mainnet.base.org'];
const transport = (env: TradeEnv) =>
  fallback([...(env.BASE_RPC_URL ? [env.BASE_RPC_URL] : []), ...PUBLIC_RPCS].map((u) => http(u, { retryCount: 1, timeout: 10_000 })), { rank: false, retryCount: 1 });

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
  // Try each venue in turn; the first firm route wins. LI.FI aggregates many
  // Base DEXs (Aerodrome, Uniswap, Kyber, 0x…) from its own servers.
  const errors: string[] = [];
  const venues: [string, () => Promise<any>][] = [
    ['kyberswap', () => kyberQuote(side, token, sellToken, buyToken, amount, getAddress(taker), env)],
    ['lifi', () => lifiQuote(side, token, sellToken, buyToken, amount, getAddress(taker), env)],
  ];
  if (env.ZEROX_API_KEY) venues.push(['0x', () => zeroxQuote(side, token, sellToken, buyToken, amount, getAddress(taker), env)]);
  for (const [name, fn] of venues) {
    try {
      return await fn();
    } catch (e: any) {
      errors.push(`${name}: ${e?.message ?? e}`);
    }
  }
  console.log('trade quote failed', side, token, amount, errors.join(' | '));
  throw new TradeError(409, 'No price for this stock right now. Try again in a minute.');
}

/** Raw venue responses for one token, so a failing route can be diagnosed. */
export async function tradeDiag(url: URL, env: TradeEnv) {
  const token = (url.searchParams.get('token') ?? '').toLowerCase();
  const amount = url.searchParams.get('amount') ?? '1000000';
  const taker = url.searchParams.get('taker') ?? '0x0000000000000000000000000000000000000001';
  const allowed = isAddress(token) && (await tokenAllowlist(env)).has(token);
  const out: Record<string, unknown> = { token, allowed };
  const k = await fetch(`${KYBER}/routes?${new URLSearchParams({ tokenIn: USDC_BASE, tokenOut: token, amountIn: amount })}`, { headers: { 'x-client-id': 'potfolio' } });
  out.kyberswap = { status: k.status, body: (await k.text()).slice(0, 600) };
  const l = await fetch(`${LIFI}/quote?${lifiParams(USDC_BASE, token, amount, taker)}`, { headers: lifiHeaders(env) });
  out.lifi = { status: l.status, body: (await l.text()).slice(0, 600) };
  return out;
}

const LIFI = 'https://li.quest/v1';
const lifiHeaders = (env: TradeEnv): Record<string, string> => (env.LIFI_API_KEY ? { 'x-lifi-api-key': env.LIFI_API_KEY } : {});
const lifiParams = (from: string, to: string, amount: string, taker: string) =>
  new URLSearchParams({ fromChain: '8453', toChain: '8453', fromToken: from, toToken: to, fromAmount: amount, fromAddress: taker, slippage: String(SLIPPAGE_BPS / 10000), integrator: 'potfolio', order: 'CHEAPEST' });

async function lifiQuote(side: string, token: string, sellToken: string, buyToken: string, amount: string, taker: `0x${string}`, env: TradeEnv) {
  const r = await fetch(`${LIFI}/quote?${lifiParams(sellToken, buyToken, amount, taker)}`, { headers: lifiHeaders(env) });
  const j: any = await r.json().catch(() => ({}));
  const tx = j?.transactionRequest;
  if (!r.ok || !tx?.to || !tx?.data) throw new TradeError(409, `${r.status} ${j?.message ?? 'no route'}`);
  const est = j.estimate ?? {};
  const spender = String(est.approvalAddress ?? tx.to).toLowerCase();
  const allowance = await readAllowance(env, sellToken, taker, spender);
  const big = (v: any) => (v == null ? null : BigInt(v).toString()); // LI.FI sends hex for value/gas
  const route: string[] = [];
  for (const st of j.includedSteps ?? []) if (st?.toolDetails?.name) route.push(String(st.toolDetails.name));
  if (!route.length && j?.toolDetails?.name) route.push(String(j.toolDetails.name));
  return {
    side,
    token,
    sellToken,
    buyToken,
    sellAmount: String(est.fromAmount ?? amount),
    buyAmount: String(est.toAmount ?? '0'),
    minBuyAmount: String(est.toAmountMin ?? est.toAmount ?? '0'),
    allowanceSpender: allowance < BigInt(amount) ? spender : null,
    balanceIssue: null,
    fees: { integratorFee: null },
    route: [...new Set(route)],
    venue: 'lifi',
    transaction: { to: String(tx.to), data: String(tx.data), value: big(tx.value) ?? '0', gas: big(tx.gasLimit) },
  };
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
  if (!r.ok || !summary) throw new TradeError(409, `${r.status} ${j?.message ?? 'no route'}`);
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
    const client = createPublicClient({ chain: base, transport: transport(env) });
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
  if (!r.ok || body?.liquidityAvailable === false) throw new TradeError(409, `${r.status} ${body?.message ?? 'no liquidity'}`);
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

/** GAS_WALLET_KEY as pasted: tolerate a missing 0x, quotes, spaces and the 66-char (leading 00) form. */
function gasKey(raw: string): `0x${string}` {
  let h = raw.replace(/[\s"'`]/g, '');
  if (/^0x/i.test(h)) h = h.slice(2);
  if (h.length === 66 && h.startsWith('00')) h = h.slice(2);
  if (!/^[0-9a-fA-F]{64}$/.test(h)) throw new TradeError(503, 'Network fees aren’t set up correctly yet (GAS_WALLET_KEY is not a valid private key).');
  return `0x${h.toLowerCase()}`;
}

export async function gasTopup(uid: string, body: any, env: TradeEnv) {
  if (!env.GAS_WALLET_KEY) throw new TradeError(503, 'Network fees aren’t covered yet.');
  const address = String(body?.address ?? '');
  if (!isAddress(address)) throw new TradeError(400, 'Bad wallet address');
  const addr = getAddress(address);

  // A user's first wallet is locked to their account, so one account can't fund many wallets.
  // Wallets saved to the account's backup (switched or restored) count as the user's own.
  const bound = await env.KV.get(`gas:wallet:${uid}`);
  const inBackup = await env.KV.get(`wallet:bk:${uid}:${addr.toLowerCase()}`);
  if (bound && bound !== addr && !inBackup) throw new TradeError(403, 'This account is linked to a different wallet.');
  if (!bound || inBackup) await env.KV.put(`gas:wallet:${uid}`, addr);

  const client = createPublicClient({ chain: base, transport: transport(env) });
  const bal = await client.getBalance({ address: addr });
  if (bal >= MIN_ETH) return { sent: false, balance: bal.toString() };

  const userKey = `gas:count:${uid}`;
  const used = Number((await env.KV.get(userKey)) ?? '0');
  if (used >= PER_USER) throw new TradeError(429, 'You’ve used your free network fees for now. Add a little ETH on Base to keep trading.');
  const day = `gas:day:${new Date().toISOString().slice(0, 10)}`;
  const today = Number((await env.KV.get(day)) ?? '0');
  if (today >= DAILY) throw new TradeError(429, 'Free network fees are paused for today. Try again tomorrow.');

  const account = privateKeyToAccount(gasKey(env.GAS_WALLET_KEY));
  const wallet = createWalletClient({ account, chain: base, transport: transport(env) });
  const gasBal = await client.getBalance({ address: account.address });
  if (gasBal < TOPUP_ETH * 2n) {
    console.log('gas wallet low', account.address, gasBal.toString());
    throw new TradeError(503, 'Free network fees are paused right now. Add a little ETH on Base to your wallet to send, or try again later.');
  }
  const hash = await wallet.sendTransaction({ to: addr, value: TOPUP_ETH });
  await env.KV.put(userKey, String(used + 1), { expirationTtl: 60 * 60 * 24 * 30 });
  await env.KV.put(day, String(today + 1), { expirationTtl: 60 * 60 * 48 });
  // Wait so the app's next transaction can use the ETH.
  await client.waitForTransactionReceipt({ hash, timeout: 30_000 }).catch(() => undefined);
  return { sent: true, hash };
}
