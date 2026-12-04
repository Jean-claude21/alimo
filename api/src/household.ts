// Foyer, mémoire synchronisée et invitations (décision 0010, specs 002 et 013). Seule l'API touche
// la base (décision 0004) ; chaque route vérifie que la personne est membre du foyer.
import { randomInt } from "node:crypto";
import { Hono } from "hono";
import type pg from "pg";
import { z } from "zod";
import type { AuthVariables, User } from "./auth.js";

// Photos des lots comprises (vignettes de 320 px, ~20 Ko chacune).
const MAX_STATE_BYTES = 4_000_000;
const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

const lotSchema = z.object({
  id: z.string().min(1).max(100),
  name: z.string().max(200),
  quantity: z.number(),
  unit: z.string().max(40),
  zone: z.string(),
  dateKind: z.string().optional(),
  expiry: z.string().nullable().optional(),
  opened: z.boolean().optional(),
  lotNumber: z.string().optional(),
  gtin: z.string().optional(),
  lastSeen: z.string().optional(),
});

const stateSchema = z
  .object({ lots: z.array(z.unknown()).optional() })
  .passthrough();

function code() {
  let s = "";
  for (let i = 0; i < 8; i++) s += CODE_ALPHABET[randomInt(CODE_ALPHABET.length)];
  return s;
}

async function tx<T>(pool: pg.Pool, fn: (c: pg.PoolClient) => Promise<T>): Promise<T> {
  const c = await pool.connect();
  try {
    await c.query("begin");
    const out = await fn(c);
    await c.query("commit");
    return out;
  } catch (e) {
    await c.query("rollback").catch(() => {});
    throw e;
  } finally {
    c.release();
  }
}

/** Le foyer de la personne : le dernier qu'elle a rejoint. */
async function membership(c: pg.PoolClient | pg.Pool, user: User) {
  const r = await c.query<{ household_id: string; role: string }>(
    "select household_id, role from household.members where user_id = $1 order by joined_at desc limit 1",
    [user.id],
  );
  return r.rows[0] ?? null;
}

async function isMember(c: pg.PoolClient | pg.Pool, householdId: string, user: User) {
  const r = await c.query("select 1 from household.members where household_id = $1 and user_id = $2", [
    householdId,
    user.id,
  ]);
  return r.rowCount === 1;
}

/** Le rôle de la personne dans ce foyer, ou null si elle n'en est pas membre. */
async function roleIn(c: pg.PoolClient | pg.Pool, householdId: string, user: User) {
  const r = await c.query<{ role: string }>(
    "select role from household.members where household_id = $1 and user_id = $2",
    [householdId, user.id],
  );
  return r.rows[0]?.role ?? null;
}

const ROLES = ["organisateur", "membre", "lecture"] as const;

async function snapshot(c: pg.PoolClient | pg.Pool, householdId: string) {
  const r = await c.query<{ version: number; state: unknown }>(
    "select version, state from household.states where household_id = $1",
    [householdId],
  );
  return r.rows[0] ?? { version: 0, state: {} };
}

/** Projette les lots de l'état dans household.lots (lecture par l'API et MCP). */
async function projectLots(c: pg.PoolClient, householdId: string, state: { lots?: unknown[] }) {
  await c.query("delete from household.lots where household_id = $1", [householdId]);
  const zones = new Set(["frigo", "placard", "congelateur"]);
  const kinds = new Set(["none", "dlc", "ddm"]);
  for (const raw of state.lots ?? []) {
    const p = lotSchema.safeParse(raw);
    if (!p.success) continue;
    const l = p.data;
    await c.query(
      `insert into household.lots
         (id, household_id, name, quantity, unit, zone, date_kind, expiry, opened, lot_number, gtin, last_seen)
       values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, coalesce($12::timestamptz, now()))
       on conflict (id) do nothing`,
      [
        l.id,
        householdId,
        l.name,
        Math.max(0, l.quantity),
        l.unit,
        zones.has(l.zone) ? l.zone : "frigo",
        kinds.has(l.dateKind ?? "none") ? (l.dateKind ?? "none") : "none",
        l.expiry ? l.expiry.slice(0, 10) : null,
        l.opened ?? false,
        l.lotNumber ?? "",
        l.gtin || null,
        l.lastSeen ?? null,
      ],
    );
  }
}

export function householdRoutes(pool: pg.Pool | undefined) {
  const app = new Hono<{ Variables: AuthVariables }>();

  app.use("*", async (c, next) => {
    if (!pool) return c.json({ error: "no_database" }, 503);
    await next();
  });

  // Le foyer de la personne, créé à la première connexion.
  app.get("/households/me", async (c) => {
    const user = c.get("user");
    const out = await tx(pool!, async (db) => {
      let m = await membership(db, user);
      if (!m) {
        const h = await db.query<{ id: string }>("insert into household.households default values returning id");
        const id = h.rows[0]!.id;
        await db.query("insert into household.members (household_id, user_id, role) values ($1, $2, 'organisateur')", [
          id,
          user.id,
        ]);
        await db.query("insert into household.states (household_id) values ($1)", [id]);
        m = { household_id: id, role: "organisateur" };
      }
      const s = await snapshot(db, m.household_id);
      const members = await db.query<{ count: string }>(
        "select count(*) from household.members where household_id = $1",
        [m.household_id],
      );
      return { householdId: m.household_id, role: m.role, members: Number(members.rows[0]!.count), ...s };
    });
    return c.json(out);
  });

  app.get("/households/:id/state", async (c) => {
    const id = c.req.param("id");
    if (!(await isMember(pool!, id, c.get("user")))) return c.json({ error: "not_found" }, 404);
    return c.json(await snapshot(pool!, id));
  });

  app.put("/households/:id/state", async (c) => {
    const id = c.req.param("id");
    const user = c.get("user");
    const raw = await c.req.text();
    if (raw.length > MAX_STATE_BYTES) return c.json({ error: "too_large" }, 413);
    const body = z
      .object({ baseVersion: z.number().int().min(0), state: stateSchema })
      .safeParse(JSON.parse(raw || "null"));
    if (!body.success) return c.json({ error: "invalid", issues: body.error.issues }, 400);
    const { baseVersion, state } = body.data;
    const result = await tx(pool!, async (db) => {
      const role = await roleIn(db, id, user);
      if (!role) return { status: 404 as const };
      if (role === "lecture") return { status: 403 as const };
      const cur = await db.query<{ version: number; state: unknown }>(
        "select version, state from household.states where household_id = $1 for update",
        [id],
      );
      const now = cur.rows[0] ?? { version: 0, state: {} };
      if (now.version !== baseVersion) return { status: 409 as const, version: now.version, state: now.state };
      const version = now.version + 1;
      await db.query(
        `insert into household.states (household_id, version, state, updated_at, updated_by)
         values ($1, $2, $3, now(), $4)
         on conflict (household_id) do update set version = $2, state = $3, updated_at = now(), updated_by = $4`,
        [id, version, JSON.stringify(state), user.id],
      );
      await db.query(
        "insert into household.state_log (household_id, version, author, summary) values ($1, $2, $3, $4)",
        [id, version, user.id, JSON.stringify({ lots: state.lots?.length ?? 0 })],
      );
      await projectLots(db, id, state);
      return { status: 200 as const, version };
    });
    if (result.status === 404) return c.json({ error: "not_found" }, 404);
    if (result.status === 403) return c.json({ error: "read_only" }, 403);
    if (result.status === 409) return c.json({ error: "conflict", version: result.version, state: result.state }, 409);
    return c.json({ version: result.version });
  });

  // Inviter : un code à usage unique, valable 7 jours.
  app.post("/households/:id/invitations", async (c) => {
    const id = c.req.param("id");
    const user = c.get("user");
    const role = await roleIn(pool!, id, user);
    if (!role) return c.json({ error: "not_found" }, 404);
    if (role !== "organisateur") return c.json({ error: "organizer_only" }, 403);
    const asked = z.object({ role: z.enum(["membre", "lecture"]).optional() }).safeParse(
      await c.req.json().catch(() => ({})),
    );
    const invitedRole = asked.success ? (asked.data.role ?? "membre") : "membre";
    for (let i = 0; i < 5; i++) {
      const value = code();
      const r = await pool!.query(
        "insert into household.invitations (code, household_id, created_by, role) values ($1, $2, $3, $4) on conflict do nothing returning expires_at",
        [value, id, user.id, invitedRole],
      );
      if (r.rowCount) return c.json({ code: value, expiresAt: r.rows[0].expires_at });
    }
    return c.json({ error: "busy" }, 503);
  });

  // Rejoindre : la personne quitte son foyer vide éventuel et entre dans celui de l'invitation.
  app.post("/invitations/:code/accept", async (c) => {
    const value = c.req.param("code").toUpperCase().replace(/[^A-Z0-9]/g, "");
    const user = c.get("user");
    const out = await tx(pool!, async (db) => {
      const inv = await db.query<{ household_id: string; role: string }>(
        `update household.invitations set accepted_by = $2, accepted_at = now()
         where code = $1 and accepted_by is null and expires_at > now()
         returning household_id, role`,
        [value, user.id],
      );
      const target = inv.rows[0]?.household_id;
      if (!target) return null;
      const joinRole = inv.rows[0]!.role === "lecture" ? "lecture" : "membre";
      const mine = await membership(db, user);
      if (mine && mine.household_id !== target) {
        // Un foyer resté vide (aucun lot, seul membre) est retiré ; sinon la personne garde les deux.
        const alone = await db.query<{ n: string }>("select count(*) as n from household.members where household_id = $1", [
          mine.household_id,
        ]);
        const s = await snapshot(db, mine.household_id);
        const lots = ((s.state as { lots?: unknown[] }).lots ?? []).length;
        if (Number(alone.rows[0]!.n) === 1 && lots === 0) {
          await db.query("delete from household.households where id = $1", [mine.household_id]);
        }
      }
      await db.query(
        "insert into household.members (household_id, user_id, role, joined_at) values ($1, $2, $3, now()) on conflict do nothing",
        [target, user.id, joinRole],
      );
      return target;
    });
    return out ? c.json({ householdId: out }) : c.json({ error: "invalid_code" }, 404);
  });

  // Les membres du foyer : nom affiché, rôle, arrivée. Jamais d'adresse e-mail.
  app.get("/households/:id/members", async (c) => {
    const id = c.req.param("id");
    const user = c.get("user");
    if (!(await isMember(pool!, id, user))) return c.json({ error: "not_found" }, 404);
    const r = await pool!.query<{ user_id: string; display_name: string; role: string; joined_at: string }>(
      "select user_id, display_name, role, joined_at from household.members where household_id = $1 order by joined_at",
      [id],
    );
    return c.json({
      members: r.rows.map((m) => ({
        id: m.user_id,
        name: m.display_name,
        role: m.role,
        joinedAt: m.joined_at,
        me: m.user_id === user.id,
      })),
    });
  });

  // Son propre nom affiché.
  app.patch("/households/:id/members/me", async (c) => {
    const id = c.req.param("id");
    const user = c.get("user");
    const body = z.object({ name: z.string().trim().max(40) }).safeParse(await c.req.json().catch(() => null));
    if (!body.success) return c.json({ error: "invalid" }, 400);
    const r = await pool!.query(
      "update household.members set display_name = $3 where household_id = $1 and user_id = $2",
      [id, user.id, body.data.name],
    );
    return r.rowCount ? c.json({ ok: true }) : c.json({ error: "not_found" }, 404);
  });

  // Changer le rôle d'un membre : l'organisateur seulement, et le foyer garde au moins un organisateur.
  app.patch("/households/:id/members/:userId", async (c) => {
    const id = c.req.param("id");
    const target = c.req.param("userId");
    const user = c.get("user");
    const body = z.object({ role: z.enum(ROLES) }).safeParse(await c.req.json().catch(() => null));
    if (!body.success) return c.json({ error: "invalid" }, 400);
    const out = await tx(pool!, async (db) => {
      const mine = await roleIn(db, id, user);
      if (!mine) return 404;
      if (mine !== "organisateur") return 403;
      const cur = await db.query<{ role: string }>(
        "select role from household.members where household_id = $1 and user_id = $2 for update",
        [id, target],
      );
      if (!cur.rows[0]) return 404;
      if (cur.rows[0].role === "organisateur" && body.data.role !== "organisateur") {
        const n = await db.query<{ n: string }>(
          "select count(*) as n from household.members where household_id = $1 and role = 'organisateur'",
          [id],
        );
        if (Number(n.rows[0]!.n) <= 1) return 409;
      }
      await db.query("update household.members set role = $3 where household_id = $1 and user_id = $2", [
        id,
        target,
        body.data.role,
      ]);
      return 200;
    });
    if (out === 404) return c.json({ error: "not_found" }, 404);
    if (out === 403) return c.json({ error: "organizer_only" }, 403);
    if (out === 409) return c.json({ error: "last_organizer" }, 409);
    return c.json({ ok: true });
  });

  // Retirer un membre (l'organisateur) ou quitter le foyer (soi-même). Le dernier organisateur
  // ne part pas tant que d'autres restent ; qui quitte retrouve un foyer vide à la prochaine connexion.
  app.delete("/households/:id/members/:userId", async (c) => {
    const id = c.req.param("id");
    const user = c.get("user");
    const target = c.req.param("userId") === "me" ? user.id : c.req.param("userId");
    const out = await tx(pool!, async (db) => {
      const mine = await roleIn(db, id, user);
      if (!mine) return 404;
      if (target !== user.id && mine !== "organisateur") return 403;
      const theirs = await roleIn(db, id, { ...user, id: target });
      if (!theirs) return 404;
      const all = await db.query<{ role: string }>("select role from household.members where household_id = $1", [id]);
      const organizers = all.rows.filter((m) => m.role === "organisateur").length;
      if (all.rows.length === 1) return 422;
      if (theirs === "organisateur" && organizers <= 1) return 409;
      await db.query("delete from household.members where household_id = $1 and user_id = $2", [id, target]);
      return 200;
    });
    if (out === 404) return c.json({ error: "not_found" }, 404);
    if (out === 403) return c.json({ error: "organizer_only" }, 403);
    if (out === 409) return c.json({ error: "last_organizer" }, 409);
    if (out === 422) return c.json({ error: "alone" }, 422);
    return c.json({ ok: true });
  });

  return app;
}

// --- Accès par jeton personnel (MCP, spec 025) -----------------------------------------------

export type State = Record<string, unknown> & { lots?: unknown[] };

/** Le foyer de la personne et son rôle, sans le créer. */
export async function householdOf(pool: pg.Pool, userId: string) {
  const r = await pool.query<{ household_id: string; role: string }>(
    "select household_id, role from household.members where user_id = $1 order by joined_at desc limit 1",
    [userId],
  );
  const m = r.rows[0];
  return m ? { householdId: m.household_id, role: m.role } : null;
}

export async function readState(pool: pg.Pool, householdId: string) {
  const s = await snapshot(pool, householdId);
  return { version: s.version, state: (s.state ?? {}) as State };
}

/**
 * Modifie la mémoire du foyer côté serveur : verrou, nouvelle version, journal, projection des lots.
 * Les téléphones la reprennent à leur prochaine relève et la fusionnent avec leurs changements.
 * [change] renvoie null pour ne rien écrire.
 */
export async function changeState<T>(
  pool: pg.Pool,
  householdId: string,
  userId: string,
  change: (state: State) => { result: T; summary: Record<string, unknown> } | null,
): Promise<{ status: "ok"; version: number; result: T } | { status: "read_only" | "not_found" | "unchanged" }> {
  return tx(pool, async (db) => {
    const role = await roleIn(db, householdId, { id: userId } as User);
    if (!role) return { status: "not_found" as const };
    if (role === "lecture") return { status: "read_only" as const };
    const cur = await db.query<{ version: number; state: unknown }>(
      "select version, state from household.states where household_id = $1 for update",
      [householdId],
    );
    const now = cur.rows[0] ?? { version: 0, state: {} };
    const state = structuredClone((now.state ?? {}) as State);
    const out = change(state);
    if (!out) return { status: "unchanged" as const };
    const raw = JSON.stringify(state);
    if (raw.length > MAX_STATE_BYTES) throw new Error("state too large");
    const version = now.version + 1;
    await db.query(
      `insert into household.states (household_id, version, state, updated_at, updated_by)
       values ($1, $2, $3, now(), $4)
       on conflict (household_id) do update set version = $2, state = $3, updated_at = now(), updated_by = $4`,
      [householdId, version, raw, userId],
    );
    await db.query(
      "insert into household.state_log (household_id, version, author, summary) values ($1, $2, $3, $4)",
      [householdId, version, userId, JSON.stringify({ via: "mcp", ...out.summary })],
    );
    await projectLots(db, householdId, state);
    return { status: "ok" as const, version, result: out.result };
  });
}
