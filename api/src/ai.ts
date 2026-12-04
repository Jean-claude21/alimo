// Point d'entrée IA d'Alimo (feuille de route : saisies, compagnon, capture). Un seul fournisseur
// compatible OpenAI (Cloudflare Workers AI, Mistral, Groq, OpenRouter…), choisi par la config.
// L'IA propose, la personne confirme : rien n'est écrit dans la mémoire du foyer ici.
// Sans clé, les routes répondent 503 `ai_not_configured` et l'app garde ses règles locales.
import { Hono } from "hono";
import { z } from "zod";
import type { AuthVariables } from "./auth.js";

export interface AiConfig {
  /** Base compatible OpenAI, sans « /chat/completions ». */
  baseUrl?: string;
  apiKey?: string;
  model?: string;
  /** Modèle qui lit les images (étiquettes) ; absent = pas de lecture d'image. */
  visionModel?: string;
  fetcher?: typeof fetch;
}

const lineSchema = z.object({
  name: z.string().min(1).max(80),
  quantity: z.number().positive().max(10_000),
  unit: z.enum(["pièces", "g", "kg", "mL", "L", "pots", "paquets", "bouteilles", "portions"]),
  zone: z.enum(["frigo", "placard", "congelateur"]),
});
export type AiLine = z.infer<typeof lineSchema>;

const PROMPT = `Tu aides une application de cuisine française à lire une liste de courses.
Le texte vient d'une dictée ou d'un ticket de caisse (OCR, parfois bruité).
Réponds UNIQUEMENT par un objet JSON : {"lines":[{"name":…,"quantity":…,"unit":…,"zone":…}]}.
- name : aliment en français courant et bien orthographié (corrige les erreurs de lecture : « POIX » → « Pois »), majuscule au premier mot seulement, sans marque, prix ni format (« Lait demi-écrémé », « Petits pois surgelés »).
- quantity : nombre ; unit parmi pièces, g, kg, mL, L, pots, paquets, bouteilles, portions.
- zone : frigo (frais, laitages, viandes, œufs, légumes fragiles), congelateur (surgelés), sinon placard.
- Ignore les lignes de caisse (total, TVA, paiement, remise, magasin, date).
- N'invente aucun article absent du texte.`;

export function aiAvailable(cfg: AiConfig) {
  return Boolean(cfg.baseUrl && cfg.apiKey && cfg.model);
}

async function chatJson(cfg: AiConfig, system: string, text: string, maxTokens: number): Promise<unknown> {
  const call = (jsonMode: boolean) =>
    (cfg.fetcher ?? fetch)(`${cfg.baseUrl!.replace(/\/$/, "")}/chat/completions`, {
      method: "POST",
      headers: { authorization: `Bearer ${cfg.apiKey}`, "content-type": "application/json" },
      body: JSON.stringify({
        model: cfg.model,
        temperature: 0,
        max_tokens: maxTokens,
        ...(jsonMode ? { response_format: { type: "json_object" } } : {}),
        messages: [
          { role: "system", content: system },
          { role: "user", content: text },
        ],
      }),
      signal: AbortSignal.timeout(30_000),
    });
  // Certains fournisseurs refusent le mode JSON : on réessaie sans, le prompt suffit.
  let res = await call(true);
  if (res.status === 400) res = await call(false);
  if (!res.ok) throw new Error(`ai_http_${res.status}`);
  const body = (await res.json()) as { choices?: { message?: { content?: unknown } }[] };
  const content = body.choices?.[0]?.message?.content;
  const raw = typeof content === "string" ? content : JSON.stringify(content ?? {});
  return JSON.parse(raw.slice(raw.indexOf("{"), raw.lastIndexOf("}") + 1)) as unknown;
}

/** Transforme un texte libre en lignes d'achats à relire. */
export async function parseShopping(cfg: AiConfig, text: string): Promise<AiLine[]> {
  const json = (await chatJson(cfg, PROMPT, text, 1200)) as { lines?: unknown[] };
  // On ne garde que les lignes valides : une réponse à moitié fausse ne casse pas tout.
  return (json.lines ?? []).flatMap((l) => {
    const p = lineSchema.safeParse(l);
    return p.success ? [p.data] : [];
  });
}

const RECIPE_PROMPT = `Tu aides une application de cuisine française à ranger la recette d'un foyer.
Le texte vient d'un copier-coller, d'une dictée ou d'une note : garde ses mots, ne réécris pas la recette.
Réponds UNIQUEMENT par un objet JSON :
{"title":…,"minutes":…,"servings":…,"ingredients":[{"name":…,"quantity":…,"unit":…,"optional":false}],"steps":[{"text":…,"timer":null}]}
- title : nom du plat tel qu'écrit. minutes : temps total (préparation + cuisson), entier. servings : portions (4 si rien n'est dit).
- ingredients : name en français courant, majuscule au premier mot ; quantity nombre ; unit parmi pièces, g, kg, mL, cL, L, c. à soupe, c. à café, boîtes, tranches, gousses, sachets, paquets, pincée, pots, au goût.
  « au goût » pour sel, poivre, piment sans quantité, avec optional true.
- steps : une action par étape, à la deuxième personne ; timer = minutes d'attente ou de cuisson citées dans l'étape, sinon null.
- N'invente ni ingrédient, ni étape, ni quantité absente du texte.`;

const recipeSchema = z.object({
  title: z.string().trim().min(1).max(80),
  minutes: z.number().int().positive().max(24 * 60),
  servings: z.number().int().positive().max(40),
  ingredients: z
    .array(
      z.object({
        name: z.string().trim().min(1).max(80),
        quantity: z.number().positive().max(10_000),
        unit: z.string().trim().min(1).max(20),
        optional: z.boolean().optional(),
      }),
    )
    .max(40),
  steps: z
    .array(z.object({ text: z.string().trim().min(1).max(600), timer: z.number().int().positive().max(24 * 60).nullish() }))
    .max(30),
});
export type AiRecipe = z.infer<typeof recipeSchema>;

/** Range le texte d'une recette du foyer (spec 007). Null si la réponse ne tient pas. */
export async function parseRecipe(cfg: AiConfig, text: string): Promise<AiRecipe | null> {
  const p = recipeSchema.safeParse(await chatJson(cfg, RECIPE_PROMPT, text, 2000));
  return p.success ? p.data : null;
}

const LABEL_PROMPT = `Recopie le texte imprimé lisible sur cette étiquette d'aliment, ligne par ligne, tel quel.
Garde les dates, les mentions (« à consommer jusqu'au », « de préférence avant », « fabriqué le », « lot »).
N'ajoute rien, n'interprète rien, ne complète aucune date illisible. Réponds uniquement par le texte.`;

/** Transcrit le texte d'une photo d'étiquette. Les règles (DLC, DDM, fabrication) restent dans l'app. */
export async function readLabelImage(cfg: AiConfig, image: string): Promise<string> {
  const res = await (cfg.fetcher ?? fetch)(`${cfg.baseUrl!.replace(/\/$/, "")}/chat/completions`, {
    method: "POST",
    headers: { authorization: `Bearer ${cfg.apiKey}`, "content-type": "application/json" },
    body: JSON.stringify({
      model: cfg.visionModel,
      temperature: 0,
      max_tokens: 600,
      messages: [
        { role: "system", content: LABEL_PROMPT },
        { role: "user", content: [{ type: "image_url", image_url: { url: image } }] },
      ],
    }),
    signal: AbortSignal.timeout(45_000),
  });
  if (!res.ok) throw new Error(`ai_http_${res.status}`);
  const body = (await res.json()) as { choices?: { message?: { content?: unknown } }[] };
  const content = body.choices?.[0]?.message?.content;
  return typeof content === "string" ? content.slice(0, 4000) : "";
}

/** Routes /v1/ai : réservées aux comptes connectés (le quota gratuit est partagé). */
export function aiRoutes(cfg: AiConfig) {
  const app = new Hono<{ Variables: AuthVariables }>();
  app.get("/status", (c) => c.json({ available: aiAvailable(cfg), vision: aiAvailable(cfg) && Boolean(cfg.visionModel) }));
  app.post("/label-text", async (c) => {
    if (!aiAvailable(cfg) || !cfg.visionModel) return c.json({ error: "ai_not_configured" }, 503);
    const body = z
      .object({ image: z.string().regex(/^data:image\/(jpeg|png|webp);base64,/).max(2_000_000) })
      .safeParse(await c.req.json().catch(() => null));
    if (!body.success) return c.json({ error: "invalid" }, 400);
    try {
      return c.json({ text: await readLabelImage(cfg, body.data.image) });
    } catch {
      return c.json({ error: "ai_unavailable" }, 503);
    }
  });
  app.post("/shopping-lines", async (c) => {
    if (!aiAvailable(cfg)) return c.json({ error: "ai_not_configured" }, 503);
    const body = z.object({ text: z.string().trim().min(2).max(4000) }).safeParse(await c.req.json().catch(() => null));
    if (!body.success) return c.json({ error: "invalid" }, 400);
    try {
      return c.json({ lines: await parseShopping(cfg, body.data.text) });
    } catch {
      return c.json({ error: "ai_unavailable" }, 503);
    }
  });
  app.post("/recipe", async (c) => {
    if (!aiAvailable(cfg)) return c.json({ error: "ai_not_configured" }, 503);
    const body = z.object({ text: z.string().trim().min(10).max(8000) }).safeParse(await c.req.json().catch(() => null));
    if (!body.success) return c.json({ error: "invalid" }, 400);
    try {
      const recipe = await parseRecipe(cfg, body.data.text);
      return recipe ? c.json({ recipe }) : c.json({ error: "ai_unreadable" }, 422);
    } catch {
      return c.json({ error: "ai_unavailable" }, 503);
    }
  });
  return app;
}
