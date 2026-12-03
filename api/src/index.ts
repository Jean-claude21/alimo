import { fileURLToPath } from "node:url";
import { serve } from "@hono/node-server";
import pg from "pg";
import { createApp } from "./app.js";

const env = process.env;
const pool = env.DATABASE_URL ? new pg.Pool({ connectionString: env.DATABASE_URL, max: 4, idleTimeoutMillis: 30_000 }) : null;

const app = createApp({
  environment: (env.ALIMO_ENV as "staging" | "production" | undefined) ?? "local",
  authJwksUrl: env.NEON_AUTH_JWKS_URL,
  contentDir: env.ALIMO_CONTENT_DIR ?? fileURLToPath(new URL("../../apps/alimo/assets/content", import.meta.url)),
  checkDb: pool ? async () => void (await pool.query("select 1")) : undefined,
});

const port = Number(env.PORT ?? 8790);
serve({ fetch: app.fetch, port }, () => console.log(`alimo-api sur :${port}`));
