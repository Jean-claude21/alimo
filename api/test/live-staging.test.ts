// Parcours réel sur staging (Neon Auth + base), lancé à la main : ALIMO_LIVE_ENV=<fichier .env hors dépôt>.
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import pg from "pg";
import { expect, it } from "vitest";
import { createApp } from "../src/app.js";

const file = process.env.ALIMO_LIVE_ENV;
const env = file
  ? Object.fromEntries(
      readFileSync(file, "utf8")
        .split(/\r?\n/)
        .filter((l) => /^[A-Z0-9_]+=/.test(l))
        .map((l) => [l.slice(0, l.indexOf("=")), l.slice(l.indexOf("=") + 1).trim()]),
    )
  : {};

it.skipIf(!file)("inscription Neon Auth → JWT → foyer créé → synchronisé", { timeout: 60_000 }, async () => {
  const pool = new pg.Pool({ connectionString: env.APP_DATABASE_URL, max: 2 });
  const app = createApp({
    environment: "staging",
    contentDir: fileURLToPath(new URL("../../apps/alimo/assets/content", import.meta.url)),
    neonAuthUrl: env.NEON_AUTH_URL,
    authJwksUrl: env.NEON_AUTH_JWKS_URL,
    publicOrigin: "http://localhost:8080",
    pool,
  });
  const email = `${env.TESTMAIL_NAMESPACE}.alimo-${Date.now()}@inbox.testmail.app`;
  const post = (path: string, body: unknown, headers: Record<string, string> = {}) =>
    app.request(path, { method: "POST", headers: { "content-type": "application/json", ...headers }, body: JSON.stringify(body) });

  const up = await post("/v1/auth/sign-up", { email, password: `Essai-${Date.now()}`, name: "Essai" });
  expect(up.status).toBe(200);
  const { session, token, user } = (await up.json()) as { session: string; token: string; user: { id: string } };
  expect(token.split(".")).toHaveLength(3);

  const refreshed = await post("/v1/auth/token", {}, { "x-alimo-session": session });
  expect(refreshed.status).toBe(200);

  const me = await app.request("/v1/me", { headers: { authorization: `Bearer ${token}` } });
  expect(((await me.json()) as { id: string }).id).toBe(user.id);

  const h = await app.request("/v1/households/me", { headers: { authorization: `Bearer ${token}` } });
  const home = (await h.json()) as { householdId: string; version: number };
  expect(home.version).toBe(0);
  const put = await app.request(`/v1/households/${home.householdId}/state`, {
    method: "PUT",
    headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
    body: JSON.stringify({ baseVersion: 0, state: { lots: [{ id: "x1", name: "Tomates", quantity: 4, unit: "pièces", zone: "frigo" }] } }),
  });
  expect(await put.json()).toEqual({ version: 1 });

  const bad = await post("/v1/auth/sign-in", { email, password: "mauvais-mot-de-passe" });
  expect(bad.status).toBe(401);
  await pool.end();
});
