import { fileURLToPath } from "node:url";
import { serve } from "@hono/node-server";
import pg from "pg";
import { createApp } from "./app.js";
import { scheduleRetention } from "./ops.js";

const env = process.env;
const pool = env.DATABASE_URL
  ? new pg.Pool({ connectionString: env.DATABASE_URL, max: 4, idleTimeoutMillis: 30_000 })
  : undefined;

const port = Number(env.PORT ?? 8790);
const app = createApp({
  environment: (env.ALIMO_ENV as "staging" | "production" | undefined) ?? "local",
  authJwksUrl: env.NEON_AUTH_JWKS_URL,
  neonAuthUrl: env.NEON_AUTH_URL,
  publicOrigin: env.PUBLIC_URL ?? `http://localhost:${port}`,
  contentDir: env.ALIMO_CONTENT_DIR ?? fileURLToPath(new URL("../../apps/alimo/assets/content", import.meta.url)),
  webDir: env.ALIMO_WEB_DIR,
  pool,
  ai: { baseUrl: env.AI_BASE_URL, apiKey: env.AI_API_KEY, model: env.AI_MODEL, visionModel: env.AI_VISION_MODEL },
  opsToken: env.OPS_TOKEN,
  neonAdmin: { apiKey: env.NEON_API_KEY, projectId: env.NEON_PROJECT_ID, branchId: env.NEON_BRANCH_ID },
});

if (pool) scheduleRetention(pool);

serve({ fetch: app.fetch, port }, () => console.log(`alimo-api sur :${port}`));
