// RGPD (spec 023) : export de ses données et suppression de son compte. Seule l'API touche la base
// (décision 0004). La suppression retire les foyers dont la personne est seule membre, la retire des
// autres (un autre membre devient organisateur), efface son identifiant des journaux, puis supprime
// son compte Neon Auth par l'API de gestion de Neon, avec une clé limitée au projet.
import { Hono } from "hono";
import type pg from "pg";
import { z } from "zod";
import type { AuthVariables } from "./auth.js";
import { detachPrices } from "./prices.js";

export interface NeonAdmin {
  /** Clé API Neon limitée au projet de l'environnement. */
  apiKey?: string;
  projectId?: string;
  branchId?: string;
  fetcher?: typeof fetch;
}

const ERASED = "compte-supprimé";

async function deleteAuthUser(admin: NeonAdmin, userId: string) {
  const res = await (admin.fetcher ?? fetch)(
    `https://console.neon.tech/api/v2/projects/${admin.projectId}/branches/${admin.branchId}/auth/users/${encodeURIComponent(userId)}`,
    { method: "DELETE", headers: { Authorization: `Bearer ${admin.apiKey}`, Accept: "application/json" }, signal: AbortSignal.timeout(15_000) },
  );
  return res.ok || res.status === 404;
}

export function privacyRoutes(pool: pg.Pool | undefined, admin: NeonAdmin) {
  const app = new Hono<{ Variables: AuthVariables }>();

  app.use("*", async (c, next) => (pool ? next() : c.json({ error: "database_not_configured" }, 503)));

  // Export : tout ce qu'Alimo garde sur la personne, lisible (JSON).
  app.get("/export", async (c) => {
    const user = c.get("user");
    const households = await pool!.query(
      `select m.household_id, m.role, m.joined_at, s.version, s.state, s.updated_at,
              (select count(*) from household.members x where x.household_id = m.household_id)::int as members
       from household.members m left join household.states s on s.household_id = m.household_id
       where m.user_id = $1 order by m.joined_at`,
      [user.id],
    );
    const log = await pool!.query(
      "select household_id, version, at, summary from household.state_log where author = $1 order by at",
      [user.id],
    );
    const invitations = await pool!.query(
      "select household_id, created_at, expires_at, accepted_at from household.invitations where created_by = $1 or accepted_by = $1",
      [user.id],
    );
    const prices = await pool!.query(
      `select zone, observed_on, store, product, quantity, unit, price_cents, created_at
       from market.price_observations where contributor = $1 order by observed_on, id`,
      [user.id],
    );
    const tokens = await pool!.query(
      `select name, prefix, can_write as write, created_at, last_used_at, expires_at, revoked_at
       from household.access_tokens where user_id = $1 order by created_at`,
      [user.id],
    );
    c.header("content-disposition", 'attachment; filename="alimo-mes-donnees.json"');
    return c.json({
      exportedAt: new Date().toISOString(),
      account: { id: user.id, email: user.email, name: user.name },
      households: households.rows.map((h) => ({
        householdId: h.household_id,
        role: h.role,
        joinedAt: h.joined_at,
        members: h.members,
        version: h.version ?? 0,
        updatedAt: h.updated_at,
        state: h.state ?? {},
      })),
      changes: log.rows,
      invitations: invitations.rows,
      sharedPrices: prices.rows,
      aiTokens: tokens.rows,
    });
  });

  // Suppression : définitive, confirmée par le mot « SUPPRIMER ».
  app.delete("/", async (c) => {
    const body = z.object({ confirm: z.literal("SUPPRIMER") }).safeParse(await c.req.json().catch(() => null));
    if (!body.success) return c.json({ error: "confirmation_required" }, 400);
    if (!admin.apiKey || !admin.projectId || !admin.branchId) return c.json({ error: "deletion_unavailable" }, 503);
    const user = c.get("user");
    const db = await pool!.connect();
    let removed = 0;
    let left = 0;
    try {
      await db.query("begin");
      const mine = await db.query<{ household_id: string; role: string; n: number }>(
        `select m.household_id, m.role,
                (select count(*) from household.members x where x.household_id = m.household_id)::int as n
         from household.members m where m.user_id = $1 for update`,
        [user.id],
      );
      for (const h of mine.rows) {
        if (h.n <= 1) {
          await db.query("delete from household.households where id = $1", [h.household_id]);
          removed++;
          continue;
        }
        await db.query("delete from household.members where household_id = $1 and user_id = $2", [h.household_id, user.id]);
        if (h.role === "organisateur") {
          await db.query(
            `update household.members set role = 'organisateur'
             where (household_id, user_id) = (select household_id, user_id from household.members
                                              where household_id = $1 order by joined_at limit 1)`,
            [h.household_id],
          );
        }
        left++;
      }
      // Ce qui reste dans les foyers partagés ne garde plus son identifiant.
      await db.query("update household.state_log set author = $2 where author = $1", [user.id, ERASED]);
      await db.query("update household.states set updated_by = null where updated_by = $1", [user.id]);
      await db.query("update household.lot_events set author = null where author = $1", [user.id]);
      await db.query("update household.invitations set created_by = $2 where created_by = $1", [user.id, ERASED]);
      await db.query("update household.invitations set accepted_by = $2 where accepted_by = $1", [user.id, ERASED]);
      await detachPrices(db, user.id);
      await db.query("delete from household.access_tokens where user_id = $1", [user.id]);
      // Le compte Neon Auth est supprimé avant de valider : s'il ne l'est pas, rien n'est effacé.
      if (!(await deleteAuthUser(admin, user.id).catch(() => false))) {
        await db.query("rollback");
        return c.json({ error: "deletion_unavailable" }, 503);
      }
      await db.query("commit");
    } catch (e) {
      await db.query("rollback").catch(() => {});
      throw e;
    } finally {
      db.release();
    }
    await pool!.query(
      "insert into household.deletions (households_removed, households_left, auth_deleted) values ($1, $2, true)",
      [removed, left],
    );
    return c.json({ deleted: true, householdsRemoved: removed, householdsLeft: left, authDeleted: true });
  });

  return app;
}
