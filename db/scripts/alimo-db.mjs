#!/usr/bin/env node
// Outil de base d'Alimo. L'adresse n'est jamais affichée.
//
//   node db/scripts/alimo-db.mjs migrate  --url <adresse propriétaire>
//   node db/scripts/alimo-db.mjs test     --url <adresse propriétaire>
//   node db/scripts/alimo-db.mjs app-role --url <adresse propriétaire> --password <mot de passe>
//
// `migrate` applique, dans l'ordre et une seule fois, les fichiers de db/migrations (suivis dans
// public.alimo_migrations). `app-role` crée ou met à jour le rôle alimo_app (sans DDL ni BYPASSRLS)
// puis rejoue les droits.
import { readFileSync, readdirSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const pg = createRequire(join(ROOT, 'api', 'package.json'))('pg');

const args = process.argv.slice(2);
const cmd = args[0];
const opt = (name) => {
  const i = args.indexOf(`--${name}`);
  return i < 0 ? undefined : args[i + 1];
};
const url = opt('url') ?? process.env.OWNER_URI;
if (!cmd || !url) {
  console.error('usage : alimo-db.mjs <migrate|test|app-role> --url <adresse>');
  process.exit(2);
}

const client = new pg.Client({ connectionString: url });
await client.connect();
try {
  if (cmd === 'migrate') {
    await client.query('create table if not exists public.alimo_migrations (name text primary key, applied_at timestamptz not null default now())');
    const done = new Set((await client.query('select name from public.alimo_migrations')).rows.map((r) => r.name));
    const dir = join(ROOT, 'db', 'migrations');
    for (const f of readdirSync(dir).filter((f) => f.endsWith('.sql')).sort()) {
      if (done.has(f)) continue;
      await client.query(readFileSync(join(dir, f), 'utf8'));
      await client.query('insert into public.alimo_migrations (name) values ($1)', [f]);
      console.log('appliquée :', f);
    }
    console.log('migrations à jour');
  } else if (cmd === 'test') {
    const dir = join(ROOT, 'db', 'tests');
    for (const f of readdirSync(dir).filter((f) => f.endsWith('.sql')).sort()) {
      await client.query(readFileSync(join(dir, f), 'utf8'));
      console.log('ok :', f);
    }
  } else if (cmd === 'app-role') {
    const password = opt('password') ?? process.env.APP_DB_PASSWORD;
    if (!password) throw new Error('--password requis');
    const exists = (await client.query("select 1 from pg_roles where rolname = 'alimo_app'")).rowCount;
    const lit = (await client.query('select quote_literal($1) as q', [password])).rows[0].q;
    await client.query(`${exists ? 'alter' : 'create'} role alimo_app with login nobypassrls password ${lit}`);
    const db = (await client.query('select current_database() as d')).rows[0].d;
    await client.query(`grant connect on database ${db} to alimo_app`);
    await client.query('grant usage on schema catalog, household to alimo_app');
    await client.query('grant select, insert, update, delete on all tables in schema catalog, household to alimo_app');
    await client.query('grant usage, select on all sequences in schema catalog, household to alimo_app');
    console.log('rôle alimo_app prêt');
  } else {
    throw new Error(`commande inconnue : ${cmd}`);
  }
} finally {
  await client.end();
}
