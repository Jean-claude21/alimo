#!/usr/bin/env node
// Convertit la table Ciqual de l'ANSES (XML, Licence Ouverte 2.0) en un fichier compact pour l'app
// et l'API : apps/alimo/assets/content/ciqual.json.
//   node tools/ciqual.mjs <dossier du zip XML décompressé>
// Valeurs pour 100 g, dans l'ordre de `keys` (clés Open Food Facts). « traces » et « < x » valent 0,
// « - » (non mesuré) vaut null.
import { readdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const dir = process.argv[2];
if (!dir) throw new Error("Usage : node tools/ciqual.mjs <dossier XML Ciqual>");
const read = (prefix) => {
  const f = readdirSync(dir).find((n) => n.startsWith(prefix));
  return new TextDecoder("windows-1252").decode(readFileSync(path.join(dir, f)));
};
const records = (xml, tag) =>
  [...xml.matchAll(new RegExp(`<${tag}>([^]*?)</${tag}>`, "g"))].map(([, body]) =>
    Object.fromEntries([...body.matchAll(/<(\w+)>\s*([^<]*?)\s*<\/\1>/g)].map(([, k, v]) => [k, v])),
  );

const keys = ["energy-kcal", "carbohydrates", "sugars", "fat", "saturated-fat", "proteins", "fiber", "salt"];
const constCodes = ["328", "31000", "32000", "40000", "40302", "25000", "34100", "10004"];

const groups = new Map(records(read("alim_grp"), "ALIM_GRP").map((g) => [g.alim_ssgrp_code, g.alim_ssgrp_nom_fr]));
const values = new Map();
for (const c of records(read("compo"), "COMPO")) {
  const i = constCodes.indexOf(c.const_code);
  if (i < 0) continue;
  const raw = (c.teneur ?? "-").replace(",", ".").trim();
  const v = raw === "-" || raw === "" ? null : /^traces$|^</i.test(raw) ? 0 : Number(raw);
  if (!values.has(c.alim_code)) values.set(c.alim_code, Array(keys.length).fill(null));
  values.get(c.alim_code)[i] = Number.isFinite(v) ? Math.round(v * 100) / 100 : null;
}
const foods = records(read("alim_"), "ALIM")
  .filter((a) => a.alim_nom_fr && values.has(a.alim_code))
  .map((a) => ({ c: Number(a.alim_code), n: a.alim_nom_fr, g: groups.get(a.alim_ssgrp_code) ?? "", v: values.get(a.alim_code) }));

const out = fileURLToPath(new URL("../apps/alimo/assets/content/ciqual.json", import.meta.url));
writeFileSync(out, JSON.stringify({ source: "Table Ciqual 2020, Anses · Licence Ouverte 2.0", keys, foods }));
console.log(`${foods.length} aliments → ${out}`);
