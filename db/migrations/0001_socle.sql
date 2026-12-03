-- 0001 · Socle. Deux schémas séparés (décision 0009) :
--   catalog   : données publiques (Open Food Facts ODbL, Ciqual, RappelConso) ;
--   household : mémoire privée du foyer, écrite uniquement par l'API (décision 0004).
-- L'identité vient de Neon Auth (schéma neon_auth géré par Neon) : on ne garde
-- que l'identifiant de l'utilisateur (claim « sub » du JWT).

begin;

create schema if not exists catalog;
create schema if not exists household;

-- Catalogue public ----------------------------------------------------------

create table if not exists catalog.products (
  gtin         text primary key check (gtin ~ '^[0-9]{8,14}$'),
  name         text not null,
  brand        text not null default '',
  quantity     text not null default '',
  ingredients  text not null default '',
  allergens    text[] not null default '{}',
  image_url    text,
  per_100g     jsonb not null default '{}',
  source       text not null default 'Open Food Facts, licence ODbL',
  fetched_at   timestamptz not null default now()
);

create table if not exists catalog.recalls (
  fiche          text primary key,
  title          text not null,
  brand          text not null default '',
  published_at   timestamptz not null,
  reason         text not null default '',
  url            text not null,
  identification text not null default '',
  gtins          text[] not null default '{}',
  fetched_at     timestamptz not null default now()
);
create index if not exists recalls_gtins_idx on catalog.recalls using gin (gtins);

-- Foyer ---------------------------------------------------------------------

create table if not exists household.households (
  id                   uuid primary key default gen_random_uuid(),
  weekly_budget_cents  integer not null default 4000 check (weekly_budget_cents >= 0),
  created_at           timestamptz not null default now()
);

create table if not exists household.members (
  household_id  uuid not null references household.households (id) on delete cascade,
  user_id       text not null,           -- « sub » Neon Auth
  role          text not null default 'membre' check (role in ('organisateur', 'membre')),
  joined_at     timestamptz not null default now(),
  primary key (household_id, user_id)
);
create index if not exists members_user_idx on household.members (user_id);

create table if not exists household.lots (
  id            text primary key,           -- identifiant généré par l'app (hors ligne)
  household_id  uuid not null references household.households (id) on delete cascade,
  name          text not null,
  quantity      numeric not null check (quantity >= 0),
  unit          text not null,
  zone          text not null check (zone in ('frigo', 'placard', 'congelateur')),
  date_kind     text not null default 'none' check (date_kind in ('none', 'dlc', 'ddm')),
  expiry        date,
  opened        boolean not null default false,
  lot_number    text not null default '',
  gtin          text,
  last_seen     timestamptz not null default now(),
  created_at    timestamptz not null default now()
);
create index if not exists lots_household_idx on household.lots (household_id);

-- Journal : une seule voie d'écriture (Food Action), on n'efface jamais.
create table if not exists household.lot_events (
  id         bigint generated always as identity primary key,
  lot_id     text not null references household.lots (id) on delete cascade,
  type       text not null check (type in ('achat', 'ouverture', 'congelation', 'decongelation',
                 'consommation', 'perte', 'correction', 'rangement', 'verification')),
  at         timestamptz not null default now(),
  author     text,                       -- « sub » Neon Auth
  detail     jsonb not null default '{}'
);
create index if not exists lot_events_lot_idx on household.lot_events (lot_id, at);

create table if not exists household.purchases (
  id            uuid primary key default gen_random_uuid(),
  household_id  uuid not null references household.households (id) on delete cascade,
  total_cents   integer not null check (total_cents >= 0),
  at            timestamptz not null default now(),
  items         jsonb not null default '[]'
);
create index if not exists purchases_household_idx on household.purchases (household_id, at);

-- Mémoire synchronisée (décision 0010) : l'état du foyer versionné, et le journal des versions.
create table if not exists household.states (
  household_id  uuid primary key references household.households (id) on delete cascade,
  version       integer not null default 0 check (version >= 0),
  state         jsonb not null default '{}',
  updated_at    timestamptz not null default now(),
  updated_by    text
);

create table if not exists household.state_log (
  household_id  uuid not null references household.households (id) on delete cascade,
  version       integer not null,
  author        text not null,
  at            timestamptz not null default now(),
  summary       jsonb not null default '{}',
  primary key (household_id, version)
);

-- Rôle applicatif de l'API (créé hors migration, mot de passe hors dépôt) : lecture et écriture
-- des données, jamais de DDL.
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'alimo_app') then
    grant usage on schema catalog, household to alimo_app;
    grant select, insert, update, delete on all tables in schema catalog, household to alimo_app;
    grant usage, select on all sequences in schema catalog, household to alimo_app;
  end if;
end $$;

commit;
