-- 0008 · Jetons personnels pour connecter son IA au foyer par MCP (spec 025). Le jeton n'est
-- montré qu'une fois ; seule son empreinte SHA-256 est gardée. Lecture seule ou lecture et
-- écriture, révocable, 1 an au plus. Rejouable.

begin;

create table if not exists household.access_tokens (
  id            uuid primary key default gen_random_uuid(),
  user_id       text not null check (length(user_id) <= 100),
  name          text not null check (length(name) between 1 and 40),
  token_hash    text not null unique check (token_hash ~ '^[0-9a-f]{64}$'),
  prefix        text not null check (length(prefix) <= 20),
  can_write     boolean not null default false,
  created_at    timestamptz not null default now(),
  last_used_at  timestamptz,
  expires_at    timestamptz not null default now() + interval '365 days',
  revoked_at    timestamptz
);
create index if not exists access_tokens_user on household.access_tokens (user_id);

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'alimo_app') then
    grant select, insert, update, delete on household.access_tokens to alimo_app;
  end if;
end $$;

commit;
