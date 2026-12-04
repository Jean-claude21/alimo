// Jetons personnels pour connecter son IA (Claude, ChatGPT, tout client MCP) au foyer (spec 025).
// Créés et révoqués dans l'app (Profil › Connecter mon IA). Le jeton n'est rendu qu'à la création ;
// la base n'en garde que l'empreinte SHA-256. Un jeton agit au nom de la personne, avec son rôle
// dans le foyer : en lecture seule, il ne modifie jamais rien.
import { createHash, randomBytes } from "node:crypto";
import { Hono } from "hono";
import type pg from "pg";
import { z } from "zod";
import type { AuthVariables } from "./auth.js";

export const TOKEN_PREFIX = "alimo_";
const MAX_TOKENS = 10;

export interface TokenUser {
  tokenId: string;
  userId: string;
  canWrite: boolean;
}

export const hashToken = (raw: string) => createHash("sha256").update(raw).digest("hex");

/** La personne derrière un jeton valide, ou null. Note la dernière utilisation. */
export async function resolveToken(pool: pg.Pool, raw: string): Promise<TokenUser | null> {
  if (!raw.startsWith(TOKEN_PREFIX) || raw.length > 100) return null;
  const r = await pool.query<{ id: string; user_id: string; can_write: boolean }>(
    `update household.access_tokens set last_used_at = now()
     where token_hash = $1 and revoked_at is null and expires_at > now()
     returning id, user_id, can_write`,
    [hashToken(raw)],
  );
  const t = r.rows[0];
  return t ? { tokenId: t.id, userId: t.user_id, canWrite: t.can_write } : null;
}

export function tokenRoutes(pool: pg.Pool | undefined) {
  const app = new Hono<{ Variables: AuthVariables }>();
  app.use("*", async (c, next) => (pool ? next() : c.json({ error: "no_database" }, 503)));

  app.get("/", async (c) => {
    const r = await pool!.query(
      `select id, name, prefix, can_write, created_at, last_used_at, expires_at
       from household.access_tokens where user_id = $1 and revoked_at is null and expires_at > now()
       order by created_at desc`,
      [c.get("user").id],
    );
    return c.json({
      tokens: r.rows.map((t) => ({
        id: t.id,
        name: t.name,
        prefix: t.prefix,
        write: t.can_write,
        createdAt: t.created_at,
        lastUsedAt: t.last_used_at,
        expiresAt: t.expires_at,
      })),
    });
  });

  app.post("/", async (c) => {
    const body = z
      .object({ name: z.string().trim().min(1).max(40), write: z.boolean().default(false) })
      .safeParse(await c.req.json().catch(() => null));
    if (!body.success) return c.json({ error: "invalid" }, 400);
    const user = c.get("user");
    const n = await pool!.query<{ n: number }>(
      "select count(*)::int as n from household.access_tokens where user_id = $1 and revoked_at is null and expires_at > now()",
      [user.id],
    );
    if (n.rows[0]!.n >= MAX_TOKENS) return c.json({ error: "too_many" }, 409);
    const raw = `${TOKEN_PREFIX}${randomBytes(32).toString("base64url")}`;
    const prefix = raw.slice(0, 10);
    const r = await pool!.query<{ id: string; expires_at: string }>(
      `insert into household.access_tokens (user_id, name, token_hash, prefix, can_write)
       values ($1, $2, $3, $4, $5) returning id, expires_at`,
      [user.id, body.data.name, hashToken(raw), prefix, body.data.write],
    );
    return c.json({ id: r.rows[0]!.id, token: raw, prefix, write: body.data.write, expiresAt: r.rows[0]!.expires_at });
  });

  app.delete("/:id", async (c) => {
    const id = c.req.param("id");
    if (!/^[0-9a-f-]{36}$/.test(id)) return c.json({ error: "not_found" }, 404);
    const r = await pool!.query(
      "update household.access_tokens set revoked_at = now() where id = $1 and user_id = $2 and revoked_at is null",
      [id, c.get("user").id],
    );
    return r.rowCount ? c.json({ ok: true }) : c.json({ error: "not_found" }, 404);
  });

  return app;
}
