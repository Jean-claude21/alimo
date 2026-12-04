# 007 · Repas guidés : trois façons de choisir

**Statut** : fait (J2) · trois modes, recettes du foyer, cuisines ouest-africaines

La note de cadrage demande trois entrées, pas une liste unique :

| Mode | Question | Règle |
|---|---|---|
| **Avec ce que j'ai** | « Qu'est-ce que je peux faire tout de suite ? » | Aucun ingrédient obligatoire à acheter ; les recettes qui utilisent des aliments à finir passent d'abord. |
| **Quelques achats** | « Qu'est-ce que je ferais de mieux en achetant un peu ? » | Un à trois manquants, et la cuisine fournit plus d'ingrédients qu'il n'en manque. Les manquants sont écrits sur la carte et s'ajoutent aux courses depuis la fiche. |
| **Découvrir** | « Qu'est-ce qui changerait ? » | Toutes les recettes ; jamais cuisinées ou pas depuis 14 jours d'abord, puis les styles (repères) peu mangés ces deux dernières semaines. Sans culpabiliser : rien n'est caché. |

Dans les trois modes, une recette qui contient un allergène déclaré d'un membre passe en dernier
et porte l'avertissement (spec 017).

## Histoires

- **US1** · Depuis Repas, j'ouvre l'un des trois modes ; je change de mode d'un appui en haut
  de la liste.
- **US2** · Je filtre par repère (rapide, végétarien, monde, anti-gaspi, batch…).
- **US3** · Sur la fiche, je vois **ce qu'il restera** de chaque aliment entamé : la quantité
  quand l'unité est la même, sinon « Entamé · tu diras ce qu'il reste » (on ne devine pas).
- **US4** · La loupe trouve « Avec ce que j'ai » et « Quelques achats » par leurs mots.

## Exigences

- **FR-001** `recipesFor(mode, recettes, lots, maintenant, repas)` et `leftoversAfter` dans
  `alimo_engine` (`recipe_modes.dart`), construits sur `fit` (moteur partagé, décision 0008).
- **FR-002** Chaque recette porte des `tags` dans `recipes.json`.
- **FR-003** Le coût des achats en plus viendra avec les prix (018, 019).

## Recettes du foyer

- **US5** · Depuis Repas › Mes recettes, je colle, dicte ou écris une recette ; Alimo la range
  en nom, temps, portions, ingrédients (quantité, unité, aliment) et étapes, et je relis tout
  avant d'enregistrer. Je peux aussi remplir champ par champ.
- **US6** · J'ajoute une photo du plat (prise ou choisie, réduite à 480 px pour voyager avec la mémoire du foyer), des repères et un
  mot (« la version de mamie »).
- **US7** · Ma recette passe partout où passent celles d'Alimo : les trois modes, la loupe, la
  semaine, Magic Budget, le compagnon, la cuisine guidée. Je la modifie ou la supprime depuis sa
  fiche ; la supprimer retire aussi les repas encore prévus avec elle.

- **FR-004** `parseRecipeText` et `ingredientLine` dans `alimo_capture` (`recipe_text.dart`) :
  règles locales, sans IA (sections « Ingrédients » / « Préparation », lignes chiffrées courtes,
  « pour 6 personnes », « Cuisson : 1 h », « 2 c. à soupe », « 1/2 », « Sel » au goût).
- **FR-005** `POST /v1/ai/recipe` range le texte avec l'IA si le compte l'a acceptée (spec 023) ;
  réponse validée (zod), 422 si elle ne tient pas ; sinon les règles locales prennent le relais.
  L'IA ne doit rien inventer ; la personne relit de toute façon.
- **FR-006** Les recettes vivent dans `Household.recipes` (marquées `personal`), synchronisées
  avec le foyer et fusionnées par identifiant (décision 0010). Elles ne quittent jamais le foyer.
- **FR-007** Bibliothèque : thiéboudienne, attiéké poisson grillé, riz jollof, poulet DG, sauce
  gombo, accras de niébé, en plus du mafé, du yassa et de l'alloco ; photos générées selon
  `docs/design/IMAGES.md`.

## À venir

Énergie estimée des recettes du foyer (Ciqual, spec 011) ; auteur affiché quand le foyer a
plusieurs membres ; petit-déjeuner ; repas répétitifs repérés.
