# 016 · Transformations, portions, substitutions

**Statut** : fait (J2) · portions, batch, substitutions, « Que faire avec ? », préparations
maison avec filiation, équipement du foyer

## Histoires

- **US1 · Portions** · Sur la fiche recette, je choisis le nombre de portions (− / +) ; les
  quantités, « Ce qu'il restera » et les manquants ajoutés aux courses suivent. Le mode
  cuisine reprend ces portions pour le repas et les restes.
- **US2 · Batch** · « Batch ×2 » double la recette ; à la fin, je range les portions en trop
  au congélateur (zone des restes), avec la date limite des restes congelés.
- **US3 · Substitutions** · Un ingrédient manquant dont un remplaçant est dans ma cuisine
  s'affiche « Remplaçable », avec le dosage (« 80 % de la quantité en huile »). Un remplaçant
  qui contient l'allergène d'un membre n'est jamais proposé.
- **US4 · Que faire avec ?** · La fiche d'un aliment montre jusqu'à trois plats qui l'utilisent,
  les plus faisables d'abord : l'aliment qui presse mène directement au plat.

- **US5 · Préparation maison** · Depuis Ma cuisine (« J'ai préparé… ») ou la fiche d'un
  aliment, je nomme ma préparation (sauce, bouillon, compote), sa quantité (portions, pots,
  litres) et où je la range, et je coche ce que j'ai utilisé (tout, ou une partie). Les
  quantités sortent de leurs lots ; la préparation devient un aliment « Fait maison » avec la
  date des restes (3 jours au frigo, 90 au congélateur).
- **US6 · Filiation** · La fiche d'une préparation ou de restes montre « Fait avec » : chaque
  ingrédient, sa quantité, son numéro de lot et sa date, même quand le lot d'origine n'existe
  plus. Les allergènes suivent (un membre allergique est prévenu) ; le rappel d'un ingrédient
  concerne la préparation ; la valeur des ingrédients suit pour chiffrer une perte.

- **US7 · Mon équipement** · Dans Profil › Mon équipement, je coche ce que j'ai (plaques, four,
  micro-ondes, mixeur, batteur, autocuiseur, cuit-vapeur, grill, friteuse, wok). Une recette qui
  demande un appareil absent passe après les autres, porte « Il faut un four » et n'est plus
  proposée d'elle-même (Aujourd'hui, semaine, Magic Budget, compagnon). Rien de coché : tout
  reste proposé. L'IA connectée (MCP) reçoit la même liste.

## Exigences

- **FR-001** Registre `assets/content/substitutions.json` (`for`, `use`, `note`), lu par
  `SubstitutionTable` (`alimo_engine`).
- **FR-002** `recipesWith(lot, …)` et `SubstitutionTable.inStock(…)` s'appuient sur `sameFood`.
- **FR-003** `sameFood` distingue les noms composés qui sont un autre aliment (« pâte brisée »,
  « pommes de terre », « lait de coco »…) et connaît des synonymes (« steak haché » =
  « viande hachée »), à l'identique en Dart et en TS (décision 0008).

- **FR-004** `Lot.madeFrom` (`LotOrigin` : lot, nom, quantité, code-barres, numéro de lot,
  date), rempli par `makePreparation` et par les restes de `logMeal` ; une préparation faite
  d'une préparation hérite aussi de ses origines.
- **FR-005** `matchRecallWithOrigins` : un rappel qui vise une origine vise la préparation ; les
  codes-barres des origines sont interrogés avec ceux des lots.
- **FR-006** `Lot.homemade` : la date d'une préparation se lit « Fait maison », jamais
  « Emballage ».

- **FR-007** `kEquipment`, `equipmentFor`, `missingEquipment` (`alimo_engine`) ; les recettes
  d'Alimo déclarent `equipment` dans `recipes.json` (« ou à la poêle » : le plus simple compte) ;
  celles du foyer sont déduites des étapes, mot entier (« fourchette » ne demande pas de four).
  `Household.equipment` se fusionne comme un ensemble.

## À venir

Objectifs du profil appliqués aux portions ; petits ustensiles (moules, balance) si utile.
