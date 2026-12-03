-- 0002 · Invitations au foyer (spec 013). Un code court, à usage unique, valable 7 jours.
-- Rejoindre un foyer ne donne accès qu'aux ressources communes, jamais aux profils privés.

begin;

create table if not exists household.invitations (
  code          text primary key check (code ~ '^[A-Z0-9]{8}$'),
  household_id  uuid not null references household.households (id) on delete cascade,
  created_by    text not null,
  created_at    timestamptz not null default now(),
  expires_at    timestamptz not null default now() + interval '7 days',
  accepted_by   text,
  accepted_at   timestamptz
);
create index if not exists invitations_household_idx on household.invitations (household_id);

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'alimo_app') then
    grant select, insert, update, delete on household.invitations to alimo_app;
  end if;
end $$;

commit;
