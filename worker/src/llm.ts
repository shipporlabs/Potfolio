import type { Env } from './index';

/** Tried in order, so one retired model doesn't take the AI features down.
 *  (llama-3.1-8b-instruct was retired by Cloudflare on 30 May 2026.) */
const MODELS = ['@cf/meta/llama-3.1-8b-instruct-fast', '@cf/zai-org/glm-4.7-flash', '@cf/google/gemma-4-26b-a4b-it'];

export async function llm(env: Env, input: { messages: { role: string; content: string }[]; max_tokens: number; temperature: number }): Promise<string> {
  let last: unknown;
  for (const model of MODELS) {
    try {
      const out: any = await env.AI.run(model as any, input as any);
      // Older models answer in `response`, newer ones in OpenAI-style `choices`.
      const text = String((typeof out === 'string' ? out : out?.response ?? out?.choices?.[0]?.message?.content) ?? '')
        .replace(/<think>[\s\S]*?<\/think>/g, '')
        .trim();
      if (text) return text;
      last = new Error(`${model} returned no text`);
    } catch (e) {
      last = e;
      console.error('AI model failed', model, e);
    }
  }
  throw last instanceof Error ? last : new Error('AI is unavailable right now.');
}
