/**
 * Solana balances for a wallet (read-only).
 *
 *  GET /sol/balances?address=<pubkey>   { sol, usdc }  (cached 15s)
 *
 * Uses the public mainnet RPC unless SOLANA_RPC is set (a paid RPC is better at scale).
 */
export interface SolEnv {
  SOLANA_RPC?: string;
}

export class SolError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

const SOL = /^[1-9A-HJ-NP-Za-km-z]{32,44}$/;
const USDC_MINT = 'EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v';

async function rpc(method: string, params: unknown[], env: SolEnv): Promise<any> {
  let r: Response;
  try {
    r = await fetch(env.SOLANA_RPC ?? 'https://api.mainnet-beta.solana.com', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }),
    });
  } catch {
    throw new SolError(503, 'Solana is unavailable right now. Try again in a moment.');
  }
  if (r.status === 429) throw new SolError(429, 'Solana is busy. Try again in a few seconds.');
  const j: any = await r.json().catch(() => ({}));
  if (!r.ok || j.error) throw new SolError(502, 'Solana is unavailable right now. Try again in a moment.');
  return j.result;
}

export async function solBalances(address: string, env: SolEnv) {
  if (!SOL.test(address)) throw new SolError(400, 'That Solana address does not look right.');
  const [bal, tokens] = await Promise.all([
    rpc('getBalance', [address], env),
    rpc('getTokenAccountsByOwner', [address, { mint: USDC_MINT }, { encoding: 'jsonParsed' }], env),
  ]);
  const lamports = Number(bal?.value ?? 0);
  const usdc = ((tokens?.value as any[]) ?? []).reduce((s, a) => s + Number(a?.account?.data?.parsed?.info?.tokenAmount?.uiAmount ?? 0), 0);
  return { sol: lamports / 1e9, usdc };
}
