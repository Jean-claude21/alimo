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
  let jwksUrl = "";
  const neonCalls: string[] = [];

  beforeAll(async () => {
    pool = new pg.Pool({ connectionString: url });
    await pool.query("drop schema if exists household cascade; drop schema if exists catalog cascade; drop schema if exists ops cascade; drop schema if exists market cascade");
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
      authJwksUrl: (jwksUrl = `http://127.0.0.1:${port}/jwks.json`),
      pool,
      neonAdmin: {
        apiKey: "cle-projet",
        projectId: "p",
        branchId: "b",
        fetcher: (async (url: string | URL | Request, init?: RequestInit) => {
          neonCalls.push(`${init?.method} ${String(url)}`);
          return new Response(null, { status: 204 });
        }) as typeof fetch,
      },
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

  it("rôles : lecture seule, organisateur seul à inviter et à changer les rôles", async () => {
    const { body: me } = await call("alice", "GET", "/v1/households/me");
    const h = me.householdId;
    const inv = await call("alice", "POST", `/v1/households/${h}/invitations`, { role: "lecture" });
    await call("dan", "GET", "/v1/households/me");
    await call("dan", "POST", `/v1/invitations/${inv.body.code}/accept`);
    const dan = await call("dan", "GET", "/v1/households/me");
    expect(dan.body.role).toBe("lecture");
    const write = await call("dan", "PUT", `/v1/households/${h}/state`, { baseVersion: dan.body.version, state: {} });
    expect(write).toEqual({ status: 403, body: { error: "read_only" } });
    expect((await call("bob", "POST", `/v1/households/${h}/invitations`)).status).toBe(403);
    expect((await call("bob", "PATCH", `/v1/households/${h}/members/dan`, { role: "membre" })).status).toBe(403);

    expect((await call("dan", "PATCH", `/v1/households/${h}/members/me`, { name: "Dan" })).status).toBe(200);
    const list = await call("bob", "GET", `/v1/households/${h}/members`);
    expect(list.body.members.map((m: { id: string; role: string }) => [m.id, m.role])).toEqual([
      ["alice", "organisateur"],
      ["bob", "membre"],
      ["dan", "lecture"],
    ]);
    expect(list.body.members.find((m: { id: string }) => m.id === "dan").name).toBe("Dan");
    expect(JSON.stringify(list.body)).not.toContain("@test.local");

    expect((await call("alice", "PATCH", `/v1/households/${h}/members/dan`, { role: "membre" })).status).toBe(200);
    const last = await call("alice", "PATCH", `/v1/households/${h}/members/alice`, { role: "membre" });
    expect(last).toEqual({ status: 409, body: { error: "last_organizer" } });
    expect((await call("alice", "DELETE", `/v1/households/${h}/members/me`)).status).toBe(409);
  });

  it("quitter le foyer, ou en être retiré par l'organisateur", async () => {
    const { body: me } = await call("alice", "GET", "/v1/households/me");
    const h = me.householdId;
    expect((await call("bob", "DELETE", `/v1/households/${h}/members/dan`)).status).toBe(403);
    expect((await call("alice", "DELETE", `/v1/households/${h}/members/dan`)).status).toBe(200);
    expect((await call("dan", "GET", `/v1/households/${h}/state`)).status).toBe(404);
    const fresh = await call("dan", "GET", "/v1/households/me");
    expect(fresh.body.householdId).not.toBe(h);
    expect((await call("dan", "DELETE", `/v1/households/${fresh.body.householdId}/members/me`)).status).toBe(422);
  });

  it("purge ce qui dépasse sa durée de conservation, avec le jeton d'exploitation", async () => {
    const ops = createApp({
      environment: "local",
      contentDir: `${root}/apps/alimo/assets/content`,
      pool,
      opsToken: "jeton-ops",
    });
    await pool.query("insert into ops.errors (at, kind, message) values (now() - interval '100 days', 'vieux', 'x'), (now(), 'recent', 'y')");
    expect((await ops.request("/v1/ops/retention", { method: "POST" })).status).toBe(403);
    const res = await ops.request("/v1/ops/retention", { method: "POST", headers: { authorization: "Bearer jeton-ops" } });
    expect(res.status).toBe(200);
    const body = (await res.json()) as { deleted: Record<string, number> };
    expect(body.deleted.errors).toBe(1);
    const left = await pool.query("select kind from ops.errors where kind in ('vieux', 'recent')");
    expect(left.rows).toEqual([{ kind: "recent" }]);
  });

  it("refuse un jeton absent ou faux", async () => {
    expect((await app.request("/v1/households/me")).status).toBe(401);
    const bad = await app.request("/v1/households/me", { headers: { authorization: "Bearer abc" } });
    expect(bad.status).toBe(401);
  });

  it("prix par zone : partagés sans nom, montrés à partir de 3 foyers, classés pour l'équipe", async () => {
    const ticket = (price: number) => ({
      zone: "93",
      date: new Date().toISOString().slice(0, 10),
      store: "Marché",
      lines: [
        { name: "Riz long", quantity: 1, unit: "kg", priceCents: price },
        { name: "Tomates", quantity: 500, unit: "g", priceCents: 150 },
      ],
    });
    expect((await call("alice", "POST", "/v1/zone-prices/contributions", { zone: "00", date: "2026-01-01", lines: [] })).status).toBe(400);
    expect((await call("alice", "POST", "/v1/zone-prices/contributions", ticket(180))).body).toEqual({ stored: 2 });
    // Le même ticket renvoyé ne compte pas deux fois.
    expect((await call("alice", "POST", "/v1/zone-prices/contributions", ticket(180))).body).toEqual({ stored: 0 });
    await call("bob", "POST", "/v1/zone-prices/contributions", ticket(200));
    const two = await call("bob", "GET", "/v1/zone-prices?zone=93&name=riz%20long");
    expect(two.body.prices).toEqual([]);
    await call("carol", "POST", "/v1/zone-prices/contributions", ticket(220));
    const three = await call("bob", "GET", "/v1/zone-prices?zone=93&name=Riz%20Long");
    expect(three.body.prices[0]).toMatchObject({ per: "kg", medianCents: 200, contributors: 3 });
    const tomatoes = await call("bob", "GET", "/v1/zone-prices?zone=93&name=tomates");
    expect(tomatoes.body.prices[0]).toMatchObject({ per: "kg", medianCents: 300 });
    expect((await call("bob", "GET", "/v1/zone-prices?zone=94&name=riz%20long")).body.prices).toEqual([]);

    const ops = createApp({ environment: "local", contentDir: `${root}/apps/alimo/assets/content`, pool, opsToken: "jeton-ops" });
    expect((await ops.request("/v1/ops/prices")).status).toBe(403);
    const res = await ops.request("/v1/ops/prices?zone=93", { headers: { authorization: "Bearer jeton-ops" } });
    const body = (await res.json()) as Record<string, any>;
    expect(body.zones[0]).toMatchObject({ zone: "93", contributors: 3 });
    expect(body.zones[0].products.map((p: any) => p.key)).toEqual(["riz long", "tomates"]);
    expect(JSON.stringify(body)).not.toMatch(/alice|bob|carol/);

    // Carol retire ses prix : le riz repasse sous le seuil.
    expect((await call("carol", "DELETE", "/v1/zone-prices/contributions")).body).toEqual({ deleted: 2 });
    expect((await call("bob", "GET", "/v1/zone-prices?zone=93&name=riz%20long")).body.prices).toEqual([]);
    await call("carol", "POST", "/v1/zone-prices/contributions", ticket(220));
  });

  it("MCP avec un jeton personnel : lit et modifie le foyer, lecture seule respectée, révocable", async () => {
    const mcp = async (token: string | null, name: string, args: Record<string, unknown> = {}) => {
      const res = await app.request("/mcp", {
        method: "POST",
        headers: {
          "content-type": "application/json",
          accept: "application/json, text/event-stream",
          ...(token ? { authorization: `Bearer ${token}` } : {}),
        },
        body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: name === "list" ? "tools/list" : "tools/call", params: name === "list" ? {} : { name, arguments: args } }),
      });
      const raw = await res.text();
      if (res.status !== 200) return { status: res.status, raw };
      const line = raw.split("\n").find((l) => l.startsWith("data: "));
      const msg = JSON.parse(line ? line.slice(6) : raw);
      const content = msg.result?.content?.[0]?.text;
      return { status: 200, raw, msg, data: content && content.startsWith("{") ? JSON.parse(content) : content, isError: msg.result?.isError };
    };
    const { body: me } = await call("alice", "GET", "/v1/households/me");
    const reader = await call("alice", "POST", "/v1/me/tokens", { name: "Claude lecture" });
    const writer = await call("alice", "POST", "/v1/me/tokens", { name: "Claude", write: true });
    expect(writer.body.token).toMatch(/^alimo_/);
    const listed = await call("alice", "GET", "/v1/me/tokens");
    expect(listed.body.tokens).toHaveLength(2);
    expect(JSON.stringify(listed.body)).not.toContain(writer.body.token);
    const stored = await pool.query("select token_hash from household.access_tokens where id = $1", [writer.body.id]);
    expect(stored.rows[0].token_hash).not.toContain("alimo_");

    expect((await mcp("alimo_faux", "list")).status).toBe(401);
    const tools = await mcp(writer.body.token, "list");
    for (const t of ["household_summary", "list_stock", "calendar", "suggest_meals", "add_to_stock", "record_purchase", "set_equipment"]) {
      expect(tools.raw).toContain(t);
    }
    const anonymous = await mcp(null, "list");
    expect(anonymous.raw).not.toContain("household_summary");

    const before = (await call("alice", "GET", `/v1/households/${me.householdId}/state`)).body.version;
    const denied = await mcp(reader.body.token, "add_to_stock", { items: [{ name: "Yaourts", quantity: 4, zone: "frigo" }] });
    expect(denied.isError).toBe(true);
    expect(denied.data).toContain("lecture seule");

    const added = await mcp(writer.body.token, "add_to_stock", {
      items: [{ name: "Yaourts", quantity: 4, zone: "frigo", expiry: "2026-12-06", dateKind: "dlc" }],
    });
    expect(added.data.result.added).toBe(1);
    const after = await call("alice", "GET", `/v1/households/${me.householdId}/state`);
    expect(after.body.version).toBe(before + 1);
    expect(after.body.state.lots.map((l: any) => l.name)).toContain("Yaourts");
    const log = await pool.query("select summary from household.state_log where household_id = $1 order by version desc limit 1", [me.householdId]);
    expect(log.rows[0].summary).toMatchObject({ via: "mcp", tool: "add_to_stock" });

    await mcp(writer.body.token, "set_equipment", { equipment: ["plaques", "micro-ondes"] });
    const summary = await mcp(writer.body.token, "household_summary");
    expect(summary.data.equipment).toEqual(["Plaques de cuisson", "Micro-ondes"]);
    // Sans four, pas de gratin proposé.
    const meals = await mcp(writer.body.token, "suggest_meals", { limit: 15 });
    expect(meals.data.recipes.every((r: any) => !r.equipment.includes("four"))).toBe(true);
    const cal = await mcp(writer.body.token, "calendar", { days: 60 });
    expect(cal.data.items.some((i: any) => i.food === "Yaourts" && i.kind === "deadline")).toBe(true);

    const used = await mcp(writer.body.token, "use_food", { lot: "yaourts", quantity: 1 });
    expect(used.data.result).toMatchObject({ used: 1, left: 3 });
    const bought = await mcp(writer.body.token, "record_purchase", {
      store: "Marché",
      lines: [{ name: "Riz", quantity: 1, unit: "kg", priceCents: 189 }],
    });
    expect(bought.data.result.totalCents).toBe(189);

    // Fay entre en lecture seule : son jeton « écriture » n'écrit pas pour autant.
    const inv = await call("alice", "POST", `/v1/households/${me.householdId}/invitations`, { role: "lecture" });
    await call("fay", "POST", `/v1/invitations/${inv.body.code}/accept`);
    const fayToken = await call("fay", "POST", "/v1/me/tokens", { name: "IA", write: true });
    const fayWrite = await mcp(fayToken.body.token, "add_to_shopping_list", { items: [{ name: "Pain" }] });
    expect(fayWrite.data).toContain("lecture seule");
    await call("fay", "DELETE", `/v1/households/${me.householdId}/members/me`);

    expect((await call("alice", "DELETE", `/v1/me/tokens/${writer.body.id}`)).status).toBe(200);
    expect((await mcp(writer.body.token, "list")).status).toBe(401);
    expect((await call("fay", "DELETE", `/v1/me/tokens/${reader.body.id}`)).status).toBe(404);
  });

  it("exporte les données de la personne", async () => {
    const res = await app.request("/v1/me/export", { headers: { authorization: `Bearer ${await sign("bob")}` } });
    expect(res.status).toBe(200);
    const body = (await res.json()) as Record<string, any>;
    expect(body.account.id).toBe("bob");
    expect(body.households[0]).toMatchObject({ role: "membre", members: 2 });
    expect(body.households[0].state.lots[0].name).toBe("Œufs");
    expect(body.sharedPrices).toHaveLength(2);
    expect(body.aiTokens).toEqual([]);
  });

  it("ne supprime rien si Neon Auth refuse la suppression", async () => {
    const failing = createApp({
      environment: "local",
      contentDir: `${root}/apps/alimo/assets/content`,
      authJwksUrl: jwksUrl,
      pool,
      neonAdmin: { apiKey: "k", projectId: "p", branchId: "b", fetcher: (async () => new Response("", { status: 500 })) as typeof fetch },
    });
    await call("erin", "GET", "/v1/households/me");
    const res = await failing.request("/v1/me", {
      method: "DELETE",
      headers: { authorization: `Bearer ${await sign("erin")}`, "content-type": "application/json" },
      body: JSON.stringify({ confirm: "SUPPRIMER" }),
    });
    expect(res.status).toBe(503);
    const still = await pool.query("select count(*)::int as n from household.members where user_id = 'erin'");
    expect(still.rows[0].n).toBe(1);
  });

  it("supprime le compte : foyer partagé gardé, foyer solitaire retiré, journaux anonymisés", async () => {
    const { body: me } = await call("alice", "GET", "/v1/households/me");
    await call("dave", "GET", "/v1/households/me"); // Dave a son foyer, seul.
    const refused = await call("alice", "DELETE", "/v1/me", {});
    expect(refused.status).toBe(400);
    const gone = await call("alice", "DELETE", "/v1/me", { confirm: "SUPPRIMER" });
    expect(gone.body).toMatchObject({ deleted: true, householdsRemoved: 0, householdsLeft: 1, authDeleted: true });
    expect(neonCalls).toEqual(["DELETE https://console.neon.tech/api/v2/projects/p/branches/b/auth/users/alice"]);
    const bob = await call("bob", "GET", "/v1/households/me");
    expect(bob.body).toMatchObject({ householdId: me.householdId, role: "organisateur", members: 1 });
    const traces = await pool.query("select count(*)::int as n from household.state_log where author = 'alice'");
    expect(traces.rows[0].n).toBe(0);
    // Ses prix restent dans les médianes, détachés de son compte.
    const prices = await pool.query("select count(*)::int as n, count(*) filter (where contributor = 'alice')::int as mine from market.price_observations where contributor not in ('bob', 'carol')");
    expect(prices.rows[0]).toEqual({ n: 2, mine: 0 });
    const tokens = await pool.query("select count(*)::int as n from household.access_tokens where user_id = 'alice'");
    expect(tokens.rows[0].n).toBe(0);
    const dave = await call("dave", "DELETE", "/v1/me", { confirm: "SUPPRIMER" });
    expect(dave.body).toMatchObject({ householdsRemoved: 1, householdsLeft: 0 });
    const left = await pool.query("select count(*)::int as n from household.members where user_id = 'dave'");
    expect(left.rows[0].n).toBe(0);
    const proof = await pool.query("select count(*)::int as n from household.deletions");
    expect(proof.rows[0].n).toBe(2);
  });
});
