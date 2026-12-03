// Allergies, régimes et « à éviter » (spec 017). Miroir de packages/alimo_engine/lib/src/constraints.dart,
// vérifié par engine-spec/cases/constraints.json. Mots-clés : contraintes.json (contenu Alimo).
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { normalize } from "./engine.js";

export type Verdict = "ok" | "unknown" | "verify" | "conflict" | "traces" | "blocked";
const ORDER: Verdict[] = ["ok", "unknown", "verify", "conflict", "traces", "blocked"];

export interface FoodProfile {
  allergies?: string[];
  otherAllergies?: string[];
  diets?: string[];
  avoid?: string[];
  goal?: string;
}

export interface Hit {
  member: string;
  verdict: Verdict;
  id: string;
  label: string;
  found: string;
}

interface AllergenRule {
  id: string;
  label: string;
  off?: string[];
  words: string[];
  except?: string[];
}
interface DietRule {
  id: string;
  label: string;
  allergens?: string[];
  diets?: string[];
  words?: string[];
  caution?: string[];
  except?: string[];
}
export interface ConstraintRules {
  version: string;
  notice: string;
  allergens: AllergenRule[];
  diets: DietRule[];
}

export function loadConstraintRules(contentDir: string): ConstraintRules {
  return JSON.parse(readFileSync(join(contentDir, "contraintes.json"), "utf8")) as ConstraintRules;
}

// Sans accents, « pâté » et « pâtes » se confondent : on garde le pâté à part.
const PATE = /pâtés?(?!\p{L})/gu;
const tokens = (s: string) =>
  normalize(s.toLowerCase().replace(PATE, " patemeat "))
    .split(" ")
    .filter(Boolean);

function at(hay: string[], k: string[], i: number): boolean {
  return k.every((w, j) => hay[i + j] === w);
}

function without(t: string[], except: string[]): string[] {
  const out = [...t];
  for (const e of except) {
    const k = tokens(e);
    if (!k.length) continue;
    for (let i = 0; i + k.length <= out.length; i++) {
      if (at(out, k, i)) for (let j = 0; j < k.length; j++) out[i + j] = "";
    }
  }
  return out;
}

function has(t: string[], word: string): boolean {
  const k = tokens(word);
  if (!k.length) return false;
  for (let i = 0; i + k.length <= t.length; i++) if (at(t, k, i)) return true;
  return false;
}

function match(names: string[], words: string[], except: string[]): string | null {
  for (const n of names) {
    const t = without(tokens(n), except);
    if (words.some((w) => has(t, w))) return n;
  }
  return null;
}

export interface CheckInput {
  names: string[];
  members: { name: string; profile: FoodProfile }[];
  declared?: string[];
  traces?: string[];
  known?: boolean;
}

export interface ConstraintCheck {
  checked: boolean;
  verdict: Verdict;
  hits: Hit[];
}

export function checkFood(rules: ConstraintRules, input: CheckInput): ConstraintCheck {
  const declared = new Set(input.declared ?? []);
  const traces = new Set(input.traces ?? []);
  const known = input.known ?? true;
  const hits: Hit[] = [];
  let checked = false;
  const allergen = (id: string) => rules.allergens.find((a) => a.id === id);
  const dietRule = (id: string) => rules.diets.find((d) => d.id === id);

  for (const m of input.members) {
    const p = m.profile;
    const allergies = p.allergies ?? [];
    const other = p.otherAllergies ?? [];
    const diets = p.diets ?? [];
    const avoid = p.avoid ?? [];
    if (!allergies.length && !other.length && !diets.length && !avoid.length && !p.goal) continue;
    checked = true;
    let safetyHit = false;

    for (const id of allergies) {
      const a = allergen(id);
      if (!a) continue;
      const found = declared.has(id) ? "déclaré par la source" : match(input.names, a.words, a.except ?? []);
      if (found) {
        hits.push({ member: m.name, verdict: "blocked", id, label: a.label, found });
        safetyHit = true;
      } else if (traces.has(id)) {
        hits.push({ member: m.name, verdict: "traces", id, label: a.label, found: "traces possibles" });
        safetyHit = true;
      }
    }
    for (const w of other) {
      const found = match(input.names, [w], []);
      if (found) {
        hits.push({ member: m.name, verdict: "blocked", id: w, label: w, found });
        safetyHit = true;
      }
    }
    if ((allergies.length || other.length) && !known && !safetyHit) {
      hits.push({ member: m.name, verdict: "unknown", id: "", label: "Ingrédients inconnus", found: "" });
    }

    const seen = new Set<string>();
    const diet = (id: string, label: string): void => {
      const d = dietRule(id);
      if (!d || seen.has(id)) return;
      seen.add(id);
      for (const aid of d.allergens ?? []) {
        const a = allergen(aid);
        if (!a) continue;
        const found = declared.has(aid)
          ? "déclaré par la source"
          : match(input.names, a.words, [...(a.except ?? []), ...(d.except ?? [])]);
        if (found) {
          hits.push({ member: m.name, verdict: "conflict", id, label, found });
          return;
        }
      }
      const found = match(input.names, d.words ?? [], d.except ?? []);
      if (found) {
        hits.push({ member: m.name, verdict: "conflict", id, label, found });
        return;
      }
      for (const sub of d.diets ?? []) diet(sub, label);
      const verify = match(input.names, d.caution ?? [], d.except ?? []);
      if (verify && !hits.some((h) => h.member === m.name && h.id === id)) {
        hits.push({ member: m.name, verdict: "verify", id, label, found: verify });
      }
    };
    for (const id of diets) diet(id, dietRule(id)?.label ?? id);
    for (const w of avoid) {
      const found = match(input.names, [w], []);
      if (found) hits.push({ member: m.name, verdict: "conflict", id: w, label: w, found });
    }
  }
  const verdict = hits.reduce<Verdict>((v, h) => (ORDER.indexOf(h.verdict) > ORDER.indexOf(v) ? h.verdict : v), "ok");
  return { checked, verdict, hits };
}
