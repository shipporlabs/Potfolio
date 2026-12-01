/**
 * Football club valuations from the Mirai partner API (read-only, no sign-in).
 *
 *  GET /clubs                  every active club: value, 24h change, sparklines (cached ~5s)
 *  GET /clubs/players?club_id  player ratings for one club (cached ~30s)
 *
 * Mirai blocks browser origins that are not on its allow list, so the app calls this Worker instead.
 */
export interface ClubsEnv {
  MIRAI_URL?: string; // optional override, default https://miraitrade.xyz
}

export class ClubError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

const DEFAULT = 'https://miraitrade.xyz';

async function mirai(path: string, ttl: number, env: ClubsEnv, ctx: ExecutionContext): Promise<any> {
  const url = `${(env.MIRAI_URL ?? DEFAULT).replace(/\/$/, '')}${path}`;
  const cache = (globalThis as any).caches?.default as Cache | undefined;
  const key = new Request(url);
  if (cache) {
    const hit = await cache.match(key);
    if (hit) return hit.json();
  }
  let r: Response;
  try {
    r = await fetch(url, { headers: { accept: 'application/json' } });
  } catch {
    throw new ClubError(503, 'Club values are unavailable right now. Try again in a moment.');
  }
  if (r.status === 429) throw new ClubError(429, 'Club values are busy. Try again in a few seconds.');
  if (!r.ok) throw new ClubError(r.status >= 500 ? 503 : 502, 'Club values are unavailable right now. Try again in a moment.');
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
const nums = (v: unknown): number[] => (Array.isArray(v) ? v.map(num).filter((x): x is number => x !== null) : []);

export async function getClubs(env: ClubsEnv, ctx: ExecutionContext) {
  const [roster, live] = await Promise.all([mirai('/v1/clubs', 3600, env, ctx), mirai('/v1/markets', 5, env, ctx)]);
  const meta = new Map<number, any>((roster.clubs ?? []).map((c: any) => [c.id, c]));
  const clubs = (live.clubs ?? [])
    .map((c: any) => {
      const m = meta.get(c.id) ?? {};
      const value = num(c.current_value);
      if (value === null) return null;
      return {
        id: c.id,
        name: c.name ?? m.name,
        short: m.short_name ?? c.name,
        code: c.short_code ?? m.short_code,
        league: c.league ?? m.league,
        color: m.color ?? '#0052FF',
        value,
        change24h: num(c.change_24h_pct) ?? 0,
        spark: nums(c.sparkline),
        spark7d: nums(c.sparkline_7d),
      };
    })
    .filter(Boolean);
  return { clubs, volume24h: num(live.volume_24h_usd), at: Date.now() };
}

export async function getPlayers(clubId: string, env: ClubsEnv, ctx: ExecutionContext) {
  if (!/^\d{1,6}$/.test(clubId)) throw new ClubError(400, 'Pick a club first.');
  let j: any;
  try {
    j = await mirai(`/v1/players?club_id=${clubId}`, 30, env, ctx);
  } catch (e) {
    throw e;
  }
  const players = (j.players ?? [])
    .filter((p: any) => p.name && typeof p.rating === 'number')
    .map((p: any) => ({ id: p.id, name: p.name, position: p.position, rating: p.rating }))
    .sort((a: any, b: any) => b.rating - a.rating)
    .slice(0, 12);
  return { players };
}
