# Feature Specification: RGPD et comptes

**Feature Branch**: `023-rgpd-comptes`

**Created**: 2026-12-04

**Status**: Implémentée : export, suppression, consentements, registre, durées de conservation

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Récupérer mes données (Priority: P1)

Depuis « Mon compte », la personne touche « Récupérer mes données » et copie un JSON lisible :
compte, foyers, mémoire de chaque foyer, historique de ses changements, invitations.

**Acceptance Scenarios**:

1. **Given** un membre d'un foyer partagé, **When** il exporte, **Then** il retrouve son rôle, le
   nombre de membres et la mémoire du foyer.

### User Story 2 - Supprimer mon compte (Priority: P1)

La personne tape « SUPPRIMER » pour confirmer. Son compte de connexion est supprimé, ses foyers
solitaires aussi ; dans un foyer partagé, les autres membres gardent tout et l'un d'eux devient
organisateur. Ce téléphone est effacé.

**Acceptance Scenarios**:

1. **Given** Alice organisatrice d'un foyer partagé avec Bob, **When** Alice supprime son compte,
   **Then** Bob devient organisateur et aucun journal ne garde l'identifiant d'Alice.
2. **Given** Dave seul dans son foyer, **When** il supprime son compte, **Then** le foyer disparaît.
3. **Given** Neon Auth refuse la suppression, **Then** rien n'est effacé (tout ou rien) et la
   personne peut réessayer.
4. **Given** une confirmation absente, **Then** l'API refuse (400).

## Requirements *(mandatory)*

- **FR-001**: `GET /v1/me/export` DOIT rendre toutes les données liées à la personne.
- **FR-002**: `DELETE /v1/me` DOIT exiger `{"confirm":"SUPPRIMER"}` et être tout ou rien.
- **FR-003**: Le compte Neon Auth DOIT être supprimé par l'API de gestion de Neon, avec une clé
  limitée au projet (jamais la clé de l'organisation).
- **FR-004**: Un registre sans donnée personnelle (`household.deletions`) DOIT prouver chaque
  suppression.
- **FR-005**: Consentement explicite et daté pour les données de santé (profil) et pour la
  lecture par IA (demandé à la première lecture, retirable dans Profil › Confidentialité ; sans
  accord, l'API d'IA n'est jamais appelée).
- **FR-006**: Registre des traitements : `docs/operations/REGISTRE.md` ; résumé lisible dans
  l'app (Profil › Tes données).
- **FR-007**: Durées de conservation appliquées chaque jour à 4 h pile par l'API (erreurs
  90 jours, compteurs 400 jours, journal 12 mois, invitations 30 jours après expiration) ;
  `POST /v1/ops/retention` (jeton d'exploitation). Migration 0006 (droit d'effacer les
  compteurs).

## État réel (2026-12-04)

| Exigence | État | Preuve |
|---|---|---|
| FR-001, FR-002, FR-004 | fait | `api/test/household.test.ts` (export, suppression partagée et solitaire, refus, tout ou rien) |
| FR-003 | fait | clé Neon limitée au projet `alimo-staging` ; sur staging, suppression réelle puis reconnexion refusée (401) |
| FR-005, FR-006, FR-007 | fait | `api/test/household.test.ts` (purge), `apps/alimo/lib/ui/privacy.dart` |
