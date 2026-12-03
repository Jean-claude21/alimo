# Feature Specification: Magic Reset

**Feature Branch**: `015-magic-reset`

**Created**: 2026-12-03

**Status**: Implémentée (saisie manuelle) ; relevé par vidéo ou photo à venir

**Input**: « Zone choisie, relevé (vidéo, photo ou saisie), écarts, confirmation, zone non vue
intacte. » (feuille de route, Magic Reset, univers U02)

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Faire le point d'une zone en une minute (Priority: P1)

Une personne ouvre son frigo. Dans Alimo, elle choisit « Faire le point », touche « Là » ou
« Plus là » pour chaque aliment, corrige une quantité si besoin, puis valide une seule fois.

**Why this priority**: la mémoire du foyer dérive vite ; sans remise à plat rapide, on ne lui fait
plus confiance.

**Independent Test**: un stock de 5 aliments au frigo et 1 au placard ; relever le frigo ;
vérifier que seuls les aliments relevés changent.

**Acceptance Scenarios**:

1. **Given** un frigo de 5 aliments, **When** la personne marque le beurre « Plus là » et le reste
   « Là », puis valide, **Then** le beurre disparaît, les autres sont « Vu récemment ».
2. **Given** un relevé partiel, **When** la personne valide, **Then** les aliments non relevés et
   les autres zones restent tels quels, et la confirmation le dit.
3. **Given** une quantité corrigée (6 → 3), **When** la personne valide, **Then** le lot garde
   3 pièces et son journal porte une correction « Magic Reset ».

### User Story 2 - Regrouper les doublons sans risque (Priority: P1)

Deux achats de tomates font deux lignes. Alimo propose de les regrouper, seulement s'ils ont le même
nom, la même unité, la même date et qu'aucun n'est ouvert.

**Acceptance Scenarios**:

1. **Given** deux lots « Tomates » sans date, **When** la personne touche « Regrouper » puis valide,
   **Then** un seul lot de 10 pièces reste, avec le journal des deux.
2. **Given** deux yaourts à des dates différentes, **Then** aucun regroupement n'est proposé
   (principe VI : on ne mélange jamais une date courte avec une plus longue).
3. **Given** un lot ouvert, **Then** il n'est jamais regroupé.

### Edge Cases

- Un lot marqué « Plus là » sort des doublons proposés.
- Une quantité ramenée à 0 vaut « Plus là ».
- Un second appui sur le même choix annule le relevé de ce lot.
- En ligne, le relevé part en une seule version (une seule commande Food Action).

## Requirements *(mandatory)*

- **FR-001**: Le relevé DOIT porter sur une seule zone ; les autres zones NE DOIVENT PAS changer.
- **FR-002**: Rien n'est écrit avant la confirmation, qui résume confirmés, retirés et regroupements.
- **FR-003**: Le relevé DOIT passer par une seule commande Food Action (`resetZone`).
- **FR-004**: Les doublons ne se regroupent qu'avec même nom (casse et accents ignorés), même unité,
  même date, aucun ouvert, et sur choix explicite.
- **FR-005**: Chaque lot touché garde une trace dans son journal (vérification, correction,
  regroupement).
- **FR-006** *(à venir)*: Relevé par photo ou vidéo de la zone, avec écarts proposés puis confirmés.

## Success Criteria *(mandatory)*

- **SC-001**: Faire le point d'un frigo de 10 aliments prend moins d'une minute.
- **SC-002**: Aucun lot hors de la zone relevée ne change (test `reset_test.dart`).

## État réel (2026-12-03)

| Exigence | État | Preuve |
|---|---|---|
| FR-001 à FR-005 | fait | `packages/alimo_data/test/reset_test.dart`, parcours vérifié dans le navigateur (beurre retiré, tomates 6 + 4 → 10, placard intact) |
| FR-006 | à faire | dépend de la capture vidéo (spec 006) |
