-- 0006 · Durées de conservation (spec 023). L'API purge chaque jour ce qui dépasse sa durée :
-- elle doit pouvoir effacer les compteurs anciens. Rejouable.

begin;

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'alimo_app') then
    grant delete on ops.events to alimo_app;
  end if;
end $$;

commit;
