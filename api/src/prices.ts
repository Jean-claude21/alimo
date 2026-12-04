// Prix par zone (spec 018). Les foyers qui l'acceptent partagent les prix de leurs tickets pour leur
// département ; l'API les garde sans nom ni adresse. Une médiane n'est rendue qu'à partir de
// 3 contributeurs distincts, pour qu'aucun prix ne renvoie à un foyer. L'équipe lit les prix classés
// par zone avec le jeton d'exploitation. Chacun peut retirer tout ce qu'il a partagé.
import { randomUUID } from "node:crypto";
import { Hono } from "hono";
import type pg from "pg";
import { z } from "zod";
import type { AuthVariables } from "./auth.js";
import { sameSecret } from "./ops.js";

/** Contributeurs distincts au-dessous desquels un prix n'est pas montré. */
export const MIN_CONTRIBUTORS = 3;

export const ZONE = /^(0[1-9]|1[0-9]|2[1-9]|[3-8][0-9]|9[0-5]|2A|2B|97[1-6])$/;

/** Clé d'un produit : minuscules, sans accents, mots seuls (« Pâtes  Penne » → « pates penne »). */
export function productKey(name: string) {
  return name
    .toLowerCase()
    .replace(/œ/g, "oe")
    .normalize("NFD")
    .replace(/\p{Diacritic}/gu, "")
    .replace(/[^a-z0-9]+/g, " ")
    .trim()
    .slice(0, 120);
}

/** Prix ramené au kilo, au litre ou à la pièce ; null pour les unités sans mesure (pots, paquets…). */
export function unitPrice(priceCents: number, quantity: number, unit: string): { cents: number; per: string } | null {
  if (!(quantity > 0)) return null;
  const per = (q: number, label: string) => ({ cents: Math.max(1, Math.round(priceCents / q)), per: label });
  switch (unit) {
    case "g":
      return per(quantity / 1000, "kg");
    case "kg":
      return per(quantity, "kg");
    case "mL":
    case "ml":
      return per(quantity / 1000, "L");
    case "L":
    case "l":
      return per(quantity, "L");
    case "pièces":
    case "pièce":
      return per(quantity, "pièce");
    default:
      return null;
  }
}

const contributionSchema = z.object({
  zone: z.string().regex(ZONE),
  date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/),
  store: z.string().trim().max(60).default(""),
  lines: z
    .array(
      z.object({
        name: z.string().trim().min(1).max(120),
        quantity: z.number().positive().max(100_000),
        unit: z.string().max(20),
        priceCents: z.number().int().min(1).max(100_000),
        gtin: z.string().regex(/^\d{8,14}$/).optional(),
      }),
    )
    .min(1)
    .max(60),
});

/** Médianes d'une zone : par produit et par unité de mesure, 3 contributeurs au moins. */
const AGGREGATE = `
  select product_key, unit_per,
         min(product) as product,
         percentile_cont(0.5) within group (order by unit_cents)::int as median_cents,
         percentile_cont(0.25) within group (order by unit_cents)::int as p25_cents,
         percentile_cont(0.75) within group (order by unit_cents)::int as p75_cents,
         count(*)::int as observations,
         count(distinct contributor)::int as contributors,
         count(distinct nullif(store, ''))::int as stores,
         max(observed_on) as last_seen
  from market.price_observations
  where zone = $1 and unit_cents is not null and observed_on > current_date - $2::int`;

export function priceRoutes(pool: pg.Pool | undefined) {
  const app = new Hono<{ Variables: AuthVariables }>();
  app.use("*", async (c, next) => (pool ? next() : c.json({ error: "no_database" }, 503)));

  // Partager les prix d'un ticket (après accord dans l'app).
  app.post("/contributions", async (c) => {
    const body = contributionSchema.safeParse(await c.req.json().catch(() => null));
    if (!body.success) return c.json({ error: "invalid", issues: body.error.issues }, 400);
    const { zone, date, store, lines } = body.data;
    const day = new Date(`${date}T12:00:00Z`);
    const age = (Date.now() - day.getTime()) / 86_400_000;
    if (Number.isNaN(age) || age < -1 || age > 400) return c.json({ error: "invalid_date" }, 400);
    const user = c.get("user");
    let stored = 0;
    for (const l of lines) {
      const key = productKey(l.name);
      if (!key) continue;
      const u = unitPrice(l.priceCents, l.quantity, l.unit);
      const r = await pool!.query(
        `insert into market.price_observations
           (contributor, zone, observed_on, store, product, product_key, gtin, quantity, unit, price_cents, unit_cents, unit_per)
         values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
         on conflict do nothing`,
        [user.id, zone, date, store, l.name, key, l.gtin ?? null, l.quantity, l.unit, l.priceCents, u?.cents ?? null, u?.per ?? null],
      );
      stored += r.rowCount ?? 0;
    }
    return c.json({ stored });
  });

  // Retirer tout ce que la personne a partagé.
  app.delete("/contributions", async (c) => {
    const r = await pool!.query("delete from market.price_observations where contributor = $1", [c.get("user").id]);
    return c.json({ deleted: r.rowCount ?? 0 });
  });

  // Le prix d'un produit dans une zone, sur 90 jours : médiane et fourchette, ou rien.
  app.get("/", async (c) => {
    const zone = c.req.query("zone") ?? "";
    const key = productKey(c.req.query("name") ?? "");
    if (!ZONE.test(zone) || key.length < 2) return c.json({ error: "invalid" }, 400);
    const r = await pool!.query(
      `${AGGREGATE} and product_key = $3 group by product_key, unit_per
       having count(distinct contributor) >= ${MIN_CONTRIBUTORS} order by count(*) desc`,
      [zone, 90, key],
    );
    return c.json({
      zone,
      minContributors: MIN_CONTRIBUTORS,
      prices: r.rows.map((p) => ({
        product: p.product,
        per: p.unit_per,
        medianCents: p.median_cents,
        lowCents: p.p25_cents,
        highCents: p.p75_cents,
        observations: p.observations,
        contributors: p.contributors,
        stores: p.stores,
        lastSeen: p.last_seen,
      })),
    });
  });

  return app;
}

/** Pour l'équipe (jeton OPS_TOKEN) : les prix classés par zone, réutilisables (JSON). */
export function priceOpsRoutes(pool: pg.Pool | undefined, opsToken?: string) {
  const app = new Hono();
  app.get("/ops/prices", async (c) => {
    const auth = c.req.header("authorization") ?? "";
    if (!opsToken || !sameSecret(auth, `Bearer ${opsToken}`)) return c.json({ error: "forbidden" }, 403);
    if (!pool) return c.json({ error: "no_database" }, 503);
    const days = Math.min(Math.max(Number(c.req.query("days") ?? 90) || 90, 1), 730);
    const zone = c.req.query("zone");
    if (zone !== undefined && !ZONE.test(zone)) return c.json({ error: "invalid" }, 400);
    const zones = zone
      ? [zone]
      : (
          await pool.query<{ zone: string }>(
            "select distinct zone from market.price_observations where observed_on > current_date - $1::int order by zone",
            [days],
          )
        ).rows.map((z) => z.zone);
    const out = [];
    for (const z of zones) {
      const r = await pool.query(
        `${AGGREGATE} group by product_key, unit_per
         having count(distinct contributor) >= ${MIN_CONTRIBUTORS} order by product_key, unit_per`,
        [z, days],
      );
      const all = await pool.query<{ n: number; c: number }>(
        "select count(*)::int as n, count(distinct contributor)::int as c from market.price_observations where zone = $1 and observed_on > current_date - $2::int",
        [z, days],
      );
      out.push({
        zone: z,
        observations: all.rows[0]!.n,
        contributors: all.rows[0]!.c,
        products: r.rows.map((p) => ({
          key: p.product_key,
          product: p.product,
          per: p.unit_per,
          medianCents: p.median_cents,
          p25Cents: p.p25_cents,
          p75Cents: p.p75_cents,
          observations: p.observations,
          contributors: p.contributors,
          stores: p.stores,
          lastSeen: p.last_seen,
        })),
      });
    }
    return c.json({ days, minContributors: MIN_CONTRIBUTORS, zones: out });
  });
  return app;
}

/** Suppression d'un compte : ses prix restent dans les médianes, sans lien possible avec lui. */
export async function detachPrices(db: pg.PoolClient, userId: string) {
  await db.query("update market.price_observations set contributor = $2 where contributor = $1", [
    userId,
    `effacé-${randomUUID()}`,
  ]);
}
