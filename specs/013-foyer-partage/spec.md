# 013 · Foyer partagé : rôles et profils privés

**Statut** : fait (J3) · invitations et foyer synchronisé étaient déjà en place

## Histoires

- **US1 · Les comptes du foyer** · Mon foyer (en ligne) montre les comptes qui partagent le
  foyer : nom affiché, rôle, « (toi) ». Jamais d'adresse e-mail. Chacun choisit son nom affiché.
- **US2 · Trois rôles** · **Organisateur** (invite, change les rôles, retire un membre),
  **Membre** (modifie le stock et les listes), **Lecture seule** (voit sans modifier : le
  serveur refuse ses écritures, l'app le dit et suit l'état du foyer).
- **US3 · Inviter avec un rôle** · L'organisateur choisit « Membre » ou « Lecture seule » avant
  de générer le code (8 caractères, 7 jours, usage unique).
- **US4 · Quitter ou retirer** · Un membre peut quitter le foyer : son téléphone garde ce qu'il
  contient et repart dans un foyer à lui. L'organisateur peut retirer un membre. Le foyer garde
  toujours au moins un organisateur.
- **US5 · Profil privé** · Sur le profil alimentaire d'une personne : « Profil privé ». Les
  allergies et le régime restent partagés (sécurité des repas) ; ce qui est évité et l'objectif
  restent sur ce téléphone et ne partent jamais au serveur.

## Exigences

- **FR-001** Migration `0005_roles.sql` : `members.display_name` (40 caractères), rôle
  `lecture`, `invitations.role`. Rejouable.
- **FR-002** Routes : `GET /households/:id/members`, `PATCH /households/:id/members/me`
  (nom), `PATCH /households/:id/members/:userId` (rôle, organisateur), `DELETE
  /households/:id/members/:userId|me` (retirer, quitter). `PUT state` : 403 `read_only` en
  lecture ; invitations : organisateur seulement.
- **FR-003** `shareable` / `withPrivate` (`alimo_data`, `merge.dart`) filtrent l'état envoyé et
  remettent les champs privés après chaque synchronisation.
