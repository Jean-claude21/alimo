# Feature Specification: Allergies, régimes et préférences

**Feature Branch**: `017-profils-contraintes`

**Created**: 2026-12-03

**Status**: Partie 1 implémentée (profil par membre, vérification des produits, lots et recettes,
filtrage MCP). À venir : objectifs (avec 016 Équilibre), contrôle des ingrédients composés des
recettes générées (007).

**Input**: feuille de route (017, avancé en J1) et note de cadrage du 2026-12-03 : « une allergie
est une contrainte de sécurité […] jamais garantie si l'information manque ».

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Dire ce que chacun ne mange pas (Priority: P1)

Depuis Mon foyer › un membre (ou la carte « Des allergies dans le foyer ? » d'Aujourd'hui), la
personne coche les **14 allergènes réglementaires**, ajoute une autre allergie en clair (« kiwi »),
choisit un régime (végétarien, végétalien, sans porc, halal, sans alcool) et des aliments « à
éviter » (intolérances, goûts). « Rien à signaler » retire la carte d'Aujourd'hui.

**Acceptance Scenarios**:

1. **Given** une première allergie, **When** on enregistre, **Then** une feuille explique que c'est
   une donnée de santé, où elle est gardée (ce téléphone, et le foyer en ligne s'il existe) et
   qu'on peut l'effacer ; sans accord, rien n'est enregistré.
2. **Given** un profil rempli, **Then** « Effacer ces informations » le vide d'un appui.
3. **Given** « Halal », **Then** Alimo rappelle « certification halal à vérifier sur l'emballage ».

### User Story 2 - Être prévenu sans fausse promesse (Priority: P1)

- **Fiche produit** (code-barres) : « Contient : lait, gluten » et « Peut contenir des traces de »
  en français, d'après Open Food Facts ; bandeau par membre ; ingrédients inconnus = « Impossible
  de vérifier les allergies ».
- **Lot** : les allergènes déclarés sont copiés au rangement ; le détail du lot les affiche et
  avertit si un membre est concerné.
- **Recettes** : bandeau sur la fiche ; dans Découvrir, mention « Contient : œufs pour Léa » et
  recette rangée **en dernier** ; Aujourd'hui, Repas, Courses et Demander à Alimo ne **proposent
  jamais d'eux-mêmes** une recette à allergène.

**Acceptance Scenarios**:

1. **Given** Léa allergique aux œufs, **Then** la Chakchouka affiche « Contient un allergène · Pour
   Léa : œufs » et n'est pas proposée sur Aujourd'hui.
2. **Given** un biscuit « traces de fruits à coque », **Then** « Traces possibles d'un allergène ».
3. **Given** « lait de coco », **Then** pas d'alerte lait ; « fruits à coque » n'alerte pas les
   mollusques ; « pâté » n'est pas « pâtes ».
4. **Given** aucun constat, **Then** Alimo dit « Rien trouvé pour le foyer » et « l'étiquette fait
   foi », jamais « sans risque ».

## Requirements *(mandatory)*

- **FR-001** Règles versionnées `apps/alimo/assets/content/contraintes.json` : 14 allergènes (annexe
  II du règlement UE 1169/2011) avec étiquettes Open Food Facts, mots-clés et exceptions ; régimes
  (sous-régimes, mots, « à vérifier ») ; mention de non-garantie. **Relecture par un référent
  (allergologue ou diététicien) avant la bêta.**
- **FR-002** Moteur pur, identique en Dart et TypeScript (`engine-spec/cases/constraints.json`) :
  gravités ok < inconnu < à vérifier < préférence < traces < allergène.
- **FR-003** `FoodProfile` par membre (allergies, autres allergies, régimes, à éviter, objectif,
  consentement, vu) ; synchronisé avec le foyer en ligne.
- **FR-004** MCP `what_to_cook` accepte des profils, écarte les recettes à allergène ou à traces et
  renvoie la mention de non-garantie.
- **FR-005** Aucune garantie : un manque d'information n'est jamais présenté comme « sans ».

## Indicateurs (spec 027)

Part des foyers avec un profil vu, recettes écartées par allergie, fiches « ingrédients inconnus ».
