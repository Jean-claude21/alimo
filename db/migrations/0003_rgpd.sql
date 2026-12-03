-- 0003 · RGPD (spec 023). Registre des suppressions de compte, sans donnée personnelle : il prouve
-- qu'une suppression a eu lieu et ce qu'elle a retiré, sans garder qui.

begin;

create table if not exists household.deletions (
  id                  bigint generated always as identity primary key,
  deleted_at          timestamptz not null default now(),
  households_removed  integer not null default 0 check (households_removed >= 0),
  households_left     integer not null default 0 check (households_left >= 0),
  auth_deleted        boolean not null default false
);

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'alimo_app') then
    grant select, insert on household.deletions to alimo_app;
  end if;
end $$;

commit;
