-- Rôles du foyer (spec 013).
begin;

do $$
declare
  h uuid;
begin
  insert into household.households default values returning id into h;
  insert into household.members (household_id, user_id, role, display_name) values (h, 'a', 'organisateur', 'Awa');
  insert into household.members (household_id, user_id, role) values (h, 'b', 'lecture');

  -- Un rôle inconnu est refusé.
  begin
    insert into household.members (household_id, user_id, role) values (h, 'c', 'chef');
    raise exception 'rôle inconnu accepté';
  exception when check_violation then null;
  end;

  -- Un nom trop long est refusé.
  begin
    update household.members set display_name = repeat('x', 41) where user_id = 'a';
    raise exception 'nom trop long accepté';
  exception when check_violation then null;
  end;
end $$;

rollback;
