import { expect, test } from "vitest";
import { createApp } from "../src/app.js";
import { scrub } from "../src/ops.js";
import { fileURLToPath } from "node:url";

const contentDir = fileURLToPath(new URL("../../apps/alimo/assets/content", import.meta.url));

test("config sans base : tout est allumé", async () => {
  const app = createApp({ environment: "local", contentDir });
  expect(await (await app.request("/v1/config")).json()).toEqual({ flags: {} });
});

test("télémétrie validée, rien de personnel", async () => {
  const app = createApp({ environment: "local", contentDir });
  const ok = await app.request("/v1/telemetry", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ events: [{ name: "lot.added", count: 3, day: "2026-12-03" }] }),
  });
  expect(ok.status).toBe(200);
  const bad = await app.request("/v1/telemetry", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ events: [{ name: "Jean Dupont", count: 1, day: "2026-12-03" }] }),
  });
  expect(bad.status).toBe(400);
  expect(scrub("échec pour jean@exemple.fr jeton eyJa.b.c id 12345678")).toBe("échec pour <email> jeton <jeton> id <n>");
});

test("indicateurs fermés sans jeton", async () => {
  const app = createApp({ environment: "local", contentDir, opsToken: "secret" });
  expect((await app.request("/v1/ops/metrics")).status).toBe(403);
  expect((await app.request("/v1/ops/metrics", { headers: { authorization: "Bearer faux" } })).status).toBe(403);
});
