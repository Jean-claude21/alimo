-- Invariants du socle. Échoue (exception) au premier écart ; tout est annulé.
begin;

do $$
declare
  h uuid;
  l text := 'lot-test-1';
begin
  insert into household.households default values returning id into h;
  insert into household.lots (id, household_id, name, quantity, unit, zone)
    values (l, h, 'Œufs', 6, 'pièces', 'frigo');
  insert into household.lot_events (lot_id, type) values (l, 'achat');

  -- Une zone inconnue est refusée.
  begin
    insert into household.lots (id, household_id, name, quantity, unit, zone)
      values ('lot-test-2', h, 'Lait', 1, 'L', 'cave');
    raise exception 'zone inconnue acceptée';
  exception when check_violation then null;
  end;

  -- Une quantité négative est refusée.
  begin
    update household.lots set quantity = -1 where id = l;
    raise exception 'quantité négative acceptée';
  exception when check_violation then null;
  end;

  -- Un type d'événement inconnu est refusé.
  begin
    insert into household.lot_events (lot_id, type) values (l, 'vol');
    raise exception 'événement inconnu accepté';
  exception when check_violation then null;
  end;

  -- Un GTIN invalide est refusé au catalogue.
  begin
    insert into catalog.products (gtin, name) values ('12AB', 'x');
    raise exception 'GTIN invalide accepté';
  exception when check_violation then null;
  end;

  -- Une version d'état ne peut pas être négative.
  begin
    insert into household.states (household_id, version) values (h, -1);
    raise exception 'version négative acceptée';
  exception when check_violation then null;
  end;

  -- Supprimer le foyer emporte ses lots et son journal.
  delete from household.households where id = h;
  if exists (select 1 from household.lot_events where lot_id = l) then
    raise exception 'journal orphelin';
  end if;
end $$;

rollback;
