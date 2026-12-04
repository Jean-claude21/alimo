# 011 · Équilibre : des repères, pas un bilan

**Statut** : fait (J2) · repères de la semaine et de chaque recette · objectifs du profil
appliqués aux portions en J4

Planche 09.1 : l'équilibre se dit en phrases, jamais en grille de chiffres. Alimo ne pose
aucun diagnostic et ne juge pas : il dit ce qui revient, ce qui manque, et propose une idée.

## Histoires

- **US1** · Dans Repas › Mon équilibre, je vois les 7 derniers jours : le nombre de repas
  déclarés, l'énergie moyenne d'une portion, et ce qui revient (« Des légumes dans 3 repas
  sur 4 », « Pas de poisson cette semaine », « Pas de légumineuses »).
- **US2** · « Pour varier » propose au plus deux recettes, les plus faisables d'abord, pour
  ce qui manque (légumes, légumineuses, poisson). Mes recettes du foyer comptent.
- **US3** · Sur la fiche d'une recette, une ligne donne les repères d'une portion : énergie,
  protéines, fibres, sel. Elle n'apparaît que si assez d'ingrédients sont reconnus.
- **US4** · Chaque repère dit sa source (table Ciqual 2020, Anses) et sur combien de repas il
  repose ; « une indication pour t'organiser, pas un bilan nutritionnel ».

## Exigences

- **FR-001** `nutritionOf(recette, table)` (`alimo_data`, `nutrition.dart`) : poids de chaque
  ingrédient (g, kg, mL, cL, L, cuillères, gousses, tranches, pavés, boîtes, pots, pièces
  courantes), aliment Ciqual (alias de cuisine vérifiés, sinon `FoodTable.match`), totaux par
  portion, couverture (part du poids reconnue), familles présentes.
- **FR-002** Les ingrédients facultatifs et « au goût » ne comptent pas ; l'huile de friture
  compte pour un dixième (ce que l'aliment absorbe) ; une fiche Ciqual sans énergie la reçoit
  des coefficients d'Atwater.
- **FR-003** Une famille compte dans un repas à partir de 40 g par portion (légumes, fruits) ou
  20 g (autres) : une gousse d'ail n'est pas une portion de légumes.
- **FR-004** Une recette n'est utilisée qu'au-dessus de 60 % de couverture ; toutes les
  recettes d'Alimo dépassent 80 % (test).
- **FR-005** `weekBalance(repas, recette, table, maintenant)` : repas, repas comptés, repas
  par famille, énergie moyenne d'une portion mangée.

## À venir

Objectifs du profil (équilibre, maintien, prise ou perte de poids) appliqués aux portions,
sans diagnostic ; repères par membre ; petit-déjeuner et collations.
