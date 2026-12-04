// Outils MCP du foyer (spec 025) : avec un jeton personnel, l'IA de la personne lit la cuisine,
// les dates, la liste, la semaine et l'équipement, et peut (jeton en écriture) ajouter des
// aliments, des courses, un achat avec ses prix, prévoir un repas ou noter ce qui a été utilisé.
// Chaque écriture fait une nouvelle version de la mémoire du foyer ; l'app la reprend à sa
// prochaine relève. Les propositions de recettes tiennent compte des profils et de l'équipement.
import { randomUUID } from "node:crypto";
import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import type pg from "pg";
import { z } from "zod";
import { checkFood, type ConstraintRules, type FoodProfile } from "./engine/constraints.js";
import { dateStatus, deadline, rankRecipes, sameFood, type Lot, type Recipe } from "./engine/engine.js";
import { changeState, householdOf, readState, type State } from "./household.js";
import type { TokenUser } from "./tokens.js";

/** Même catalogue que l'app (packages/alimo_engine/lib/src/equipment.dart). */
export const EQUIPMENT: Record<string, string> = {
  plaques: "Plaques de cuisson",
  four: "Four",
  "micro-ondes": "Micro-ondes",
  mixeur: "Mixeur ou blender",
  batteur: "Batteur ou robot",
  autocuiseur: "Autocuiseur",
  vapeur: "Cuit-vapeur",
  grill: "Grill ou barbecue",
  friteuse: "Friteuse",
  wok: "Wok",
};

type Row = Record<string, any>;
type FullRecipe = Recipe & { equipment?: string[]; tags?: string[]; steps?: { text: string }[]; personal?: boolean };

const ZONES = ["frigo", "placard", "congelateur"] as const;
const UNITS = ["pièces", "g", "kg", "mL", "L", "pots", "portions", "paquets", "bouteilles"];
const DAY = 86_400_000;

const iso = (ms: number) => new Date(ms).toISOString().slice(0, 10);
const todayIso = () => iso(Date.now());
const list = (s: State, k: string) => ((s[k] as Row[] | undefined) ?? []).filter((x) => x && typeof x === "object");
const text = (v: unknown) => ({ content: [{ type: "text" as const, text: typeof v === "string" ? v : JSON.stringify(v) }] });
const fail = (msg: string) => ({ ...text(msg), isError: true });

function members(s: State) {
  return list(s, "members").map((m) => ({
    name: String(m.name ?? "Quelqu'un"),
    profile: (m.profile ?? {}) as FoodProfile,
  }));
}

function equipmentOf(s: State) {
  return new Set(((s.equipment as string[] | undefined) ?? []).filter((e) => typeof e === "string"));
}

function lotView(l: Row, today: string) {
  const d = deadline(l as Lot);
  return {
    id: l.id,
    name: l.name,
    quantity: l.quantity,
    unit: l.unit,
    zone: l.zone,
    opened: Boolean(l.opened),
    ...(d ? { deadline: iso(d.date), deadlineKind: d.kind, safety: d.safety } : {}),
    status: dateStatus(l as Lot, today),
    ...(l.priceCents != null ? { priceCents: l.priceCents } : {}),
  };
}

function findLot(s: State, ref: string) {
  const lots = list(s, "lots");
  return lots.find((l) => l.id === ref) ?? lots.find((l) => sameFood(String(l.name), ref));
}

export function registerHouseholdTools(
  server: McpServer,
  ctx: { pool: pg.Pool; who: TokenUser; recipes: FullRecipe[]; rules: ConstraintRules },
) {
  const { pool, who } = ctx;

  const home = async () => {
    const h = await householdOf(pool, who.userId);
    if (!h) return null;
    return { ...h, ...(await readState(pool, h.householdId)) };
  };

  /** Écrit dans le foyer, si le jeton et le rôle le permettent. */
  const write = async <T>(
    tool: string,
    change: (s: State) => { result: T; summary?: Record<string, unknown> } | null,
  ): Promise<{ error: string } | { version: number; result: T }> => {
    if (!who.canWrite) return { error: "Ce jeton est en lecture seule. Crée un jeton « lecture et écriture » dans l'app." };
    const h = await householdOf(pool, who.userId);
    if (!h) return { error: "Aucun foyer pour ce compte. Ouvre l'app une fois connecté." };
    const out = await changeState(pool, h.householdId, who.userId, (s) => {
      const r = change(s);
      return r ? { result: r.result, summary: { tool, ...r.summary } } : null;
    });
    if (out.status === "ok") return { version: out.version, result: out.result };
    return {
      error: { read_only: "Ton rôle dans le foyer est en lecture seule.", not_found: "Foyer introuvable.", unchanged: "Rien à changer." }[
        out.status
      ],
    };
  };

  const allRecipes = (s: State): FullRecipe[] => [
    ...ctx.recipes,
    ...list(s, "recipes").map((r) => ({ ...(r as FullRecipe), personal: true })),
  ];

  // --- Lecture ----------------------------------------------------------------------------

  server.registerTool(
    "household_summary",
    {
      title: "Mon foyer",
      description:
        "Vue d'ensemble du foyer Alimo : membres et leurs contraintes alimentaires (allergies, régimes, " +
        "à éviter), équipement de cuisine, budget de la semaine, nombre d'aliments et ce qui presse. " +
        "À lire en premier pour proposer des repas cohérents.",
      inputSchema: {},
    },
    async () => {
      const h = await home();
      if (!h) return fail("Aucun foyer pour ce compte.");
      const s = h.state;
      const today = todayIso();
      const lots = list(s, "lots");
      const weekAgo = Date.now() - 7 * DAY;
      const spent = list(s, "purchases")
        .filter((p) => Date.parse(p.date) >= weekAgo)
        .reduce((n, p) => n + (Number(p.totalCents) || 0), 0);
      const owned = equipmentOf(s);
      return text({
        role: h.role,
        writable: who.canWrite && h.role !== "lecture",
        members: members(s).map((m) => ({
          name: m.name,
          allergies: [...(m.profile.allergies ?? []), ...(m.profile.otherAllergies ?? [])],
          diets: m.profile.diets ?? [],
          avoid: m.profile.avoid ?? [],
        })),
        equipment: owned.size
          ? [...owned].map((id) => EQUIPMENT[id] ?? id)
          : "Non renseigné : ne suppose rien, demande si une recette exige un appareil.",
        weeklyBudgetCents: s.weeklyBudgetCents ?? null,
        spentLast7DaysCents: spent,
        stock: { total: lots.length, soon: lots.filter((l) => dateStatus(l as Lot, today) !== "ok" && dateStatus(l as Lot, today) !== "none").length },
        shoppingItems: list(s, "shopping").filter((i) => !i.checked).length,
        plannedMeals: list(s, "plan").filter((p) => String(p.day) >= today).length,
      });
    },
  );

  server.registerTool(
    "list_stock",
    {
      title: "Ma cuisine",
      description:
        "Les aliments du foyer (frigo, placard, congélateur) avec quantité, échéance qui fait foi " +
        "(date imprimée, ouverture, congélation, estimation) et état : ok, soon (à utiliser vite), expired.",
      inputSchema: { zone: z.enum(ZONES).optional() },
    },
    async ({ zone }) => {
      const h = await home();
      if (!h) return fail("Aucun foyer pour ce compte.");
      const today = todayIso();
      const lots = list(h.state, "lots")
        .filter((l) => !zone || l.zone === zone)
        .map((l) => lotView(l, today))
        .sort((a, b) => (a.deadline ?? "9999").localeCompare(b.deadline ?? "9999"));
      return text({ today, lots });
    },
  );

  server.registerTool(
    "calendar",
    {
      title: "Calendrier du foyer",
      description:
        "Ce qui a une date sur les prochains jours : échéances des aliments (dates de péremption, " +
        "ouvert, décongelé), rappels posés sur un aliment, repas prévus. Les échéances de sécurité d'abord.",
      inputSchema: { days: z.number().int().min(1).max(60).default(7) },
    },
    async ({ days }) => {
      const h = await home();
      if (!h) return fail("Aucun foyer pour ce compte.");
      const s = h.state;
      const from = Date.parse(todayIso());
      const to = from + days * DAY;
      const titles = new Map(allRecipes(s).map((r) => [r.id, r.title]));
      const items: Row[] = [];
      for (const l of list(s, "lots")) {
        const d = deadline(l as Lot);
        if (d && d.date <= to) {
          items.push({ day: iso(d.date), kind: "deadline", food: l.name, lotId: l.id, deadlineKind: d.kind, safety: d.safety, overdue: d.date < from });
        }
        for (const e of (l.events as Row[] | undefined) ?? []) {
          const r = e.reminder ? Date.parse(String(e.reminder).slice(0, 10)) : NaN;
          if (r >= from && r <= to) items.push({ day: iso(r), kind: "reminder", food: l.name, lotId: l.id, note: e.note ?? "" });
        }
      }
      for (const p of list(s, "plan")) {
        const d = Date.parse(String(p.day).slice(0, 10));
        if (d >= from && d <= to) {
          items.push({ day: iso(d), kind: "meal", recipe: titles.get(p.recipeId) ?? p.recipeId, recipeId: p.recipeId, slot: p.slot, servings: p.servings });
        }
      }
      items.sort((a, b) => a.day.localeCompare(b.day) || Number(b.safety ?? false) - Number(a.safety ?? false));
      return text({ from: iso(from), to: iso(to), items });
    },
  );

  server.registerTool(
    "shopping_list",
    {
      title: "Liste de courses",
      description: "La liste de courses du foyer : articles à acheter et articles déjà cochés.",
      inputSchema: {},
    },
    async () => {
      const h = await home();
      if (!h) return fail("Aucun foyer pour ce compte.");
      return text({
        items: list(h.state, "shopping").map((i) => ({
          id: i.id,
          name: i.name,
          quantity: i.quantity,
          unit: i.unit,
          checked: Boolean(i.checked),
          ...(i.forMeals ? { forMeals: i.forMeals } : {}),
        })),
      });
    },
  );

  server.registerTool(
    "suggest_meals",
    {
      title: "Quoi cuisiner chez nous",
      description:
        "Recettes Alimo et recettes du foyer classées avec le stock du foyer : faisables d'abord, puis " +
        "celles qui utilisent ce qui presse. Écarte celles qui contiennent un allergène d'un membre et " +
        "celles qui demandent un appareil que le foyer n'a pas. Ne garantit jamais qu'une recette est sans risque.",
      inputSchema: { limit: z.number().int().min(1).max(15).default(6) },
    },
    async ({ limit }) => {
      const h = await home();
      if (!h) return fail("Aucun foyer pour ce compte.");
      const s = h.state;
      const today = todayIso();
      const owned = equipmentOf(s);
      const people = members(s).filter((m) => Object.keys(m.profile).length);
      const ranked = rankRecipes(allRecipes(s), list(s, "lots") as Lot[], today)
        .map((f) => {
          const r = f.recipe as FullRecipe;
          return {
            f,
            r,
            lacks: owned.size ? (r.equipment ?? []).filter((e) => !owned.has(e)) : [],
            check: checkFood(ctx.rules, { names: r.ingredients.map((i) => i.name), members: people }),
          };
        })
        .filter(({ check, lacks }) => check.verdict !== "blocked" && check.verdict !== "traces" && lacks.length === 0)
        .slice(0, limit);
      return text({
        notice: people.length ? ctx.rules.notice : undefined,
        equipmentKnown: owned.size > 0,
        recipes: ranked.map(({ f, r, check }) => ({
          id: r.id,
          title: r.title,
          minutes: r.minutes,
          servings: r.servings,
          personal: Boolean(r.personal),
          equipment: r.equipment ?? [],
          missing: f.missing.map((i) => i.name),
          usesSoon: f.usesSoon,
          ...(check.hits.length ? { warnings: check.hits.map((x) => `${x.member} · ${x.label} : ${x.found}`) } : {}),
        })),
      });
    },
  );

  server.registerTool(
    "get_recipe",
    {
      title: "Recette",
      description: "Ingrédients, étapes et équipement d'une recette Alimo ou du foyer, par identifiant.",
      inputSchema: { id: z.string() },
    },
    async ({ id }) => {
      const h = await home();
      const r = (h ? allRecipes(h.state) : ctx.recipes).find((x) => x.id === id);
      return r ? text(r) : fail("Recette introuvable.");
    },
  );

  // --- Écriture ---------------------------------------------------------------------------

  const itemSchema = z.object({
    name: z.string().trim().min(1).max(120),
    quantity: z.number().positive().max(100_000).default(1),
    unit: z.string().max(20).default("pièces"),
  });

  server.registerTool(
    "add_to_shopping_list",
    {
      title: "Ajouter aux courses",
      description: "Ajoute des articles à la liste de courses du foyer (un article déjà présent et non coché prend la nouvelle quantité).",
      inputSchema: { items: z.array(itemSchema).min(1).max(40) },
    },
    async ({ items }) => {
      const out = await write("add_to_shopping_list", (s) => {
        const shopping = list(s, "shopping");
        let added = 0;
        for (const it of items) {
          const same = shopping.find((x) => !x.checked && sameFood(String(x.name), it.name));
          if (same) {
            same.quantity = it.quantity;
            same.unit = it.unit;
          } else {
            shopping.push({ id: randomUUID(), name: it.name, quantity: it.quantity, unit: it.unit, priceCents: null, checked: false });
            added++;
          }
        }
        s.shopping = shopping;
        return { result: { added, updated: items.length - added }, summary: { items: items.length } };
      });
      return "error" in out ? fail(out.error) : text(out);
    },
  );

  server.registerTool(
    "add_to_stock",
    {
      title: "Ranger des aliments",
      description:
        "Ajoute des aliments à la cuisine du foyer. Indique la zone et, si elle est connue, la date " +
        "imprimée (dateKind dlc = à consommer jusqu'au, ddm = de préférence avant) et le prix payé.",
      inputSchema: {
        items: z
          .array(
            itemSchema.extend({
              zone: z.enum(ZONES).default("frigo"),
              expiry: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional(),
              dateKind: z.enum(["dlc", "ddm"]).optional(),
              priceCents: z.number().int().min(1).max(100_000).optional(),
            }),
          )
          .min(1)
          .max(40),
      },
    },
    async ({ items }) => {
      const today = todayIso();
      const out = await write("add_to_stock", (s) => {
        const lots = list(s, "lots");
        const ids: string[] = [];
        for (const it of items) {
          const id = randomUUID();
          ids.push(id);
          lots.push({
            id,
            name: it.name,
            quantity: it.quantity,
            unit: UNITS.includes(it.unit) ? it.unit : it.unit || "pièces",
            zone: it.zone,
            added: today,
            lastSeen: today,
            dateKind: it.expiry ? (it.dateKind ?? "dlc") : "none",
            expiry: it.expiry ?? null,
            lotNumber: "",
            gtin: "",
            opened: false,
            events: [{ type: "achat", date: today }],
            ...(it.priceCents ? { priceCents: it.priceCents, boughtQuantity: it.quantity } : {}),
          });
        }
        s.lots = lots;
        return { result: { added: ids.length, ids }, summary: { lots: ids.length } };
      });
      return "error" in out ? fail(out.error) : text(out);
    },
  );

  server.registerTool(
    "use_food",
    {
      title: "Noter ce qui a été utilisé",
      description:
        "Retire de la cuisine ce qui a été mangé, jeté ou donné. Sans quantité, l'aliment est fini. " +
        "lot : identifiant (list_stock) ou nom.",
      inputSchema: {
        lot: z.string().min(1),
        quantity: z.number().positive().optional(),
        outcome: z.enum(["eaten", "lost", "given"]).default("eaten"),
      },
    },
    async ({ lot, quantity, outcome }) => {
      const today = todayIso();
      const out = await write("use_food", (s) => {
        const l = findLot(s, lot);
        if (!l) return null;
        const used = Math.min(quantity ?? l.quantity, l.quantity);
        const left = l.quantity - used;
        const value =
          l.priceCents != null && l.boughtQuantity > 0 ? Math.round((l.priceCents * used) / l.boughtQuantity) : undefined;
        const outcomes = list(s, "outcomes");
        outcomes.push({ lotId: l.id, name: l.name, kind: outcome, date: today, quantity: used, unit: l.unit, ...(value != null ? { valueCents: value } : {}) });
        s.outcomes = outcomes.slice(-600);
        if (left <= 0) {
          s.lots = list(s, "lots").filter((x) => x.id !== l.id);
        } else {
          l.quantity = left;
          l.lastSeen = today;
          const type = { eaten: "utilisation", lost: "perte", given: "don" }[outcome];
          l.events = [...((l.events as Row[]) ?? []), { type, date: today }];
        }
        return { result: { food: l.name, used, left: Math.max(0, left), unit: l.unit }, summary: { outcome } };
      });
      if ("error" in out && out.error === "Rien à changer.") return fail("Aliment introuvable dans la cuisine.");
      return "error" in out ? fail(out.error) : text(out);
    },
  );

  server.registerTool(
    "plan_meal",
    {
      title: "Prévoir un repas",
      description: "Prévoit une recette (identifiant de suggest_meals ou get_recipe) un jour donné, midi ou soir.",
      inputSchema: {
        recipeId: z.string(),
        day: z.string().regex(/^\d{4}-\d{2}-\d{2}$/),
        slot: z.enum(["midi", "soir"]).default("soir"),
        servings: z.number().int().min(1).max(20).default(2),
      },
    },
    async ({ recipeId, day, slot, servings }) => {
      const h = await home();
      if (!h) return fail("Aucun foyer pour ce compte.");
      const r = allRecipes(h.state).find((x) => x.id === recipeId);
      if (!r) return fail("Recette introuvable.");
      const out = await write("plan_meal", (s) => {
        const plan = list(s, "plan").filter((p) => !(String(p.day).slice(0, 10) === day && p.slot === slot));
        plan.push({ id: randomUUID(), recipeId, day, servings, slot });
        plan.sort((a, b) => String(a.day).localeCompare(String(b.day)) || (a.slot === "midi" ? -1 : 1));
        s.plan = plan;
        return { result: { planned: r.title, day, slot, servings }, summary: {} };
      });
      return "error" in out ? fail(out.error) : text(out);
    },
  );

  server.registerTool(
    "record_purchase",
    {
      title: "Enregistrer un achat",
      description:
        "Enregistre des courses avec leurs prix (ticket, facture) : budget et suivi des prix. Avec " +
        "addToStock, les articles entrent aussi en cuisine (zone devinée : frigo par défaut).",
      inputSchema: {
        store: z.string().trim().max(60).default(""),
        date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional(),
        lines: z.array(itemSchema.extend({ priceCents: z.number().int().min(1).max(100_000) })).min(1).max(60),
        totalCents: z.number().int().min(1).max(1_000_000).optional(),
        addToStock: z.boolean().default(false),
      },
    },
    async ({ store, date, lines, totalCents, addToStock }) => {
      const day = date ?? todayIso();
      const out = await write("record_purchase", (s) => {
        const purchases = list(s, "purchases");
        const total = totalCents ?? lines.reduce((n, l) => n + l.priceCents, 0);
        purchases.push({
          id: randomUUID(),
          date: day,
          totalCents: total,
          items: lines.map((l) => l.name),
          store,
          lines: lines.map((l) => ({ name: l.name, quantity: l.quantity, unit: l.unit, priceCents: l.priceCents })),
        });
        s.purchases = purchases;
        if (addToStock) {
          const lots = list(s, "lots");
          for (const l of lines) {
            lots.push({
              id: randomUUID(),
              name: l.name,
              quantity: l.quantity,
              unit: l.unit,
              zone: "frigo",
              added: day,
              lastSeen: day,
              dateKind: "none",
              expiry: null,
              lotNumber: "",
              gtin: "",
              opened: false,
              events: [{ type: "achat", date: day }],
              priceCents: l.priceCents,
              boughtQuantity: l.quantity,
            });
          }
          s.lots = lots;
        }
        return { result: { totalCents: total, lines: lines.length, addedToStock: addToStock }, summary: { lines: lines.length } };
      });
      return "error" in out ? fail(out.error) : text(out);
    },
  );

  server.registerTool(
    "set_equipment",
    {
      title: "Équipement de cuisine",
      description:
        `Déclare ce que le foyer a pour cuisiner (remplace la liste). Identifiants : ${Object.entries(EQUIPMENT)
          .map(([id, label]) => `${id} (${label})`)
          .join(", ")}.`,
      inputSchema: { equipment: z.array(z.enum(Object.keys(EQUIPMENT) as [string, ...string[]])).max(20) },
    },
    async ({ equipment }) => {
      const out = await write("set_equipment", (s) => {
        s.equipment = [...new Set(equipment)];
        return { result: { equipment: (s.equipment as string[]).map((e) => EQUIPMENT[e]) }, summary: {} };
      });
      return "error" in out ? fail(out.error) : text(out);
    },
  );
}
