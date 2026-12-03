# Feature Specification: Socle d'Alimo

**Feature Branch**: `001-socle`

**Created**: 2026-12-03

**Status**: Draft (rédigée après coup : une partie du socle existe déjà, voir « État réel »)

**Input**: « Un dépôt autonome, bien structuré, staging et main, staging et production. L'app mobile
Flutter suit les planches ; l'authentification passe par Neon Auth ; l'API est la seule à toucher la
base. »

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Ouvrir Alimo sur son téléphone et s'y retrouver (Priority: P1)

Une personne ouvre Alimo sur Android, iOS ou dans le navigateur de son téléphone. Elle voit l'accueil
des planches, la barre Aujourd'hui · Cuisine · Repas · Courses, et chaque écran ressemble à sa
planche.

**Why this priority**: sans ce cadre, aucun univers n'est utilisable.

**Independent Test**: lancer l'app web en 430 × 900, parcourir les quatre onglets, comparer chaque
écran à sa planche.

**Acceptance Scenarios**:

1. **Given** une première ouverture, **When** la personne touche « Commencer », **Then** elle arrive
   sur Aujourd'hui avec la barre d'onglets.
2. **Given** un écran large, **When** l'app web s'affiche, **Then** elle reste un téléphone centré
   (430 px), jamais une mise en page bureau.

---

### User Story 2 - Créer un compte et retrouver son foyer (Priority: P1)

La personne crée un compte (Neon Auth), se connecte sur un autre téléphone et retrouve son foyer.

**Why this priority**: produit commercial ; la mémoire du foyer doit survivre au téléphone.

**Independent Test**: inscription en staging, connexion sur un second navigateur, `GET /v1/me`
renvoie la même personne.

**Acceptance Scenarios**:

1. **Given** une personne sans compte, **When** elle s'inscrit, **Then** Neon Auth crée la session et
   l'API reconnaît son JWT (vérifié par JWKS).
2. **Given** un JWT expiré ou d'un autre service, **When** l'app appelle l'API, **Then** l'API
   répond `401` et l'app redemande la connexion.
3. **Given** l'authentification non configurée, **When** une route protégée est appelée, **Then**
   l'API répond `503`, jamais un accès ouvert.

---

### User Story 3 - Deux environnements, une mise en production maîtrisée (Priority: P2)

Chaque PR vers `staging` passe la CI et se déploie en staging ; une PR `staging` → `main` met en
production. Les deux environnements ne partagent ni base ni secret.

**Why this priority**: condition pour livrer les specs suivantes sans risque.

**Independent Test**: une PR de test est refusée tant que la CI est rouge ; après fusion, `/health`
de staging répond avec `environment: "staging"`.

**Acceptance Scenarios**:

1. **Given** une PR vers `staging` avec un test rouge, **When** on tente de fusionner, **Then**
   GitHub refuse.
2. **Given** l'API déployée, **When** on appelle `/health`, **Then** elle répond sans réveiller la
   base ; `/health/db` vérifie la base.

---

### User Story 4 - Un assistant externe interroge Alimo (Priority: P3)

Un client MCP liste les outils d'Alimo et obtient une fiche produit, les rappels officiels ou des
idées de repas pour un stock fourni, sans rien modifier.

**Why this priority**: amorce de l'écosystème (spec 025), en lecture seule.

**Independent Test**: `tools/list` puis `tools/call what_to_cook` sur `/mcp`.

**Acceptance Scenarios**:

1. **Given** le serveur MCP, **When** un client appelle `tools/list`, **Then** il voit
   `product_by_barcode`, `food_recalls` et `what_to_cook`.

### Edge Cases

- Réseau absent : l'app reste utilisable sur les données du téléphone ; les sources publiques
  affichent un message clair (« RappelConso ne répond pas pour l'instant »).
- Open Food Facts ne connaît pas le code : saisie manuelle proposée, rien n'est inventé.
- Déploiement raté : `main` reste sur la version précédente.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Le dépôt DOIT être autonome : aucun import, lien ou secret d'un autre projet.
- **FR-002**: L'app DOIT être une seule base Flutter pour Android, iOS et web, en cadre mobile.
- **FR-003**: Les écrans DOIVENT utiliser les tokens et composants tirés des planches.
- **FR-004**: L'app NE DOIT JAMAIS se connecter à la base ; seule l'API le fait.
- **FR-005**: L'API DOIT vérifier les JWT Neon Auth par JWKS et refuser (`503`) toute route protégée
  si l'authentification n'est pas configurée.
- **FR-006**: `/health` NE DOIT PAS toucher la base ; `/health/db` le fait.
- **FR-007**: Le moteur DOIT être identique en Dart et en TypeScript, prouvé par `engine-spec/cases`.
- **FR-008**: L'API DOIT exposer un serveur MCP Streamable HTTP sans état, en lecture seule à ce
  stade.
- **FR-009**: Les migrations DOIVENT séparer `catalog` (données publiques) et `household` (foyer).
- **FR-010**: Chaque environnement (staging, production) DOIT avoir son projet Neon, ses secrets et
  son image Coolify.
- **FR-011**: La CI DOIT lancer l'analyse Flutter, les tests du moteur, la vérification de types et
  les tests de l'API ; `staging` et `main` DOIVENT être protégées.

### Key Entities

- **Foyer** : la mémoire partagée (lots, plan, courses, achats, repas, membres, réglages).
- **Membre** : une personne Neon Auth (`sub`) rattachée à un foyer avec un rôle.
- **Produit (catalogue)** : fiche publique sourcée par GTIN.
- **Rappel (catalogue)** : fiche RappelConso, ses GTIN et lots.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Les 14 planches ont un écran qui leur correspond, vérifié à l'œil en 430 × 900.
- **SC-002**: Le moteur passe les mêmes cas en Dart et en TypeScript (14/14 aujourd'hui).
- **SC-003**: Une personne crée un compte et retrouve son foyer sur un second appareil en moins de
  2 minutes.
- **SC-004**: Une PR à CI rouge ne peut pas être fusionnée dans `staging` ni `main`.
- **SC-005**: `/health` répond en moins de 200 ms sans réveiller la base.

## Assumptions

- Neon Auth (Better Auth géré) ; JWT obtenu par `GET /token` ; le cookie de session est rejoué dans
  un en-tête `Cookie` sur mobile (leçons tirées d'expériences précédentes, sans partage de code).
- Coolify : une image par environnement ; l'API sert l'app web et l'API sur 8790. Le site
  commercial (TanStack Start) aura sa propre image (spec 026).
- Le foyer se synchronise par état versionné et fusion à trois (décision 0010) ; le journal
  d'événements par lot côté serveur reste à la spec 002.

## État réel (2026-12-03)

| Exigence | État | Preuve |
|---|---|---|
| FR-001 | fait | dépôt public `Jean-claude21/alimo`, décision 0001 |
| FR-002, FR-003 | fait | 14 planches implémentées, vérifiées dans le navigateur en 430 × 900 |
| FR-004 | fait | aucun client Postgres dans l'app ; l'app parle à l'API seulement |
| FR-005 | fait | Neon Auth relayé par l'API (`/v1/auth/*`), JWT vérifié par JWKS ; `api/test/household.test.ts`, `api/test/live-staging.test.ts` |
| FR-006 | fait | `https://alimo-staging.kete.digital/health` sans base, `/health/db` avec |
| FR-007 | fait | 14/14 Dart, 14/14 TypeScript |
| FR-008 | fait | test MCP `tools/list`, et `POST /mcp` 200 sur staging |
| FR-009 | fait | migrations 0001 et 0002 appliquées sur `alimo-staging`, rejouées en CI |
| FR-010 | fait pour staging | Neon `alimo-staging` (Kete), image `deploy/Dockerfile`, Coolify `alimo-staging` ; production à créer à la première mise en production |
| FR-011 | fait | CI (App et moteur Dart, API, Base) ; `staging` et `main` protégées, CI requise, administrateurs compris |

Parcours vérifié sur le staging déployé : inscription → jeton → foyer créé → état envoyé (version 1)
→ invitation → mauvais mot de passe refusé (401). Dans l'app : compte créé, stock fusionné entre deux
appareils (SC-003).
