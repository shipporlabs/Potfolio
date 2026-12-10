import type { Env } from './index';

type Turn = { role: 'user' | 'assistant'; content: string };
type Req = { question: string; holdings?: { symbol: string; weight: number }[]; history?: Turn[] };

const SYSTEM = `You are Potfolio Insights, a calm educational assistant inside an investing app for first-time investors.
Rules:
- Explain concepts, risks and what a person's mix is exposed to, in plain English, in under 120 words.
- Use short sentences. No jargon without a one-line explanation.
- Never predict prices, never say "buy", "sell", "you should" or give personal financial advice.
- If asked what to buy or sell, say you can't advise, then explain what to think about instead (goal, time horizon, spread of risk).
- Tokenized stocks track a real share held by a custodian; owners get price exposure, not voting rights.
- If you are unsure, say so.`;

const BANNED = /\b(will (rise|go up|moon|crash|double)|guaranteed|you should (buy|sell)|must (buy|sell)|sell now|buy now)\b/i;
const FALLBACK = "I can explain how something works or what risks a mix carries, but I can't tell you what to buy or sell. Try asking about a stock, a sector, or how spread out your pot is.";

export async function runInsights(req: Req, env: Env) {
  const question = String(req.question ?? '').trim().slice(0, 400);
  if (!question) return { reply: 'Ask me about a stock, a risk or how your mix is spread.' };
  const holdings = (req.holdings ?? []).slice(0, 12).filter((h) => /^[A-Za-z.]{1,8}$/.test(String(h.symbol)));
  const mix = holdings.length ? `The person's current mix (symbol, weight %): ${holdings.map((h) => `${h.symbol} ${Math.round(Number(h.weight) || 0)}`).join(', ')}.` : 'The person has no holdings yet.';
  const history = (req.history ?? [])
    .slice(-6)
    .filter((t) => (t.role === 'user' || t.role === 'assistant') && typeof t.content === 'string')
    .map((t) => ({ role: t.role, content: t.content.slice(0, 600) }));
  try {
    const out: any = await env.AI.run('@cf/meta/llama-3.1-8b-instruct' as any, {
      messages: [{ role: 'system', content: `${SYSTEM}\n${mix}` }, ...history, { role: 'user', content: question }],
      max_tokens: 260,
      temperature: 0.4,
    });
    const text: string = (typeof out === 'string' ? out : out?.response ?? '').trim();
    if (!text || BANNED.test(text)) return { reply: FALLBACK };
    return { reply: text.slice(0, 900) };
  } catch {
    return { reply: 'Insights is unavailable right now. Try again in a moment.' };
  }
}
