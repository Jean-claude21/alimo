#!/usr/bin/env node
// Déploie un environnement d'Alimo sur Coolify, depuis le dépôt public (deploy/Dockerfile).
//   node deploy/deploy.mjs --env staging [--branch 001-socle]   (Neon alimo-staging, branche git staging)
//   node deploy/deploy.mjs --env production                     (Neon alimo, branche git main)
// Règles Kete (../REGLES.md) : un projet Neon par environnement, adresses dans
// ../.secrets/kete/<projet>.env. Ce script ne crée ni base ni branche Neon ; il autorise le
// domaine dans Neon Auth, règle Coolify (variables, domaine) et déploie. Aucun secret n'est affiché.
import { randomBytes } from "node:crypto";
import { appendFileSync, existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const { values: args } = parseArgs({
  options: { env: { type: "string", default: "staging" }, branch: { type: "string" }, "no-deploy": { type: "boolean" } },
});
const TARGETS = {
  staging: { neon: "alimo-staging", git: "staging", app: "alimo-staging", domain: "https://alimo-staging.kete.digital" },
  production: { neon: "alimo", git: "main", app: "alimo", domain: "https://alimo.kete.digital" },
};
const target = TARGETS[args.env];
if (!target) throw new Error(`Environnement inconnu : ${args.env}`);
if (args.branch) {
  if (args.env === "production") throw new Error("La production se construit toujours depuis main.");
  target.git = args.branch;
}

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
const kete = readEnv(path.join(SECRETS, "kete", `${target.neon}.env`));
for (const [file, env, names] of [
  [".admin.env", admin, ["COOLIFY_URL", "COOLIFY_API_TOKEN", "NEON_PERSONAL_API_KEY"]],
  [`kete/${target.neon}.env`, kete, ["NEON_PROJECT_ID", "NEON_BRANCH_ID", "APP_DATABASE_URL", "NEON_AUTH_URL", "NEON_AUTH_JWKS_URL"]],
]) {
  for (const n of names) if (!env[n]) throw new Error(`${n} manque dans .secrets/${file}`);
}

const client = (base, token) => async (route, init = {}) => {
  const res = await fetch(`${base}${route}`, {
    ...init,
    headers: { Authorization: `Bearer ${token}`, Accept: "application/json", "Content-Type": "application/json" },
  });
  const text = await res.text();
  if (!res.ok) throw Object.assign(new Error(`${init.method ?? "GET"} ${route} : HTTP ${res.status} ${text.slice(0, 300)}`), { status: res.status });
  return text ? JSON.parse(text) : {};
};
const coolify = client(`${admin.COOLIFY_URL.replace(/\/$/u, "")}/api/v1`, admin.COOLIFY_API_TOKEN);
const neon = client("https://console.neon.tech/api/v2", admin.NEON_PERSONAL_API_KEY);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// ------------------------------------------------------------ Neon Auth : domaine autorisé
const authBase = `/projects/${kete.NEON_PROJECT_ID}/branches/${kete.NEON_BRANCH_ID}/auth/domains`;
try {
  const list = await neon(authBase);
  const domains = (list.domains ?? list.trusted_domains ?? []).map((d) => d.domain ?? d);
  if (!domains.includes(target.domain)) {
    await neon(authBase, { method: "POST", body: JSON.stringify({ domain: target.domain, auth_provider: "better_auth" }) });
    console.log(`Neon Auth : ${target.domain} autorisé`);
  } else console.log("Neon Auth : domaine déjà autorisé");
} catch (e) {
  console.log(`Neon Auth : domaine à vérifier (${e.message.slice(0, 160)})`);
}

// ------------------------------------------------------------ Coolify
const projects = await coolify("/projects");
let project = projects.find((p) => p.name === "Alimo");
if (!project) {
  project = await coolify("/projects", { method: "POST", body: JSON.stringify({ name: "Alimo", description: "Alimo, la mémoire alimentaire du foyer" }) });
  console.log("Coolify : projet « Alimo » créé");
}
const detail = await coolify(`/projects/${project.uuid}`);
if (!detail.environments?.some((e) => e.name === args.env)) {
  await coolify(`/projects/${project.uuid}/environments`, { method: "POST", body: JSON.stringify({ name: args.env }) });
  console.log(`Coolify : environnement « ${args.env} » créé`);
}
const server = (await coolify("/servers"))[0];
if (!server) throw new Error("Aucun serveur Coolify.");

let application = (await coolify("/applications")).find((a) => a.name === target.app);
if (!application) {
  application = await coolify("/applications/public", {
    method: "POST",
    body: JSON.stringify({
      project_uuid: project.uuid,
      server_uuid: server.uuid,
      environment_name: args.env,
      name: target.app,
      description: `Alimo - ${args.env}`,
      git_repository: "https://github.com/Jean-claude21/alimo",
      git_branch: target.git,
      build_pack: "dockerfile",
      dockerfile_location: "/deploy/Dockerfile",
      ports_exposes: "8790",
      domains: target.domain,
      health_check_enabled: true,
      health_check_path: "/health",
      health_check_port: "8790",
      instant_deploy: false,
    }),
  });
  console.log(`Coolify : application « ${target.app} » créée`);
} else {
  await coolify(`/applications/${application.uuid}`, {
    method: "PATCH",
    body: JSON.stringify({ domains: target.domain, git_branch: target.git }),
  });
  console.log(`Coolify : application « ${target.app} » sur la branche ${target.git}`);
}

// Jeton des métriques d'exploitation (spec 027) : créé une fois, gardé dans .secrets.
if (!kete.ALIMO_OPS_TOKEN) {
  kete.ALIMO_OPS_TOKEN = randomBytes(32).toString("base64url");
  appendFileSync(path.join(SECRETS, "kete", `${target.neon}.env`), `
ALIMO_OPS_TOKEN=${kete.ALIMO_OPS_TOKEN}
`);
  console.log(`Jeton d'exploitation créé dans .secrets/kete/${target.neon}.env`);
}

const variables = {
  ALIMO_ENV: args.env,
  OPS_TOKEN: kete.ALIMO_OPS_TOKEN,
  PUBLIC_URL: target.domain,
  DATABASE_URL: kete.APP_DATABASE_URL,
  NEON_AUTH_URL: kete.NEON_AUTH_URL,
  NEON_AUTH_JWKS_URL: kete.NEON_AUTH_JWKS_URL,
  // Suppression des comptes Neon Auth (RGPD, spec 023) : clé API Neon limitée au projet.
  ...(kete.NEON_PROJECT_API_KEY
    ? { NEON_API_KEY: kete.NEON_PROJECT_API_KEY, NEON_PROJECT_ID: kete.NEON_PROJECT_ID, NEON_BRANCH_ID: kete.NEON_BRANCH_ID }
    : {}),
  // IA (facultative) : ALIMO_AI_API_KEY dans .admin.env. Par défaut Cloudflare Workers AI
  // (CLOUDFLARE_ACCOUNT_ID) ; ALIMO_AI_BASE_URL et ALIMO_AI_MODEL pour un autre fournisseur.
  ...(admin.ALIMO_AI_API_KEY
    ? {
        AI_API_KEY: admin.ALIMO_AI_API_KEY,
        AI_BASE_URL:
          admin.ALIMO_AI_BASE_URL || `https://api.cloudflare.com/client/v4/accounts/${admin.CLOUDFLARE_ACCOUNT_ID}/ai/v1`,
        AI_MODEL: admin.ALIMO_AI_MODEL || "@cf/meta/llama-3.3-70b-instruct-fp8-fast",
        // Lecture des étiquettes en photo (spec 010) : un modèle qui lit les images.
        AI_VISION_MODEL: admin.ALIMO_AI_VISION_MODEL || (admin.ALIMO_AI_BASE_URL ? "" : "@cf/meta/llama-4-scout-17b-16e-instruct"),
      }
    : {}),
};
await coolify(`/applications/${application.uuid}/envs/bulk`, {
  method: "PATCH",
  body: JSON.stringify({
    data: Object.entries(variables).map(([key, value]) => ({ key, value: String(value), is_preview: false, is_literal: true })),
  }),
});
console.log(`Coolify : variables ${Object.keys(variables).join(", ")}`);

if (args["no-deploy"]) process.exit(0);
const res = await coolify(`/deploy?uuid=${application.uuid}&force=false`, { method: "POST" });
const deployment = res?.deployments?.[0]?.deployment_uuid;
console.log(`Coolify : déploiement demandé (${deployment ?? "?"})`);
for (let i = 0; deployment && i < 120; i += 1) {
  await sleep(10_000);
  const state = await coolify(`/deployments/${deployment}`).catch(() => null);
  if (state?.status === "finished") break;
  if (state?.status === "failed" || state?.status === "cancelled-by-user") {
    const logs = (() => {
      try {
        return JSON.parse(state.logs ?? "[]").filter((l) => !l.hidden).slice(-25).map((l) => l.output).join("\n");
      } catch {
        return "";
      }
    })();
    console.log(`Coolify : déploiement ${state.status}\n${logs}`);
    process.exit(1);
  }
}
for (let i = 0; i < 30; i += 1) {
  try {
    const r = await fetch(`${target.domain}/health`);
    if (r.ok) {
      console.log(`En bonne santé : ${target.domain}/health → ${await r.text()}`);
      process.exit(0);
    }
  } catch {
    /* pas encore prêt */
  }
  await sleep(10_000);
}
console.log("Pas en bonne santé après 5 minutes : voir les journaux Coolify.");
process.exit(1);
