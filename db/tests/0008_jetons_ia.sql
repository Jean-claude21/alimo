-- Jetons personnels (spec 025).
begin;

do $$
begin
  insert into household.access_tokens (user_id, name, token_hash, prefix)
  values ('a', 'Claude', repeat('a', 64), 'alimo_ab12');

  -- Une empreinte n'est jamais le jeton en clair.
  begin
    insert into household.access_tokens (user_id, name, token_hash, prefix)
    values ('a', 'Claude', 'alimo_secret', 'alimo_ab12');
    raise exception 'jeton en clair accepté';
  exception when check_violation then null;
  end;

  -- Un nom vide est refusé.
  begin
    insert into household.access_tokens (user_id, name, token_hash, prefix)
    values ('a', '', repeat('b', 64), 'alimo_ab12');
    raise exception 'nom vide accepté';
  exception when check_violation then null;
  end;

  if (select expires_at from household.access_tokens where token_hash = repeat('a', 64)) > now() + interval '366 days' then
    raise exception 'jeton sans limite';
  end if;
end $$;

rollback;
