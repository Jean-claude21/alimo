// Exploitation (spec 027) : interrupteurs par fonctionnalité, compteurs anonymes, erreurs de l'app,
// indicateurs pour l'équipe. Aucune donnée personnelle : ni personne, ni foyer, ni adresse IP.
import { timingSafeEqual } from "node:crypto";
import { Hono } from "hono";
import type pg from "pg";
import { z } from "zod";

const telemetrySchema = z.object({
  events: z
    .array(z.object({ name: z.string().regex(/^[a-z0-9_.]{2,40}$/), count: z.number().int().min(1).max(1000), day: z.string().regex(/^\d{4}-\d{2}-\d{2}$/) }))
    .max(60)
    .default([]),
  errors: z
    .array(
      z.object({
        kind: z.string().max(60),
        message: z.string().max(500),
        place: z.string().max(200).default(""),
        version: z.string().max(40).default(""),
        platform: z.string().max(20).default(""),
      }),
    )
    .max(10)
    .default([]),
});

/** Retire d'un message d'erreur ce qui pourrait identifier quelqu'un (adresse, jeton, nombres longs). */
export function scrub(s: string) {
  return s
    .replace(/[\w.+-]+@[\w-]+\.[\w.]+/g, "<email>")
    .replace(/eyJ[\w-]+\.[\w-]+\.[\w-]+/g, "<jeton>")
    .replace(/\b\d{6,}\b/g, "<n>")
    .slice(0, 500);
}

export function sameSecret(a: string, b: string) {
  const x = Buffer.from(a);
  const y = Buffer.from(b);
  return x.length === y.length && timingSafeEqual(x, y);
}

/** Ce qui est effacé, et au bout de combien de temps. */
export const RETENTION: Array<[string, string]> = [
  ["errors", "delete from ops.errors where at < now() - interval '90 days'"],
  ["events", "delete from ops.events where day < current_date - 400"],
  ["state_log", "delete from household.state_log where at < now() - interval '12 months'"],
  ["invitations", "delete from household.invitations where expires_at < now() - interval '30 days'"],
  ["access_tokens", "delete from household.access_tokens where coalesce(revoked_at, expires_at) < now() - interval '30 days'"],
  ["price_observations", "delete from market.price_observations where observed_on < current_date - interval '24 months'"],
];

/** Efface ce qui dépasse sa durée de conservation ; renvoie les lignes effacées par table. */
export async function runRetention(pool: pg.Pool) {
  const out: Record<string, number> = {};
  for (const [name, sql] of RETENTION) out[name] = (await pool.query(sql)).rowCount ?? 0;
  return out;
}

/**
 * Purge quotidienne à 4 h pile (heure du serveur), vérifiée à chaque heure pile : la règle
 * d'exploitation n'admet que des tâches au plus horaires, calées sur l'heure.
 */
export function scheduleRetention(pool: pg.Pool, hour = 4) {
  const tick = () => {
    const now = new Date();
    if (now.getHours() === hour) {
      runRetention(pool)
        .then((n) => console.log(`conservation : ${JSON.stringify(n)}`))
        .catch((e: unknown) => console.error("conservation :", e instanceof Error ? e.message : e));
    }
    const next = new Date(now);
    next.setHours(now.getHours() + 1, 0, 0, 0);
    setTimeout(tick, next.getTime() - now.getTime()).unref();
  };
  const first = new Date();
  first.setHours(first.getHours() + 1, 0, 0, 0);
  setTimeout(tick, first.getTime() - Date.now()).unref();
}

export function opsRoutes(pool: pg.Pool | undefined, opsToken?: string) {
  const app = new Hono();
  let cache: { at: number; flags: Record<string, boolean> } | undefined;

  // Interrupteurs : lus par l'app au démarrage. Sans base, tout est allumé.
  app.get("/config", async (c) => {
    if (!pool) return c.json({ flags: {} });
    if (!cache || Date.now() - cache.at > 60_000) {
      try {
        const r = await pool.query<{ name: string; enabled: boolean }>("select name, enabled from ops.flags");
        cache = { at: Date.now(), flags: Object.fromEntries(r.rows.map((f) => [f.name, f.enabled])) };
      } catch {
        return c.json({ flags: cache?.flags ?? {} });
      }
    }
    return c.json({ flags: cache.flags });
  });

  app.post("/telemetry", async (c) => {
    const body = telemetrySchema.safeParse(await c.req.json().catch(() => null));
    if (!body.success) return c.json({ error: "invalid" }, 400);
    if (!pool) return c.json({ ok: true, stored: false });
    for (const e of body.data.events) {
      await pool.query(
        "insert into ops.events (day, name, count) values ($1, $2, $3) on conflict (day, name) do update set count = ops.events.count + excluded.count",
        [e.day, e.name, e.count],
      );
    }
    for (const e of body.data.errors) {
      await pool.query("insert into ops.errors (kind, message, place, version, platform) values ($1, $2, $3, $4, $5)", [
        e.kind,
        scrub(e.message),
        scrub(e.place),
        e.version,
        e.platform,
      ]);
    }
    return c.json({ ok: true, stored: true });
  });

  // Indicateurs pour l'équipe (jeton OPS_TOKEN). Pas de tableau de bord : du JSON, lu par un outil.
  app.get("/ops/metrics", async (c) => {
    const auth = c.req.header("authorization") ?? "";
    if (!opsToken || !sameSecret(auth, `Bearer ${opsToken}`)) return c.json({ error: "forbidden" }, 403);
    if (!pool) return c.json({ error: "no_database" }, 503);
    const days = Math.min(Number(c.req.query("days") ?? 30) || 30, 90);
    const events = await pool.query(
      "select name, sum(count)::int as count from ops.events where day > current_date - $1::int group by name order by name",
      [days],
    );
    const errors = await pool.query(
      "select kind, count(*)::int as count, max(at) as last from ops.errors where at > now() - ($1::int * interval '1 day') group by kind order by count desc limit 20",
      [days],
    );
    return c.json({ days, events: events.rows, errors: errors.rows });
  });

  // Durées de conservation (spec 023, docs/operations/REGISTRE.md). Lancé une fois par jour, à
  // l'heure pile, par la tâche planifiée (jeton OPS_TOKEN). Renvoie le nombre de lignes effacées.
  app.post("/ops/retention", async (c) => {
    const auth = c.req.header("authorization") ?? "";
    if (!opsToken || !sameSecret(auth, `Bearer ${opsToken}`)) return c.json({ error: "forbidden" }, 403);
    if (!pool) return c.json({ error: "no_database" }, 503);
    return c.json({ deleted: await runRetention(pool) });
  });

  return app;
}
