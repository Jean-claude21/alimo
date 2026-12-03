# 016 · Transformations, portions, substitutions

**Statut** : portions, batch, substitutions et « Que faire avec ? » faits (J2) ·
préparations maison avec filiation et équipements à venir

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

## Exigences

- **FR-001** Registre `assets/content/substitutions.json` (`for`, `use`, `note`), lu par
  `SubstitutionTable` (`alimo_engine`).
- **FR-002** `recipesWith(lot, …)` et `SubstitutionTable.inStock(…)` s'appuient sur `sameFood`.
- **FR-003** `sameFood` distingue les noms composés qui sont un autre aliment (« pâte brisée »,
  « pommes de terre », « lait de coco »…) et connaît des synonymes (« steak haché » =
  « viande hachée »), à l'identique en Dart et en TS (décision 0008).

## À venir

Préparations maison (sauce, bouillon) comme lots avec leurs ingrédients d'origine, objectifs
du profil appliqués aux portions, équipements et ustensiles.
