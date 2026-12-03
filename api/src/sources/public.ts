// Sources publiques (décision 0009). Open Food Facts en direct avec cache, en
// attendant le miroir local (spec 005) ; RappelConso V2 de la DGCCRF.

export interface Product {
  gtin: string;
  name: string;
  brand: string;
  quantity: string;
  ingredients: string;
  allergens: string[];
  /** Étiquettes Open Food Facts brutes (« en:milk ») des allergènes et des traces déclarés. */
  allergenTags: string[];
  traceTags: string[];
  imageUrl: string | null;
  per100g: Record<string, number>;
  nutriScore: string | null;
  nova: number | null;
  source: string;
}

export interface Recall {
  id: string;
  title: string;
  brand: string;
  published: string;
  reason: string;
  url: string;
  identification: string;
  gtin: string | null;
}

const UA = "Alimo/0.1 (application foyer)";
const productCache = new Map<string, { at: number; value: Product | null }>();
const HOUR = 3_600_000;

export async function productByGtin(gtin: string, fetcher: typeof fetch = fetch): Promise<Product | null> {
  const code = gtin.replace(/\D/g, "");
  if (code.length < 8) return null;
  const hit = productCache.get(code);
  if (hit && Date.now() - hit.at < 24 * HOUR) return hit.value;
  const fields =
    "product_name_fr,product_name,brands,quantity,ingredients_text_fr,ingredients_text,allergens_tags,traces_tags,image_front_url,nutriments,nutriscore_grade,nova_group";
  const res = await fetcher(`https://world.openfoodfacts.org/api/v2/product/${code}.json?fields=${fields}`, {
    headers: { "User-Agent": UA },
    signal: AbortSignal.timeout(10_000),
  });
  if (!res.ok) return null;
  const body = (await res.json()) as { product?: Record<string, unknown> };
  const p = body.product;
  let value: Product | null = null;
  if (p) {
    const n = (p.nutriments ?? {}) as Record<string, unknown>;
    const s = (k: string) => (typeof p[k] === "string" ? (p[k] as string).trim() : "");
    const per100g: Record<string, number> = {};
    for (const k of ["energy-kcal", "carbohydrates", "sugars", "fat", "saturated-fat", "proteins", "fiber", "salt"]) {
      const v = n[`${k}_100g`];
      if (typeof v === "number") per100g[k] = v;
    }
    value = {
      gtin: code,
      name: s("product_name_fr") || s("product_name") || `Produit ${code}`,
      brand: s("brands"),
      quantity: s("quantity"),
      ingredients: s("ingredients_text_fr") || s("ingredients_text"),
      allergens: ((p.allergens_tags as string[] | undefined) ?? []).map((a) => a.split(":").pop()!.replaceAll("-", " ")),
      allergenTags: (p.allergens_tags as string[] | undefined) ?? [],
      traceTags: (p.traces_tags as string[] | undefined) ?? [],
      imageUrl: typeof p.image_front_url === "string" ? p.image_front_url : null,
      per100g,
      nutriScore: /^[a-e]$/.test(s("nutriscore_grade")) ? s("nutriscore_grade") : null,
      nova: typeof p.nova_group === "number" && p.nova_group >= 1 && p.nova_group <= 4 ? p.nova_group : null,
      source: "Open Food Facts, licence ODbL",
    };
  }
  productCache.set(code, { at: Date.now(), value });
  return value;
}

const RECALLS =
  "https://data.economie.gouv.fr/api/explore/v2.1/catalog/datasets/rappelconso-v2-gtin-trie/records";
export const RECALL_SOURCE = "RappelConso, DGCCRF · Licence Ouverte 2.0";

export async function recalls(
  params: { gtin?: string; limit?: number },
  fetcher: typeof fetch = fetch,
): Promise<Recall[]> {
  const q = new URLSearchParams({
    select:
      "numero_fiche,libelle,date_publication,lien_vers_la_fiche_rappel,motif_rappel,marque_produit,identification_produits,gtin",
    order_by: "date_publication desc",
    limit: String(Math.min((params.limit ?? 20) * 3, 100)),
  });
  if (params.gtin) q.set("where", `gtin=${params.gtin.replace(/\D/g, "")}`);
  else q.set("refine", 'categorie_produit:"alimentation"');
  const res = await fetcher(`${RECALLS}?${q}`, { signal: AbortSignal.timeout(10_000) });
  if (!res.ok) throw new Error(`RappelConso indisponible (${res.status})`);
  const body = (await res.json()) as { results: Record<string, unknown>[] };
  const seen = new Set<string>();
  const out: Recall[] = [];
  for (const r of body.results) {
    const id = String(r.numero_fiche ?? r.lien_vers_la_fiche_rappel ?? "");
    if (seen.has(id)) continue;
    seen.add(id);
    out.push({
      id,
      title: String(r.libelle ?? ""),
      brand: String(r.marque_produit ?? ""),
      published: String(r.date_publication ?? ""),
      reason: String(r.motif_rappel ?? ""),
      url: String(r.lien_vers_la_fiche_rappel ?? ""),
      identification: String(r.identification_produits ?? ""),
      gtin: r.gtin == null ? null : String(r.gtin),
    });
  }
  return out.slice(0, params.limit ?? 20);
}
