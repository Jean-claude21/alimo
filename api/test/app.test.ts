import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { createApp } from "../src/app.js";

const app = createApp({
  environment: "local",
  contentDir: fileURLToPath(new URL("../../apps/alimo/assets/content", import.meta.url)),
});

it("/health répond sans base", async () => {
  const res = await app.request("/health");
  expect(await res.json()).toEqual({ ok: true, environment: "local" });
});

it("le moteur classe les recettes selon le stock", async () => {
  const res = await app.request("/v1/engine/evaluate", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({
      today: "2026-12-03",
      lots: [
        { name: "Œufs", quantity: 6, unit: "pièces", zone: "frigo", lastSeen: "2026-12-03" },
        { name: "Beurre", quantity: 200, unit: "g", zone: "frigo", lastSeen: "2026-12-03" },
      ],
    }),
  });
  const body = (await res.json()) as { recipes: { id: string; missing: string[] }[] };
  expect(body.recipes[0]).toEqual({ id: "omelette-herbes", missing: [], usesSoon: 0 });
});

it("/v1/me refuse sans Neon Auth configuré", async () => {
  expect((await app.request("/v1/me")).status).toBe(503);
});

it("MCP expose les trois outils", async () => {
  const res = await app.request("/mcp", {
    method: "POST",
    headers: { "content-type": "application/json", accept: "application/json, text/event-stream" },
    body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "tools/list", params: {} }),
  });
  const text = await res.text();
  for (const name of ["product_by_barcode", "food_recalls", "what_to_cook"]) expect(text).toContain(name);
});

it("MCP « quoi cuisiner » écarte les recettes qui contiennent un allergène", async () => {
  const res = await app.request("/mcp", {
    method: "POST",
    headers: { "content-type": "application/json", accept: "application/json, text/event-stream" },
    body: JSON.stringify({
      jsonrpc: "2.0",
      id: 2,
      method: "tools/call",
      params: {
        name: "what_to_cook",
        arguments: {
          today: "2026-12-03",
          lots: [{ name: "Œufs", quantity: 6, unit: "pièces", zone: "frigo" }],
          profiles: [{ name: "Lina", allergies: ["oeufs"] }],
        },
      },
    }),
  });
  const text = await res.text();
  expect(text).not.toContain("Omelette");
  expect(text).not.toContain("Chakchouka");
  expect(text).toContain("Soupe de légumes");
  expect(text).toContain("garantit");
});

describe("repères Ciqual", () => {
  it("trouve un aliment brut et cite la source", async () => {
    const res = await app.request("/v1/foods?q=tomate%20crue");
    expect(res.status).toBe(200);
    const body = (await res.json()) as { source: string; foods: { name: string; per100g: Record<string, number> }[] };
    expect(body.source).toContain("Ciqual");
    expect(body.foods[0]?.name).toBe("Tomate, crue");
    expect(body.foods[0]?.per100g["energy-kcal"]).toBeCloseTo(19.3, 1);
  });
});

describe("prix observés (Open Prices)", () => {
  it("relaie les prix français de l'année, avec la source", async () => {
    const recent = new Date(Date.now() - 10 * 24 * 3_600_000).toISOString().slice(0, 10);
    const fetcher = (async () =>
      new Response(
        JSON.stringify({
          items: [
            { price: 4.05, date: recent, price_is_discounted: false, location: { osm_brand: "Carrefour City", osm_address_city: "Nancy", osm_address_country_code: "FR" } },
            { price: 3.5, date: recent, price_is_discounted: true, location: { osm_name: "Rewe", osm_address_country_code: "DE" } },
            { price: 2, date: "2019-01-01", location: { osm_address_country_code: "FR" } },
          ],
        }),
      )) as typeof fetch;
    const res = await createApp({ environment: "local", contentDir: fileURLToPath(new URL("../../apps/alimo/assets/content", import.meta.url)), fetcher }).request("/v1/prices/3017620422003");
    expect(res.status).toBe(200);
    const body = (await res.json()) as { source: string; prices: Array<{ cents: number; store: string }> };
    expect(body.source).toContain("Open Prices");
    expect(body.prices).toEqual([{ cents: 405, date: recent, store: "Carrefour City", city: "Nancy", discounted: false }]);
  });
});
