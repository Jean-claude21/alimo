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
  added?: string;
  lastSeen?: string;
  events?: LotEvent[];
  care?: Care | null;
}

/** Repères de conservation appliqués au lot (registre conservation.json, spec 006). */
export interface Care {
  id: string;
  days?: Partial<Record<Zone, number>>;
  opened?: number;
  thawed?: number;
}

export type DeadlineKind = "printed" | "opened" | "frozen" | "thawed" | "estimate";
export interface Deadline {
  date: number;
  kind: DeadlineKind;
  /** Limite de sécurité : dépassée, on ne consomme pas. */
  safety: boolean;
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

/** Noms composés qui désignent un autre aliment que leur premier mot. Miroir de `distinctFoods` (Dart). */
export const DISTINCT_FOODS = [
  "pate brisee",
  "pate feuilletee",
  "pate sablee",
  "pate a pizza",
  "pate d arachide",
  "lait de coco",
  "creme de coco",
  "pomme de terre",
  "fromage blanc",
  "sauce soja",
  "sauce tomate",
  "patate douce",
  "haricot vert",
  "pain de mie",
];

/** Deux façons de dire le même aliment. Miroir de `foodAliases` (Dart). */
export const FOOD_ALIASES: Record<string, string> = { "steak hache": "viande hachee" };

function foodKey(value: string): string {
  let v = normalize(value);
  for (const [from, to] of Object.entries(FOOD_ALIASES)) v = ` ${v} `.replaceAll(` ${from} `, ` ${to} `).trim();
  return v;
}

export function sameFood(lotName: string, ingredient: string): boolean {
  const a = foodKey(lotName);
  const b = foodKey(ingredient);
  if (!a || !b) return false;
  if (a === b) return true;
  for (const c of DISTINCT_FOODS) {
    if (` ${a} `.includes(` ${c} `) !== ` ${b} `.includes(` ${c} `)) return false;
  }
  const wa = new Set(a.split(" "));
  const wb = b.split(" ");
  return a === b || wb.every((w) => wa.has(w)) || wa.has(wb[0]!);
}

const OPENING = new Set(["ouverture", "decoupe", "transfert"]);

function lastOf(lot: Lot, type: string): number | null {
  const d = (lot.events ?? []).filter((e) => e.type === type).map((e) => day(e.date));
  return d.length ? Math.max(...d) : null;
}

/** L'échéance qui fait foi : date imprimée et délai après ouverture calculés à part, le plus
 *  proche gagne ; la congélation ne remet pas l'historique à zéro. Miroir de `deadline` (Dart). */
export function deadline(lot: Lot): Deadline | null {
  const frozenAt = lastOf(lot, "congelation");
  const thawedAt = lastOf(lot, "decongelation");
  const thawed = thawedAt !== null && (frozenAt === null || thawedAt >= frozenAt) && lot.zone !== "congelateur";
  const added = day(lot.added ?? "2000-01-01");
  const printed: Deadline | null = lot.expiry
    ? { date: day(lot.expiry), kind: "printed", safety: lot.dateKind !== "ddm" }
    : null;

  if (lot.zone === "congelateur") {
    const freezer = lot.care?.days?.congelateur;
    if (frozenAt !== null) return { date: frozenAt + (freezer ?? 90) * DAY, kind: "frozen", safety: false };
    if (printed) return printed;
    return freezer == null ? null : { date: added + freezer * DAY, kind: "estimate", safety: false };
  }

  const candidates: Deadline[] = [];
  if (thawed) candidates.push({ date: thawedAt! + (lot.care?.thawed ?? 1) * DAY, kind: "thawed", safety: true });
  else if (printed) candidates.push(printed);
  const openings = lot.opened
    ? (lot.events ?? [])
        .filter((e) => OPENING.has(e.type))
        .map((e) => day(e.date))
        .filter((d) => !thawed || d >= thawedAt!)
    : [];
  const openDays = lot.care?.opened ?? (lot.zone === "frigo" ? DAYS_AFTER_OPENING : null);
  if (openings.length && openDays != null) {
    candidates.push({ date: Math.min(...openings) + openDays * DAY, kind: "opened", safety: lot.zone === "frigo" });
  }
  const estimate = lot.care?.days?.[lot.zone];
  if (!printed && !thawed && estimate != null) candidates.push({ date: added + estimate * DAY, kind: "estimate", safety: false });
  if (!candidates.length) return null;
  candidates.sort((a, b) => a.date - b.date || Number(b.safety) - Number(a.safety));
  return candidates[0]!;
}

export function effectiveExpiry(lot: Lot): number | null {
  return deadline(lot)?.date ?? null;
}

export function dateStatus(lot: Lot, today: string, daysBefore = 2): DateStatus {
  const d = deadline(lot);
  if (!d) return "none";
  const t = day(today);
  if (d.date < t) return d.safety ? "expired" : "soon";
  if (d.date <= t + daysBefore * DAY) return "soon";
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
