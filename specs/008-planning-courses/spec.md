# 008 · Ma semaine : planning et courses

**Statut** : fait (J3)

Prévoir sans s'enfermer : midi et soir sur sept jours, ce qu'il faut acheter (et rien de ce qui
est déjà dans la cuisine), et une solution simple quand on rentre tard.

## Histoires

- **US1 · La semaine** · Repas › Ma semaine : sept jours, deux créneaux (midi, soir). Un créneau
  libre s'ouvre en un appui sur « choisir un repas » ; un repas prévu ouvre sa recette, et
  « Modifier » change le jour, le créneau, la recette ou les portions (par défaut : le nombre de
  membres du foyer).
- **US2 · Proposer les soirs libres** · Alimo remplit les soirs libres avec des recettes
  faisables (puis à un ou deux achats près), celles qui utilisent ce qui doit partir d'abord,
  sans répétition et jamais avec un allergène d'un membre. Tout se modifie ensuite.
- **US3 · Ce qu'il faut acheter** · Les besoins sont comptés repas après repas : le stock déjà
  pris par un plat ne sert pas deux fois. Trois niveaux : **indispensable** (repas des trois
  prochains jours), **recommandé** (plus tard dans la semaine), **facultatif** (ingrédient
  facultatif). Chaque besoin dit pour quels repas.
- **US4 · Conditionnement** · Quand le foyer a déjà acheté cet aliment, Alimo indique combien de
  paquets au format habituel et ce qu'il en restera (« 1 × 500 g, il en restera 200 g »).
- **US5 · Dans la liste** · « Mettre N achats dans la liste » ajoute les besoins ou met à jour
  les articles déjà présents (quantité, urgence, repas). La liste se range par niveau ; les
  articles ajoutés à la main restent dans « Autres articles ».
- **US6 · Si tu rentres tard** · En tête de la semaine, une recette de 20 minutes au plus,
  faisable avec la cuisine telle qu'elle est.

## Exigences

- **FR-001** `PlannedMeal.slot` (`midi` | `soir`, `soir` par défaut, rétrocompatible).
- **FR-002** `ShoppingItem.need` et `ShoppingItem.forMeals` (vides pour un ajout manuel).
- **FR-003** `planNeeds`, `NeedLevel`, `packsFor`, `lateFallback` dans `alimo_engine`
  (`planning.dart`). Unités comparées seulement quand elles se convertissent (g/kg, mL/cL/L) ;
  sinon un aliment présent suffit, comme pour une recette seule.
- **FR-004** `FoodAction.planMeals` et `addPlanNeeds` (sans doublon, articles cochés intacts).
