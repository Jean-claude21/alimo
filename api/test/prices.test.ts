import { describe, expect, it } from "vitest";
import { productKey, unitPrice, ZONE } from "../src/prices.js";

describe("prix par zone", () => {
  it("range les produits sous une même clé", () => {
    expect(productKey("  Pâtes  Penne ")).toBe("pates penne");
    expect(productKey("Œufs bio x6")).toBe("oeufs bio x6");
  });

  it("ramène le prix au kilo, au litre ou à la pièce", () => {
    expect(unitPrice(150, 500, "g")).toEqual({ cents: 300, per: "kg" });
    expect(unitPrice(99, 1.5, "L")).toEqual({ cents: 66, per: "L" });
    expect(unitPrice(120, 330, "mL")).toEqual({ cents: 364, per: "L" });
    expect(unitPrice(300, 6, "pièces")).toEqual({ cents: 50, per: "pièce" });
    expect(unitPrice(300, 2, "paquets")).toBeNull();
  });

  it("ne connaît que les départements", () => {
    for (const z of ["01", "13", "2A", "2B", "75", "95", "971", "976"]) expect(ZONE.test(z)).toBe(true);
    for (const z of ["00", "20", "96", "977", "750", "1"]) expect(ZONE.test(z)).toBe(false);
  });
});
