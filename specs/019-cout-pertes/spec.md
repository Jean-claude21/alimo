# 009 / 019 · Achats réels, budget, coût par recette, pertes valorisées

**Statut** : fait (J2) · le suivi des prix dans le temps (018) part de ce carnet

Tout part des **prix réellement payés** par le foyer. Alimo n'invente aucun prix : sans prix,
il n'affiche pas de coût.

## Histoires

- **US1 · Achats réels** · En validant mes courses cochées, j'indique le prix de chaque article
  (prérempli avec le dernier payé), le total réellement payé (remises comprises) et, si je veux,
  le magasin. Les aliments rangés gardent leur prix.
- **US2 · Prix d'un aliment** · Sur la fiche d'un aliment : prix payé, prix au kilo, au litre ou
  à la pièce, et la valeur de ce qu'il reste. Le prix se corrige dans « Modifier ».
- **US3 · Liste de courses chiffrée** · Un article sans prix affiche « env. » le dernier prix
  payé pour cette quantité ; le panier estimé en tient compte.
- **US4 · Coût d'une recette** · Sur la fiche, le coût et le coût par portion suivent les
  portions choisies ; « env. » et le nombre d'ingrédients chiffrés quand il en manque. Rien
  n'est affiché si moins de la moitié des ingrédients ont un prix.
- **US5 · Quelques achats** · Le mode « Quelques achats » (007) indique le coût en plus quand
  tous les manquants ont un prix connu.
- **US6 · Budget du mois et pertes** · Dans Mon budget : dépensé ce mois-ci, ce qui a été jeté
  (en euros si le prix est connu), la part mangée ou donnée, les derniers achats et leur détail
  (prix unitaires, remises).

## Exigences

- **FR-001** `Purchase.lines` (`PurchaseLine` : nom, quantité, unité, prix) et `Purchase.store`.
- **FR-002** `Lot.priceCents` et `Lot.boughtQuantity` ; `valueOf(qty)` au prorata.
- **FR-003** `Household.outcomes` (`LotOutcome` : mangé, perdu, donné, avec valeur) est écrit
  quand un aliment sort, partiellement (« J'en ai utilisé », repas) ou en entier ; « Annuler »
  efface la trace ; 600 entrées au plus.
- **FR-004** `PriceBook`, `unitPrice`, `convertRatio`, `recipeCost`, `wasteSummary` dans
  `alimo_engine` (`costs.dart`). Conversions g/kg et mL/cL/L ; jamais entre poids et pièces.
- **FR-005** Calculs locaux à l'app ; l'API les reprendra (décision 0008) quand le serveur en
  aura besoin.

## Autonomie (fait)

- **US7 · Repas sans courses** · Sur Aujourd'hui : combien de repas la cuisine permet sans
  courses, pour les personnes du foyer (`mealsFromStock`, `alimo_engine/planning.dart`).
