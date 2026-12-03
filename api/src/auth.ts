// Authentification (décision 0003). Neon Auth (Better Auth géré) porte les comptes ; l'API relaie
// l'inscription et la connexion côté serveur, ce qui évite les cookies tiers dans le navigateur et
// marche pareil sur Android et iOS. L'app garde la session et échange un JWT court, que l'API
// vérifie par JWKS sur chaque route du foyer.
import type { Context, MiddlewareHandler } from "hono";
import { Hono } from "hono";
import { createRemoteJWKSet, jwtVerify, type JWTPayload } from "jose";
import { z } from "zod";

export interface AuthConfig {
  /** Adresse de Neon Auth, ex. https://….neonauth…/neondb/auth */
  neonAuthUrl?: string;
  /** JWKS de Neon Auth. */
  jwksUrl?: string;
  /** Origine déclarée à Neon Auth (domaine de l'app, autorisé côté Neon). */
  origin: string;
  fetcher?: typeof fetch;
}

export interface User {
  id: string;
  email: string | null;
  name: string | null;
}

export type AuthVariables = { user: User };

const SESSION_HEADER = "x-alimo-session";

const credentials = z.object({
  email: z.string().email().max(200),
  password: z.string().min(8).max(200),
  name: z.string().trim().min(1).max(80).optional(),
});

/** Garde le seul cookie de session de Neon Auth, sous forme « nom=valeur ». */
function sessionCookie(res: Response): string | null {
  const all = res.headers.getSetCookie?.() ?? [];
  const pairs = all.map((c) => c.split(";")[0]!).filter((p) => p.includes("session_token="));
  return pairs.length ? pairs.join("; ") : null;
}

export function authRoutes(cfg: AuthConfig) {
  const app = new Hono();
  const f = cfg.fetcher ?? fetch;
  const base = cfg.neonAuthUrl?.replace(/\/$/, "");

  async function call(path: string, init: { method?: string; body?: unknown; session?: string }) {
    if (!base) return null;
    return f(`${base}${path}`, {
      method: init.method ?? "GET",
      headers: {
        Origin: cfg.origin,
        ...(init.body ? { "Content-Type": "application/json" } : {}),
        ...(init.session ? { Cookie: init.session } : {}),
      },
      body: init.body ? JSON.stringify(init.body) : undefined,
      signal: AbortSignal.timeout(15_000),
    });
  }

  async function tokenFor(session: string): Promise<string | null> {
    const res = await call("/token", { session });
    if (!res?.ok) return null;
    const body = (await res.json()) as { token?: string };
    return body.token ?? null;
  }

  async function enter(c: Context, path: "/sign-up/email" | "/sign-in/email") {
    if (!base) return c.json({ error: "auth_not_configured" }, 503);
    const parsed = credentials.safeParse(await c.req.json().catch(() => null));
    if (!parsed.success) return c.json({ error: "invalid", issues: parsed.error.issues }, 400);
    const { email, password, name } = parsed.data;
    const body = path === "/sign-up/email" ? { email, password, name: name ?? email.split("@")[0] } : { email, password };
    let res: Response | null;
    try {
      res = await call(path, { method: "POST", body });
    } catch {
      return c.json({ error: "auth_unavailable" }, 503);
    }
    if (!res) return c.json({ error: "auth_not_configured" }, 503);
    if (res.status === 422 || res.status === 409) return c.json({ error: "account_exists" }, 409);
    if (res.status >= 400 && res.status < 500) return c.json({ error: "bad_credentials" }, 401);
    if (!res.ok) return c.json({ error: "auth_unavailable" }, 503);
    const session = sessionCookie(res);
    const data = (await res.json()) as { user?: { id: string; email?: string; name?: string } };
    if (!session || !data.user) return c.json({ error: "auth_unavailable" }, 503);
    const token = await tokenFor(session);
    if (!token) return c.json({ error: "auth_unavailable" }, 503);
    return c.json({
      session,
      token,
      user: { id: data.user.id, email: data.user.email ?? email, name: data.user.name ?? null },
    });
  }

  app.post("/sign-up", (c) => enter(c, "/sign-up/email"));
  app.post("/sign-in", (c) => enter(c, "/sign-in/email"));

  // Échange la session contre un JWT neuf (le JWT expire vite).
  app.post("/token", async (c) => {
    if (!base) return c.json({ error: "auth_not_configured" }, 503);
    const session = c.req.header(SESSION_HEADER);
    if (!session) return c.json({ error: "unauthorized" }, 401);
    const token = await tokenFor(session).catch(() => null);
    return token ? c.json({ token }) : c.json({ error: "unauthorized" }, 401);
  });

  app.post("/sign-out", async (c) => {
    const session = c.req.header(SESSION_HEADER);
    if (session) await call("/sign-out", { method: "POST", body: {}, session }).catch(() => null);
    return c.json({ ok: true });
  });

  return app;
}

/** Vérifie le JWT Neon Auth et expose la personne ; 503 si l'authentification n'est pas configurée. */
export function requireUser(jwksUrl?: string): MiddlewareHandler<{ Variables: AuthVariables }> {
  const jwks = jwksUrl ? createRemoteJWKSet(new URL(jwksUrl)) : null;
  return async (c, next) => {
    if (!jwks) return c.json({ error: "auth_not_configured" }, 503);
    const token = c.req.header("authorization")?.replace(/^Bearer /, "");
    if (!token) return c.json({ error: "unauthorized" }, 401);
    let payload: JWTPayload;
    try {
      ({ payload } = await jwtVerify(token, jwks));
    } catch {
      return c.json({ error: "unauthorized" }, 401);
    }
    if (!payload.sub) return c.json({ error: "unauthorized" }, 401);
    const p = payload as JWTPayload & { email?: string; name?: string };
    c.set("user", { id: payload.sub, email: p.email ?? null, name: p.name ?? null });
    await next();
  };
}
