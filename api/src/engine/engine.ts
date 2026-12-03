// Moteur Food Science (TypeScript), qui fait foi côté serveur. Mêmes règles que
// packages/alimo_engine (Dart), vérifiées par engine-spec/cases (décision 0008).

export type Zone = "frigo" | "placard" | "congelateur";
export type DateKind = "none" | "dlc" | "ddm";
export type DateStatus = "none" | "ok" | "soon" | "expired";
export type Confidence = "seen" | "probable" | "check";

export interface LotEvent {
  type: string;
  date: string;
}

export interface Lot {
  name: string;
  quantity: number;
  unit: string;
  zone: Zone;
  dateKind?: DateKind;
  expiry?: string | null;
  opened?: boolean;
  lastSeen?: string;
  events?: LotEvent[];
}

export interface Ingredient {
  name: string;
  quantity: number;
  unit: string;
  optional?: boolean;
}

export interface Recipe {
  id: string;
  title: string;
  minutes: number;
  servings: number;
  kcal: number;
  ingredients: Ingredient[];
}

export const DAYS_AFTER_OPENING = 3;
export const LEFTOVER_DAYS: Record<Zone, number> = { frigo: 3, congelateur: 90, placard: 1 };
const CONFIDENCE_DAYS: Record<Zone, [number, number]> = {
  frigo: [2, 5],
  placard: [7, 30],
  congelateur: [14, 60],
};

const DAY = 86_400_000;
/** Date seule (UTC, minuit) depuis « AAAA-MM-JJ » ou une date ISO. */
export function day(value: string): number {
  return Date.UTC(+value.slice(0, 4), +value.slice(5, 7) - 1, +value.slice(8, 10));
}

export function normalize(value: string): string {
  return value
    .toLowerCase()
    .replaceAll("œ", "oe")
    .replaceAll("æ", "ae")
    .normalize("NFD")
    .replace(/[̀-ͯ]/g, "")
    .split(/[^a-z0-9]+/)
    .filter(Boolean)
    .map((w) => (w.length > 3 && w.endsWith("s") ? w.slice(0, -1) : w))
    .join(" ");
}

export function sameFood(lotName: string, ingredient: string): boolean {
  const a = normalize(lotName);
  const b = normalize(ingredient);
  if (!a || !b) return false;
  const wa = new Set(a.split(" "));
  const wb = b.split(" ");
  return a === b || wb.every((w) => wa.has(w)) || wa.has(wb[0]!);
}

export function effectiveExpiry(lot: Lot): number | null {
  let limit = lot.expiry ? day(lot.expiry) : null;
  if (lot.opened && lot.zone === "frigo") {
    const openings = (lot.events ?? []).filter((e) => e.type === "ouverture").map((e) => day(e.date));
    if (openings.length) {
      const after = Math.max(...openings) + DAYS_AFTER_OPENING * DAY;
      if (limit === null || after < limit) limit = after;
    }
  }
  return limit;
}

export function dateStatus(lot: Lot, today: string, daysBefore = 2): DateStatus {
  const limit = effectiveExpiry(lot);
  if (limit === null) return "none";
  const t = day(today);
  if (limit < t) return lot.dateKind === "ddm" ? "soon" : "expired";
  if (limit <= t + daysBefore * DAY) return "soon";
  return "ok";
}

export function confidence(lot: Lot, today: string): Confidence {
  const days = Math.round((day(today) - day(lot.lastSeen ?? today)) / DAY);
  const [seen, probable] = CONFIDENCE_DAYS[lot.zone];
  if (days <= seen) return "seen";
  if (days <= probable) return "probable";
  return "check";
}

export interface RecipeFit {
  recipe: Recipe;
  available: Ingredient[];
  missing: Ingredient[];
  usesSoon: number;
}

export function fit(recipe: Recipe, lots: Lot[], today: string): RecipeFit {
  const present = lots.filter((l) => l.quantity > 0 && dateStatus(l, today) !== "expired");
  const soon = new Set(lots.filter((l) => dateStatus(l, today) === "soon"));
  const available: Ingredient[] = [];
  const missing: Ingredient[] = [];
  let usesSoon = 0;
  for (const i of recipe.ingredients) {
    const lot = present.find((l) => sameFood(l.name, i.name));
    if (lot) {
      available.push(i);
      if (soon.has(lot)) usesSoon++;
    } else if (!i.optional) missing.push(i);
  }
  return { recipe, available, missing, usesSoon };
}

export function rankRecipes(recipes: Recipe[], lots: Lot[], today: string): RecipeFit[] {
  return recipes
    .map((r) => fit(r, lots, today))
    .sort(
      (a, b) =>
        a.missing.length - b.missing.length ||
        b.usesSoon - a.usesSoon ||
        b.available.length - a.available.length,
    );
}
