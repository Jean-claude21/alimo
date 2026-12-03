import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { checkFood, loadConstraintRules } from "../src/engine/constraints.js";
import { confidence, dateStatus, deadline, sameFood, type Lot } from "../src/engine/engine.js";

// Rejoue les cas partagés de engine-spec/cases (décision 0008).
const dir = join(import.meta.dirname, "../../engine-spec/cases");
for (const file of readdirSync(dir)) {
  const spec = JSON.parse(readFileSync(join(dir, file), "utf8"));
  if (spec.rule === "constraints") {
    const rules = loadConstraintRules(join(import.meta.dirname, "../../apps/alimo/assets/content"));
    describe("constraints", () => {
      for (const c of spec.cases) {
        it(c.name, () => {
          const r = checkFood(rules, {
            names: c.names,
            members: [{ name: "X", profile: c.profile }],
            declared: c.declared,
            traces: c.traces,
            known: c.known,
          });
          const got = !r.checked ? "none" : r.hits.length ? r.hits.map((h) => `${h.verdict}:${h.id}`).sort().join(",") : "ok";
          expect(got).toBe(c.expect);
        });
      }
    });
    continue;
  }
  describe(spec.rule, () => {
    for (const c of spec.cases) {
      it(c.name, () => {
        const lot: Lot = { name: "aliment", quantity: 1, unit: "pièces", added: "2026-11-01", ...c.lot };
        const d = deadline(lot);
        const got =
          spec.rule === "dateStatus"
            ? dateStatus(lot, spec.today)
            : spec.rule === "deadline"
              ? d
                ? `${d.kind} ${new Date(d.date).toISOString().slice(0, 10)}`
                : "none"
              : confidence(lot, spec.today);
        expect(got).toBe(c.expect);
      });
    }
  });
}

it("correspondance lot ↔ ingrédient", () => {
  expect(sameFood("Tomates en grappe", "tomate")).toBe(true);
  expect(sameFood("Œufs", "oeuf")).toBe(true);
  expect(sameFood("Pâtes", "tomate")).toBe(false);
  expect(sameFood("Pâtes", "Pâte brisée")).toBe(false);
  expect(sameFood("Pommes", "Pommes de terre")).toBe(false);
  expect(sameFood("Lait demi-écrémé", "Lait de coco")).toBe(false);
  expect(sameFood("Steak haché", "Viande hachée")).toBe(true);
  expect(sameFood("Emmental", "Emmental râpé")).toBe(true);
});
