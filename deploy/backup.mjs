#!/usr/bin/env node
// Sauvegarde d'Alimo (spec 027) : une branche Neon figée par jour, gardée 14 jours.
//   node deploy/backup.mjs --env staging            crée « sauvegarde-AAAA-MM-JJ » et élague
//   node deploy/backup.mjs --env production --list  liste les sauvegardes
// Neon garde aussi l'historique (restauration à un instant précis) : voir
// docs/operations/SAUVEGARDES.md. Aucun secret n'est affiché.
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const { values: args } = parseArgs({
  options: {
    env: { type: "string", default: "staging" },
    keep: { type: "string", default: "14" },
    list: { type: "boolean" },
  },
});
const NEON = { staging: "alimo-staging", production: "alimo" }[args.env];
if (!NEON) throw new Error(`Environnement inconnu : ${args.env}`);

const SECRETS = path.resolve(ROOT, "../.secrets");
const readEnv = (file) =>
  existsSync(file)
    ? Object.fromEntries(
        readFileSync(file, "utf8")
          .split(/\r?\n/u)
          .filter((l) => /^[A-Z][A-Z0-9_]*=/u.test(l))
          .map((l) => [l.slice(0, l.indexOf("=")), l.slice(l.indexOf("=") + 1).trim().replace(/^(["'])(.*)\1$/su, "$2")]),
      )
    : {};
const admin = readEnv(path.join(SECRETS, ".admin.env"));
const kete = readEnv(path.join(SECRETS, "kete", `${NEON}.env`));
if (!admin.NEON_PERSONAL_API_KEY) throw new Error("NEON_PERSONAL_API_KEY manque dans .secrets/.admin.env");
if (!kete.NEON_PROJECT_ID || !kete.NEON_BRANCH_ID) throw new Error(`NEON_PROJECT_ID ou NEON_BRANCH_ID manque dans .secrets/kete/${NEON}.env`);

const neon = async (route, init = {}) => {
  const res = await fetch(`https://console.neon.tech/api/v2/projects/${kete.NEON_PROJECT_ID}${route}`, {
    ...init,
    headers: { Authorization: `Bearer ${admin.NEON_PERSONAL_API_KEY}`, Accept: "application/json", "Content-Type": "application/json" },
  });
  const text = await res.text();
  if (!res.ok) throw new Error(`${init.method ?? "GET"} ${route} : HTTP ${res.status} ${text.slice(0, 300)}`);
  return text ? JSON.parse(text) : {};
};

const PREFIX = "sauvegarde-";
const { branches } = await neon("/branches");
const backups = branches.filter((b) => b.name.startsWith(PREFIX)).sort((a, b) => a.name.localeCompare(b.name));

if (args.list) {
  for (const b of backups) console.log(`${b.name}  (créée ${b.created_at})`);
  if (!backups.length) console.log("Aucune sauvegarde.");
  process.exit(0);
}

const name = `${PREFIX}${new Date().toISOString().slice(0, 10)}`;
if (backups.some((b) => b.name === name)) {
  console.log(`${name} existe déjà.`);
} else {
  // Branche sans calcul : une copie figée, qui ne coûte que la place modifiée ensuite.
  await neon("/branches", {
    method: "POST",
    body: JSON.stringify({ branch: { name, parent_id: kete.NEON_BRANCH_ID } }),
  });
  backups.push({ name });
  console.log(`Sauvegarde ${name} créée (${NEON}).`);
}

const keep = Number.parseInt(args.keep, 10);
for (const b of backups.slice(0, Math.max(0, backups.length - keep))) {
  if (!b.id) continue;
  await neon(`/branches/${b.id}`, { method: "DELETE" });
  console.log(`Ancienne sauvegarde ${b.name} supprimée.`);
}
