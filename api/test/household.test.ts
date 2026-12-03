// Foyer, synchronisation et invitations sur une vraie base (TEST_DATABASE_URL). Jetons signés par
// une clé de test servie en JWKS local, comme Neon Auth (EdDSA).
import { readdirSync, readFileSync } from "node:fs";
import { createServer, type Server } from "node:http";
import type { AddressInfo } from "node:net";
import { fileURLToPath } from "node:url";
import { exportJWK, generateKeyPair, SignJWT } from "jose";
import pg from "pg";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { createApp } from "../src/app.js";

const url = process.env.TEST_DATABASE_URL;
const root = fileURLToPath(new URL("../..", import.meta.url));

describe.skipIf(!url)("foyer synchronisé (base réelle)", () => {
  let pool: pg.Pool;
  let server: Server;
  let sign: (sub: string) => Promise<string>;
  let app: ReturnType<typeof createApp>;

  beforeAll(async () => {
    pool = new pg.Pool({ connectionString: url });
    await pool.query("drop schema if exists household cascade; drop schema if exists catalog cascade");
    for (const f of readdirSync(`${root}/db/migrations`).sort()) {
      await pool.query(readFileSync(`${root}/db/migrations/${f}`, "utf8"));
    }
    const { publicKey, privateKey } = await generateKeyPair("EdDSA", { crv: "Ed25519" });
    const jwk = { ...(await exportJWK(publicKey)), alg: "EdDSA", kid: "test" };
    server = createServer((_, res) => res.end(JSON.stringify({ keys: [jwk] })));
    await new Promise<void>((r) => server.listen(0, "127.0.0.1", r));
    const port = (server.address() as AddressInfo).port;
    sign = (sub) =>
      new SignJWT({ email: `${sub}@test.local` })
        .setProtectedHeader({ alg: "EdDSA", kid: "test" })
        .setSubject(sub)
        .setExpirationTime("5m")
        .sign(privateKey);
    app = createApp({
      environment: "local",
      contentDir: `${root}/apps/alimo/assets/content`,
      authJwksUrl: `http://127.0.0.1:${port}/jwks.json`,
      pool,
    });
  });

  afterAll(async () => {
    server?.close();
    await pool?.end();
  });

  const call = async (sub: string, method: string, path: string, body?: unknown) => {
    const res = await app.request(path, {
      method,
      headers: { authorization: `Bearer ${await sign(sub)}`, "content-type": "application/json" },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: res.status, body: (await res.json()) as Record<string, any> };
  };

  const lot = (id: string, name: string) => ({ id, name, quantity: 6, unit: "pièces", zone: "frigo" });

  it("crée le foyer à la première connexion, puis le retrouve", async () => {
    const a = await call("alice", "GET", "/v1/households/me");
    expect(a.status).toBe(200);
    expect(a.body).toMatchObject({ role: "organisateur", version: 0, members: 1 });
    const again = await call("alice", "GET", "/v1/households/me");
    expect(again.body.householdId).toBe(a.body.householdId);
  });

  it("accepte une version, refuse une base périmée avec l'état du serveur", async () => {
    const { body: me } = await call("alice", "GET", "/v1/households/me");
    const ok = await call("alice", "PUT", `/v1/households/${me.householdId}/state`, {
      baseVersion: 0,
      state: { lots: [lot("l1", "Œufs")] },
    });
    expect(ok).toEqual({ status: 200, body: { version: 1 } });
    const stale = await call("alice", "PUT", `/v1/households/${me.householdId}/state`, {
      baseVersion: 0,
      state: { lots: [] },
    });
    expect(stale.status).toBe(409);
    expect(stale.body.version).toBe(1);
    expect(stale.body.state.lots[0].name).toBe("Œufs");
    const projected = await pool.query("select name from household.lots where household_id = $1", [me.householdId]);
    expect(projected.rows).toEqual([{ name: "Œufs" }]);
  });

  it("un autre compte ne voit pas le foyer", async () => {
    const { body: me } = await call("alice", "GET", "/v1/households/me");
    const other = await call("mallory", "GET", `/v1/households/${me.householdId}/state`);
    expect(other.status).toBe(404);
    const write = await call("mallory", "PUT", `/v1/households/${me.householdId}/state`, { baseVersion: 1, state: {} });
    expect(write.status).toBe(404);
  });

  it("une invitation fait entrer un second membre, une seule fois", async () => {
    const { body: me } = await call("alice", "GET", "/v1/households/me");
    await call("bob", "GET", "/v1/households/me"); // Bob a d'abord son foyer vide.
    const inv = await call("alice", "POST", `/v1/households/${me.householdId}/invitations`);
    expect(inv.body.code).toMatch(/^[A-Z0-9]{8}$/);
    const join = await call("bob", "POST", `/v1/invitations/${inv.body.code}/accept`);
    expect(join.body.householdId).toBe(me.householdId);
    const bob = await call("bob", "GET", "/v1/households/me");
    expect(bob.body).toMatchObject({ householdId: me.householdId, role: "membre", members: 2 });
    expect(bob.body.state.lots[0].name).toBe("Œufs");
    const reuse = await call("carol", "POST", `/v1/invitations/${inv.body.code}/accept`);
    expect(reuse.status).toBe(404);
  });

  it("refuse un jeton absent ou faux", async () => {
    expect((await app.request("/v1/households/me")).status).toBe(401);
    const bad = await app.request("/v1/households/me", { headers: { authorization: "Bearer abc" } });
    expect(bad.status).toBe(401);
  });
});
