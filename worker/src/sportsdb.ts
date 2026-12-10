/**
 * Club badges and player photos from TheSportsDB.
 *
 *  GET /clubs/media?name=Arsenal[&players=1]   { badge, players:[{name, photo}] } (cached 24h)
 *  GET /clubs/img?u=<TheSportsDB image url>     the image itself, with CORS headers, so Flutter web can draw it
 *
 * Licensing: the free key (3) is for testing and may not be used in a published app; most artwork is
 * fan-made and third-party badges and photos keep their own rights. Set THESPORTSDB_KEY to a paid key
 * before launch and confirm image rights with TheSportsDB. Without a key this returns nothing and the
 * app keeps its drawn crests and initials.
 */
export interface SdbEnv {
  THESPORTSDB_KEY?: string; // secret: premium key
}

export class SdbError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

const BASE = 'https://www.thesportsdb.com/api/v1/json';
const IMG_HOST = /^https:\/\/(www|r2)\.thesportsdb\.com\/images\//;

async function sdb(path: string, env: SdbEnv, ctx: ExecutionContext): Promise<any> {
  if (!env.THESPORTSDB_KEY) throw new SdbError(503, 'Club images are not set up yet.');
  const url = `${BASE}/${env.THESPORTSDB_KEY}/${path}`;
  const cache = (globalThis as any).caches?.default as Cache | undefined;
  const key = new Request(`https://sdb.cache/${path}`); // the key is never part of the cache key
  if (cache) {
    const hit = await cache.match(key);
    if (hit) return hit.json();
  }
  let r: Response;
  try {
    r = await fetch(url, { headers: { accept: 'application/json' } });
  } catch {
    throw new SdbError(503, 'Club images are unavailable right now.');
  }
  if (!r.ok) throw new SdbError(r.status === 429 ? 429 : 502, 'Club images are unavailable right now.');
  const body: any = await r.json().catch(() => ({}));
  if (cache) ctx.waitUntil(cache.put(key, new Response(JSON.stringify(body), { headers: { 'content-type': 'application/json', 'cache-control': 'public, max-age=86400' } })));
  return body;
}

const proxied = (origin: string, u?: string | null) => (u && IMG_HOST.test(u) ? `${origin}/clubs/img?u=${encodeURIComponent(u)}` : null);

export async function clubMedia(name: string, withPlayers: boolean, origin: string, env: SdbEnv, ctx: ExecutionContext) {
  const n = name.trim().slice(0, 60);
  if (!n) throw new SdbError(400, 'Pick a club first.');
  const found = await sdb(`searchteams.php?t=${encodeURIComponent(n)}`, env, ctx);
  const team = ((found?.teams as any[]) ?? []).find((t) => t.strSport === 'Soccer') ?? found?.teams?.[0];
  if (!team) return { badge: null, players: [] };
  let players: { name: string; photo: string }[] = [];
  if (withPlayers && team.idTeam) {
    const roster = await sdb(`lookup_all_players.php?id=${encodeURIComponent(String(team.idTeam))}`, env, ctx);
    players = ((roster?.player as any[]) ?? [])
      .map((p) => ({ name: String(p.strPlayer ?? ''), photo: proxied(origin, p.strCutout || p.strThumb) }))
      .filter((p): p is { name: string; photo: string } => !!p.name && !!p.photo);
  }
  return { badge: proxied(origin, team.strBadge), players };
}

/** Streams an allow-listed TheSportsDB image. Only that host is reachable, so this is not an open proxy. */
export async function clubImage(u: string): Promise<Response> {
  if (!IMG_HOST.test(u)) throw new SdbError(400, 'That image is not allowed.');
  let r: Response;
  try {
    r = await fetch(u);
  } catch {
    throw new SdbError(503, 'Image unavailable.');
  }
  if (!r.ok || !(r.headers.get('content-type') ?? '').startsWith('image/')) throw new SdbError(404, 'Image not found.');
  return new Response(r.body, { headers: { 'content-type': r.headers.get('content-type')!, 'cache-control': 'public, max-age=604800' } });
}
