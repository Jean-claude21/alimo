import { describe, expect, it } from "vitest";
import { aiRoutes, parseRecipe, parseShopping } from "../src/ai.js";
import { createApp } from "../src/app.js";

const reply = (content: string) => (async () => new Response(JSON.stringify({ choices: [{ message: { content } }] }))) as typeof fetch;
const cfg = { baseUrl: "https://ia.test/v1", apiKey: "k", model: "m" };

describe("IA (fournisseur compatible OpenAI)", () => {
  it("garde seulement les lignes valides", async () => {
    const lines = await parseShopping(
      { ...cfg, fetcher: reply('Voici : {"lines":[{"name":"Lait demi-écrémé","quantity":1,"unit":"L","zone":"frigo"},{"name":"","quantity":-2,"unit":"x","zone":"lune"}]}') },
      "LAIT DEMI ECR 1L 1,15",
    );
    expect(lines).toEqual([{ name: "Lait demi-écrémé", quantity: 1, unit: "L", zone: "frigo" }]);
  });

  it("répond 503 sans clé, et la route exige un compte", async () => {
    const off = aiRoutes({});
    expect(await (await off.request("/status")).json()).toEqual({ available: false, vision: false });
    const res = await off.request("/shopping-lines", { method: "POST", body: JSON.stringify({ text: "deux tomates" }) });
    expect(res.status).toBe(503);
    const app = createApp({ environment: "local", contentDir: "../apps/alimo/assets/content", ai: cfg });
    // Sans Neon Auth configuré, les routes à compte sont fermées (FR-005).
    expect((await app.request("/v1/ai/status")).status).toBe(503);
  });

  it("répond 503 si le fournisseur tombe", async () => {
    const down = aiRoutes({ ...cfg, fetcher: (async () => new Response("", { status: 429 })) as typeof fetch });
    const res = await down.request("/shopping-lines", { method: "POST", body: JSON.stringify({ text: "deux tomates" }) });
    expect(res.status).toBe(503);
    expect(await res.json()).toEqual({ error: "ai_unavailable" });
  });

  it("range une recette, et refuse une réponse qui ne tient pas", async () => {
    const good = JSON.stringify({
      title: "Sauce gombo",
      minutes: 80,
      servings: 6,
      ingredients: [{ name: "Gombos", quantity: 300, unit: "g" }],
      steps: [{ text: "Coupe les gombos.", timer: null }],
    });
    expect((await parseRecipe({ ...cfg, fetcher: reply(good) }, "Sauce gombo..."))?.title).toBe("Sauce gombo");
    expect(await parseRecipe({ ...cfg, fetcher: reply('{"title":""}') }, "x")).toBeNull();
    const app = aiRoutes({ ...cfg, fetcher: reply('{"title":""}') });
    const res = await app.request("/recipe", { method: "POST", body: JSON.stringify({ text: "Une recette assez longue" }) });
    expect(res.status).toBe(422);
  });
});
