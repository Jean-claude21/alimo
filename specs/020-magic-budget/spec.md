# 020 · Magic Budget

**Statut** : fait (J3)

Un budget, une durée, des personnes : Alimo compose les repas et la liste d'achats, dit ce que
ça coûtera d'après les prix réellement payés, et explique quand le budget ne suffit pas. Aucun
prix n'est inventé.

## Histoires

- **US1 · Composer** · Courses › Magic Budget (ou Repas, Mon budget, la loupe) : budget (le
  budget de la semaine par défaut), durée (3, 7 ou 14 jours), les soirs ou midi et soir, nombre
  de personnes (les membres du foyer par défaut). Le plan se recalcule à chaque réglage.
- **US2 · Le moins cher, avec ce que j'ai** · Pour chaque créneau, la recette qui coûte le moins
  en achats en plus, compte tenu de ce qui reste du stock après les repas déjà choisis ; à coût
  égal, celle qui utilise ce qui doit partir. Pas la même recette deux repas de suite, au plus
  deux ou trois fois sur la période. Jamais d'allergène d'un membre.
- **US3 · Coût honnête** · Achats chiffrés par paquets entiers au format habituel du foyer.
  Les achats sans prix connu sont nommés ; avec trop d'inconnus, le total devient « au moins » ;
  sans aucun prix, « Non chiffré ». Rien à acheter : on le dit.
- **US4 · Budget trop serré** · « Il manque X € » et jusqu'à deux variantes qui tiennent (les
  soirs seulement, moins de jours) ; un appui les applique.
- **US5 · Adopter** · Les repas vont dans Ma semaine (ils remplacent ceux des mêmes créneaux) et
  les achats dans la liste, rangés par niveau (008).

## Exigences

- **FR-001** `BudgetRequest`, `composeBudget`, `basketCost`, `budgetAlternatives` dans
  `alimo_engine` (`magic_budget.dart`), sur `StockSim` (stock simulé, partagé avec 008).
- **FR-002** Les hypothèses sont affichées sous le plan.
- **FR-003** `FoodAction.adoptPlan`.

## À venir

- Prix observés hors du foyer (018, Open Prices) pour chiffrer les achats jamais payés.
