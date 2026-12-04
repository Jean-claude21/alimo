import { readFileSync } from "node:fs";
import { join } from "node:path";
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { WebStandardStreamableHTTPServerTransport } from "@modelcontextprotocol/sdk/server/webStandardStreamableHttp.js";
import { serveStatic } from "@hono/node-server/serve-static";
import { Hono } from "hono";
import type pg from "pg";
import { z } from "zod";
import { aiRoutes, type AiConfig } from "./ai.js";
import { opsRoutes } from "./ops.js";
import { authRoutes, requireUser, type AuthVariables } from "./auth.js";
import { checkFood, loadConstraintRules, type ConstraintRules } from "./engine/constraints.js";
import { confidence, dateStatus, rankRecipes, type Lot, type Recipe } from "./engine/engine.js";
import { householdRoutes } from "./household.js";
import { registerHouseholdTools } from "./mcp-household.js";
import { resolveToken, tokenRoutes, type TokenUser } from "./tokens.js";
import { priceOpsRoutes, priceRoutes } from "./prices.js";
import { privacyRoutes, type NeonAdmin } from "./privacy.js";
import { observedPrices, PRICES_SOURCE, productByGtin, RECALL_SOURCE, recalls } from "./sources/public.js";

export interface Config {
  environment: "local" | "staging" | "production";
  /** JWKS de Neon Auth : …/.well-known/jwks.json (décision 0003). */
  authJwksUrl?: string;
  /** Adresse de Neon Auth, relayée par /v1/auth. */
  neonAuthUrl?: string;
  /** Origine publique de l'app (domaine autorisé par Neon Auth). */
  publicOrigin?: string;
  contentDir: string;
  /** Build web de l'app Flutter, servie à la racine (même origine que l'API). */
  webDir?: string;
  pool?: pg.Pool;
  fetcher?: typeof fetch;
  /** Fournisseur IA compatible OpenAI ; absent = IA coupée (503). */
  ai?: AiConfig;
  /** API de gestion Neon (clé du projet) : suppression des comptes Neon Auth. */
  neonAdmin?: NeonAdmin;
  /** Jeton des indicateurs d'exploitation (/v1/ops/metrics) ; absent = route fermée. */
  opsToken?: string;
}

const lotSchema = z.object({
  name: z.string().min(1),
  quantity: z.number().nonnegative(),
  unit: z.string(),
  zone: z.enum(["frigo", "placard", "congelateur"]),
  dateKind: z.enum(["none", "dlc", "ddm"]).optional(),
  expiry: z.string().nullable().optional(),
  opened: z.boolean().optional(),
  added: z.string().optional(),
  lastSeen: z.string().optional(),
  events: z.array(z.object({ type: z.string(), date: z.string() })).optional(),
  care: z
    .object({
      id: z.string(),
      days: z.record(z.string(), z.number()).optional(),
      opened: z.number().optional(),
      thawed: z.number().optional(),
    })
    .nullable()
    .optional(),
  allergens: z.array(z.string()).optional(),
  traces: z.array(z.string()).optional(),
});

// Profil alimentaire transmis par l'appelant (spec 017) : jamais stocké ici.
const profileSchema = z.object({
  name: z.string().default("Quelqu'un"),
  allergies: z.array(z.string()).optional(),
  otherAllergies: z.array(z.string()).optional(),
  diets: z.array(z.string()).optional(),
  avoid: z.array(z.string()).optional(),
});

function today() {
  return new Date().toISOString().slice(0, 10);
}

function loadRecipes(dir: string): Recipe[] {
  return JSON.parse(readFileSync(join(dir, "recipes.json"), "utf8")) as Recipe[];
}

/** Outils partagés par le serveur MCP et, plus tard, le compagnon de l'app. */
const fold = (s: string) =>
  s.normalize("NFD").replace(/\p{Diacritic}/gu, "").replace(/œ/g, "oe").toLowerCase().replace(/\s+/g, " ").trim();

function loadFoods(dir: string) {
  const j = JSON.parse(readFileSync(join(dir, "ciqual.json"), "utf8")) as {
    source: string;
    keys: string[];
    foods: { c: number; n: string; g: string; v: (number | null)[] }[];
  };
  return {
    source: j.source,
    items: j.foods.map((f) => ({
      code: f.c,
      name: f.n,
      group: f.g,
      per100g: Object.fromEntries(j.keys.flatMap((k, i) => (f.v[i] == null ? [] : [[k, f.v[i]]]))),
      folded: fold(f.n),
    })),
  };
}

export function buildMcp(
  recipes: Recipe[],
  rules: ConstraintRules,
  household?: { pool: pg.Pool; who: TokenUser },
) {
  const server = new McpServer(
    { name: "alimo", version: "0.2.0" },
    {
      instructions: household
        ? "Alimo : la cuisine d'un foyer. Lis household_summary d'abord (membres, allergies, équipement). " +
          "Propose des repas avec suggest_meals, qui respecte les allergies et l'équipement. Avant d'écrire " +
          "(ajouter, utiliser, prévoir, acheter), dis à la personne ce que tu vas faire. Une recette n'est " +
          "jamais garantie sans risque : rappelle de vérifier les étiquettes en cas d'allergie."
        : "Alimo : fiches produits, rappels sanitaires et recettes. Avec un jeton personnel " +
          "(Profil › Connecter mon IA dans l'app), l'IA accède aussi au foyer.",
    },
  );
  server.registerTool(
    "product_by_barcode",
    {
      title: "Fiche produit",
      description: "Fiche d'un produit alimentaire par code-barres (Open Food Facts, ODbL).",
      inputSchema: { gtin: z.string().describe("Code-barres EAN, 8 à 14 chiffres") },
    },
    async ({ gtin }) => {
      const p = await productByGtin(gtin);
      return { content: [{ type: "text", text: p ? JSON.stringify(p) : "Produit introuvable." }] };
    },
  );
  server.registerTool(
    "food_recalls",
    {
      title: "Rappels sanitaires",
      description: "Rappels alimentaires officiels récents, ou ceux d'un code-barres (RappelConso, DGCCRF).",
      inputSchema: { gtin: z.string().optional() },
    },
    async ({ gtin }) => {
      const list = await recalls({ gtin, limit: 10 });
      return { content: [{ type: "text", text: JSON.stringify({ source: RECALL_SOURCE, recalls: list }) }] };
    },
  );
  server.registerTool(
    "what_to_cook",
    {
      title: "Quoi cuisiner",
      description:
        "Classe les recettes Alimo selon un stock donné : faisables d'abord, puis celles qui utilisent ce qui presse. " +
        "Avec des profils (allergies, régimes), écarte les recettes qui contiennent un allergène et signale les conflits ; " +
        "ne garantit jamais qu'une recette est sans risque. Ne modifie rien.",
      inputSchema: {
        lots: z.array(lotSchema),
        today: z.string().optional(),
        profiles: z.array(profileSchema).optional(),
      },
    },
    async ({ lots, today: t, profiles }) => {
      const members = (profiles ?? []).map(({ name, ...profile }) => ({ name, profile }));
      const ranked = rankRecipes(recipes, lots as Lot[], t ?? today())
        .map((f) => ({
          f,
          check: checkFood(rules, { names: f.recipe.ingredients.map((i) => i.name), members }),
        }))
        .filter(({ check }) => check.verdict !== "blocked" && check.verdict !== "traces")
        .slice(0, 5);
      const text = {
        notice: members.length ? rules.notice : undefined,
        recipes: ranked.map(({ f, check }) => ({
          recipe: f.recipe.title,
          minutes: f.recipe.minutes,
          missing: f.missing.map((i) => i.name),
          usesSoon: f.usesSoon,
          ...(check.hits.length
            ? { warnings: check.hits.map((h) => `${h.member} · ${h.label} : ${h.found}`) }
            : {}),
        })),
      };
      return { content: [{ type: "text", text: JSON.stringify(text) }] };
    },
  );
  if (household) registerHouseholdTools(server, { ...household, recipes, rules });
  return server;
}

export function createApp(config: Config) {
  const app = new Hono<{ Variables: AuthVariables }>();
  const recipes = loadRecipes(config.contentDir);
  const rules = loadConstraintRules(config.contentDir);
  const pool = config.pool;

  // /health ne touche jamais la base (règle d'exploitation) ; /health/db la vérifie.
  app.get("/health", (c) => c.json({ ok: true, environment: config.environment }));
  app.get("/health/db", async (c) => {
    if (!pool) return c.json({ ok: false, reason: "no_database" }, 503);
    await pool.query("select 1");
    return c.json({ ok: true });
  });

  app.route("/v1", opsRoutes(pool, config.opsToken));
  app.route("/v1", priceOpsRoutes(pool, config.opsToken));

  app.get("/v1/products/:gtin", async (c) => {
    const p = await productByGtin(c.req.param("gtin"));
    return p ? c.json(p) : c.json({ error: "not_found" }, 404);
  });

  app.get("/v1/prices/:gtin", async (c) => {
    try {
      return c.json({ source: PRICES_SOURCE, prices: await observedPrices(c.req.param("gtin"), config.fetcher) });
    } catch {
      return c.json({ error: "source_unavailable" }, 503);
    }
  });

  app.get("/v1/recalls", async (c) => {
    const gtin = c.req.query("gtin");
    try {
      return c.json({ source: RECALL_SOURCE, recalls: await recalls({ gtin }) });
    } catch {
      return c.json({ error: "source_unavailable" }, 503);
    }
  });

  app.get("/v1/recipes", (c) => c.json(recipes));

  // Repères nutritionnels des aliments bruts (table Ciqual, Anses, Licence Ouverte 2.0).
  const foods = loadFoods(config.contentDir);
  app.get("/v1/foods", (c) => {
    const q = fold(c.req.query("q") ?? "");
    if (q.length < 2) return c.json({ error: "invalid" }, 400);
    const words = q.split(" ");
    const hits = foods.items
      .filter((f) => words.every((w) => f.folded.includes(w)))
      .sort((a, b) => Number(b.folded.startsWith(q)) - Number(a.folded.startsWith(q)) || a.name.length - b.name.length)
      .slice(0, 10)
      .map(({ folded: _, ...f }) => f);
    return c.json({ source: foods.source, foods: hits });
  });

  // Évaluation du moteur qui fait foi (lecture seule).
  app.post("/v1/engine/evaluate", async (c) => {
    const body = z.object({ lots: z.array(lotSchema), today: z.string().optional() }).safeParse(await c.req.json());
    if (!body.success) return c.json({ error: "invalid", issues: body.error.issues }, 400);
    const t = body.data.today ?? today();
    const lots = body.data.lots as Lot[];
    return c.json({
      lots: lots.map((l) => ({ name: l.name, dateStatus: dateStatus(l, t), confidence: confidence(l, t) })),
      recipes: rankRecipes(recipes, lots, t).map((f) => ({
        id: f.recipe.id,
        missing: f.missing.map((i) => i.name),
        usesSoon: f.usesSoon,
      })),
    });
  });

  // Comptes : Neon Auth relayé (décision 0003).
  app.route(
    "/v1/auth",
    authRoutes({
      neonAuthUrl: config.neonAuthUrl,
      origin: config.publicOrigin ?? "http://localhost:8790",
      fetcher: config.fetcher,
    }),
  );

  // Routes du foyer : JWT Neon Auth vérifié par JWKS.
  const user = requireUser(config.authJwksUrl);
  app.use("/v1/me", user);
  app.use("/v1/households/*", user);
  app.use("/v1/invitations/*", user);
  app.use("/v1/ai/*", user);
  app.use("/v1/zone-prices", user);
  app.use("/v1/zone-prices/*", user);
  app.route("/v1/zone-prices", priceRoutes(pool));
  app.route("/v1/ai", aiRoutes({ ...config.ai, fetcher: config.ai?.fetcher ?? config.fetcher }));
  app.use("/v1/me/*", user);
  app.route("/v1/me/tokens", tokenRoutes(pool));
  app.get("/v1/me", (c) => c.json(c.get("user")));
  app.route("/v1/me", privacyRoutes(pool, { ...config.neonAdmin, fetcher: config.neonAdmin?.fetcher ?? config.fetcher }));
  app.route("/v1", householdRoutes(pool));

  // MCP (Streamable HTTP, sans état). Sans jeton : outils publics. Avec un jeton personnel
  // (« Authorization: Bearer alimo_… ») : les outils du foyer en plus (spec 025).
  app.all("/mcp", async (c) => {
    const auth = c.req.header("authorization") ?? "";
    let who: TokenUser | null = null;
    if (auth) {
      const raw = auth.replace(/^Bearer\s+/i, "").trim();
      who = pool ? await resolveToken(pool, raw) : null;
      if (!who) {
        c.header("www-authenticate", 'Bearer realm="alimo", error="invalid_token"');
        return c.json({ error: "invalid_token" }, 401);
      }
    }
    const transport = new WebStandardStreamableHTTPServerTransport({ sessionIdGenerator: undefined });
    await buildMcp(recipes, rules, who && pool ? { pool, who } : undefined).connect(transport);
    return transport.handleRequest(c.req.raw);
  });

  // L'app web (même app mobile, centrée), servie à la racine.
  if (config.webDir) {
    app.use("/*", serveStatic({ root: config.webDir }));
    app.get("*", serveStatic({ root: config.webDir, path: "index.html" }));
  }

  return app;
}
