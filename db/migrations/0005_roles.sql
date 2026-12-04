-- 0005 · Foyer partagé (spec 013) : un nom affiché par membre, et un rôle « lecture »
-- (voir le stock et les listes sans rien modifier). Rejouable.

begin;

alter table household.members add column if not exists display_name text not null default '';

alter table household.members drop constraint if exists members_role_check;
alter table household.members
  add constraint members_role_check check (role in ('organisateur', 'membre', 'lecture'));

alter table household.members drop constraint if exists members_display_name_check;
alter table household.members
  add constraint members_display_name_check check (char_length(display_name) <= 40);

-- L'invitation dit avec quel rôle on entre.
alter table household.invitations
  add column if not exists role text not null default 'membre' check (role in ('membre', 'lecture'));

commit;
