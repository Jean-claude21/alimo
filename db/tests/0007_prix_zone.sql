-- Prix par zone (spec 018).
begin;

do $$
begin
  insert into market.price_observations (contributor, zone, observed_on, product, product_key, quantity, unit, price_cents)
  values ('a', '93', current_date, 'Riz', 'riz', 1, 'kg', 189);

  -- Le même ticket envoyé deux fois ne compte qu'une fois.
  insert into market.price_observations (contributor, zone, observed_on, product, product_key, quantity, unit, price_cents)
  values ('a', '93', current_date, 'Riz', 'riz', 1, 'kg', 189) on conflict do nothing;
  if (select count(*) from market.price_observations where contributor = 'a') <> 1 then
    raise exception 'doublon accepté';
  end if;

  -- Un département inconnu est refusé.
  begin
    insert into market.price_observations (contributor, zone, observed_on, product, product_key, quantity, unit, price_cents)
    values ('a', '00', current_date, 'Riz', 'riz', 1, 'kg', 189);
    raise exception 'zone inconnue acceptée';
  exception when check_violation then null;
  end;

  -- Un prix nul est refusé.
  begin
    insert into market.price_observations (contributor, zone, observed_on, product, product_key, quantity, unit, price_cents)
    values ('a', '2A', current_date, 'Riz', 'riz', 1, 'kg', 0);
    raise exception 'prix nul accepté';
  exception when check_violation then null;
  end;
end $$;

rollback;
