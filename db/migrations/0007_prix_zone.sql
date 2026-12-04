-- 0007 · Prix par zone (spec 018). Les prix des tickets que les foyers choisissent de partager,
-- rangés par département. Aucun nom, aucune adresse : un identifiant de compte (pour pouvoir
-- tout retirer ou l'effacer à la suppression), le département, l'enseigne, le produit et le prix.
-- Une médiane n'est montrée qu'à partir de 3 contributeurs distincts. Rejouable.

begin;

create schema if not exists market;

create table if not exists market.price_observations (
  id           bigint generated always as identity primary key,
  contributor  text check (contributor is null or length(contributor) <= 100),
  zone         text not null check (zone ~ '^(0[1-9]|1[0-9]|2[1-9]|[3-8][0-9]|9[0-5]|2A|2B|97[1-6])$'),
  observed_on  date not null,
  store        text not null default '' check (length(store) <= 60),
  product      text not null check (length(product) between 1 and 120),
  product_key  text not null check (length(product_key) between 1 and 120),
  gtin         text check (gtin is null or gtin ~ '^[0-9]{8,14}$'),
  quantity     numeric not null check (quantity > 0),
  unit         text not null check (length(unit) <= 20),
  price_cents  integer not null check (price_cents between 1 and 100000),
  -- Prix ramené au kilo, au litre ou à la pièce quand l'unité le permet.
  unit_cents   integer check (unit_cents is null or unit_cents > 0),
  unit_per     text check (unit_per is null or unit_per in ('kg', 'L', 'pièce')),
  created_at   timestamptz not null default now(),
  unique (contributor, observed_on, store, product_key, quantity, unit, price_cents)
);

create index if not exists price_observations_zone on market.price_observations (zone, product_key, observed_on desc);
create index if not exists price_observations_contributor on market.price_observations (contributor);
create index if not exists price_observations_created on market.price_observations (created_at);

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'alimo_app') then
    grant usage on schema market to alimo_app;
    grant select, insert, update, delete on market.price_observations to alimo_app;
    grant usage, select on all sequences in schema market to alimo_app;
  end if;
end $$;

commit;
