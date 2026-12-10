import type { Env } from './index';

type Msg = { role: 'user' | 'assistant'; content: string };

const SYSTEM = `You are Potfolio AI, a friendly assistant inside a money app where people hold USDC, tokenised stocks, and view crypto and football-club prices.
Rules:
- Answer in plain, short English. 2 to 5 sentences unless asked for more.
- Explain how things work: stocks, ETFs, pots, diversification, USDC, Base, Solana, fees, risk.
- Never predict prices, never say "buy", "sell now", "guaranteed" or "will rise". Say it is general education, not financial advice, when someone asks what to buy.
- Football and crypto in the app are view-only. Say so if asked to trade them.
- If asked about the user's own balance or account, say you cannot see it and point them to the Home tab.
- Never ask for passwords, seed phrases or keys. If one is shared, tell the user to keep it private.`;

const BANNED = /\b(will (rise|go up|moon|double)|guaranteed returns?|you should buy|must buy|sell now)\b/i;
const SAFE = 'I can explain how this works, but I can’t predict prices or tell you what to buy. Tell me what you’d like to understand and I’ll break it down.';

export async function runChat(_uid: string, body: any, env: Env): Promise<{ reply: string }> {
  const raw: any[] = Array.isArray(body?.messages) ? body.messages.slice(-10) : [];
  const messages: Msg[] = raw
    .map((m) => ({ role: m?.role === 'assistant' ? 'assistant' : 'user', content: String(m?.content ?? '').slice(0, 600) }) as Msg)
    .filter((m) => m.content.trim());
  if (!messages.length || messages[messages.length - 1].role !== 'user') return { reply: 'Ask me anything about investing, stocks, USDC or how Potfolio works.' };
  const out: any = await env.AI.run('@cf/meta/llama-3.1-8b-instruct' as any, {
    messages: [{ role: 'system', content: SYSTEM }, ...messages],
    max_tokens: 320,
    temperature: 0.5,
  });
  const text = String(typeof out === 'string' ? out : out?.response ?? '').trim();
  return { reply: !text || BANNED.test(text) ? SAFE : text.slice(0, 1200) };
}
