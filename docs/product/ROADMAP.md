# Feuille de route

Source du périmètre : le référentiel produit privé (12 univers, 4 Magic, jalons J0 à J5, 35 entrées
de la vision d'origine), l'architecture système (contrôles ARCH-01 à ARCH-09, RGPD, MCP) et
l'expérience créative (fluidité, accessibilité, avatar). Principe X de la constitution : rien
ne sort du périmètre sans décision écrite.

Une spec = `specs/NNN-slug` = une branche `NNN-slug` depuis `staging` = une PR vers `staging`.
Chaque spec livre aussi, pour ses écrans : accessibilité (tailles, contrastes, lecteur d'écran,
mains occupées en cuisine) et fluidité (contrat 7.1 de l'expérience créative).

États : **fait** (prouvé, branché) · **local** (marche dans l'app, sans serveur) · **amorcé** (une
partie existe) · **à faire**.

## Jalons

| Jalon | Contenu | Specs |
|---|---|---|
| **J1 · Boucle stock utilisable** | Saisies, code-barres, inventaire par lots, corrections, règles France de base, recettes sur stock, Reset guidé, Food Action en ligne | 001 à 007, 015, 023 (bases) |
| **J2 · Pilote domestique** | Vidéo et ticket, cuisine guidée, restes et transformations, alertes et rappels, coût par portion, Academy, avatar optionnel | 006, 007, 010, 012, 014, 016, 019, 021, 023, 027 |
| **J3 · Budget, Plan, foyers** | Magic Budget, plan flexible, prix et alternatives, autonomie, partage, monétisation | 008, 009, 013, 017, 018, 020, 024, 026 |
| **J4 · Écosystème** | MCP complet et partenaires par contrat, nutrition, Discover, proactivité | 011, 012, 022, 025 |
| **J5 · Échelle** | Autres territoires, personnalisation | à spécifier après J4 |

## Specs

| # | Spec | Contenu | Univers · Magic | Vision | Planches | Jalon | État |
|---|---|---|---|---|---|---|---|
| 001 | `001-socle` | Workspace, design des planches, navigation, API Hono, MCP de base, Neon, Neon Auth, Coolify, CI | — | 34 | 01 | J1 | fait en staging (production à créer) |
| 002 | `002-memoire-foyer` | Lots, journal, Food Action côté serveur, outbox et sync, idempotence, concurrence | U02 | 03, 09, 12 | — | J1 | local |
| 003 | `003-ma-cuisine-lots` | Zones et emplacements personnalisés, détail du lot, opérations, corrections auditables | U02, U03 | 10, 12, 14 | 05, 06 | J1 | local (emplacements personnalisés à faire) |
| 004 | `004-saisies` | Saisie, code-barres, dictée, ticket texte, revue et confirmation unique | U01 | 06, 07, 08, 09 | 03 | J1 | fait : scan caméra, dictée réelle, ticket lu par ML Kit (Android, iOS), IA de l'API en option ; OCR web à faire |
| 005 | `005-fiche-produit` | Miroir OFF, Ciqual, produit inconnu, fiche sourcée | U01, U05 | 06, 21 | 04 | J1 | fait : OFF en direct (Nutri-Score, NOVA, 8 valeurs), repères Ciqual pour les aliments bruts ; miroir local à faire |
| 006 | `006-alertes-rappels` | DLC/DDM, ouverture, congélation, rupture de froid, rappels GTIN + lot, notifications | U03 | 13, 14, 15, 16 | 07 | J1–J2 | amorcé (in-app, RappelConso en direct ; notifications et lot à faire) |
| 007 | `007-repas-guides` | Corpus FR, recettes sur stock, cuisine guidée, repas déclarés, restes | U04 · Magic Meal | 17, 19 | 08 | J1–J2 | local |
| 008 | `008-planning-courses` | Plan par jours et créneaux, besoins dérivés, liste, conditionnements | U08, U06 | 23, 27 | 10 | J3 | local |
| 009 | `009-achats-budget` | Achats réels, dépenses, plafond hebdomadaire | U07 | 25 | 11 | J2 | local |
| 010 | `010-capture-magique` | Photo et vidéo, FFmpeg, perception IA, revue par ligne, brouillon repris | U01 · Magic Capture | 04, 05 | 02 | J2 | amorcé (repères manuels, vidéo choisie sans analyse) |
| 011 | `011-equilibre` | Apports estimés, nutrition Ciqual, couverture et sources | U05 | 21 | 09 | J2–J4 | amorcé (repas déclarés) |
| 012 | `012-compagnon` | IA texte, voix et image, personnalité, mémoire, proactivité réglable, avatar | U09 | 28 | 12 | J2–J4 | amorcé (suggestions du moteur ; IA active sur staging : Cloudflare Workers AI lit dictées et tickets) |
| 013 | `013-foyer-partage` | Invitations, rôles, profils privés, stock et listes partagés | U11 | 30 | 12 | J3 | amorcé (membres locaux) |
| 014 | `014-aujourdhui-vivant` | Accueil contextuel, retour après absence, moments, mouvement | — | 16, 32 | 01 | J2 | amorcé |
| 015 | `015-magic-reset` | Zone choisie, relevé (vidéo, photo ou saisie), écarts, confirmation, zone non vue intacte | U02 · Magic Reset | 32 | 05 | J1–J2 | fait en saisie (relevé, écarts, confirmation, doublons) ; photo et vidéo à faire |
| 016 | `016-transformations` | Préparations maison, portions et filiation, batch cooking, congélation de portions, substitutions, équipements | U04, U02 | 11, 18, 19, 20 | 08 | J2 | amorcé (restes créés après un repas) |
| 017 | `017-profils-contraintes` | Allergies, régimes, préférences, objectifs individuels, données sensibles | U05, U11 | 22 | 09, 12 | J2–J3 | à faire |
| 018 | `018-prix-market` | Prix observés (Open Prices, tickets), promotions sourcées, comparaison de paniers, alternatives | U06 | 24 | 10, 11 | J3 | à faire |
| 019 | `019-cout-pertes-autonomie` | Coût par recette et par portion, pertes valorisées, autonomie alimentaire | U07 | 01, 25, 26 | 11 | J2–J3 | à faire |
| 020 | `020-magic-budget` | Budget, horizon, personnes → plan et achats, hypothèses, plafond irréalisable expliqué | U07, U08 · Magic Budget | 25, 27 | 10, 11 | J3 | à faire |
| 021 | `021-academy` | Capsules techniques, hygiène, conservation, versions des règles, parcours | U10 | 19, 29 | 09 | J2 | amorcé (3 techniques) |
| 022 | `022-discover-communaute` | Cuisines du monde, recettes communautaires, attribution, modération | U12 | 31 | 09 | J4 | amorcé (découvrir sur le corpus) |
| 023 | `023-rgpd-comptes` | Consentements, export, suppression vérifiée, rétention, registre des traitements | transversal | 34 | — | J1–J2 | amorcé : export et suppression tout ou rien, vérifiés sur staging ; consentements et registre à faire |
| 024 | `024-abonnement` | Offre gratuite et payante, quotas, paiement | transversal | 35 | — | J3 | à faire |
| 025 | `025-ecosysteme-mcp` | Registre MCP complet, OAuth, propositions confirmées, webhooks, contrats partenaires | U09 | 33 | — | J4 | amorcé (3 outils publics) |
| 026 | `026-site-commercial` | Site TanStack Start : promesse, offres, inscription | — | 02, 35 | — | J3 | à faire |
| 027 | `027-exploitation` | Observabilité, sauvegardes et restauration, désactivation par fonctionnalité | transversal | — | — | J2 | à faire |

## Couverture

### Les 12 univers

| Univers | Specs |
|---|---|
| U01 Capture | 004, 005, 010 |
| U02 Kitchen | 002, 003, 015, 016 |
| U03 Care | 003, 006 |
| U04 Cook | 007, 016 |
| U05 Balance | 005, 011, 017 |
| U06 Market | 008, 018 |
| U07 Budget | 009, 019, 020 |
| U08 Plan | 008, 020 |
| U09 Companion | 012, 025 |
| U10 Academy | 021 |
| U11 Family | 013, 017 |
| U12 Discover | 022 |

### Les 4 Magic

| Magic | Spec principale | Appuis |
|---|---|---|
| Magic Capture | 010 | 004, 005 |
| Magic Meal | 007 | 012, 016, 017 |
| Magic Budget | 020 | 008, 009, 018, 019 |
| Magic Reset | 015 | 003, 010, 014 |

### Les 35 entrées de la vision d'origine

| N° | Thème | Specs |
|---|---|---|
| 01 | Origine et autonomie alimentaire | `VISION.md`, 019 |
| 02 | Promesse, public, scénarios | `VISION.md`, 026 |
| 03 | Cycle de l'achat à la perte | 002 |
| 04 | Capture vidéo des courses | 010 |
| 05 | Reconnaissance par photo | 010 |
| 06 | Code-barres | 004, 005 |
| 07 | Tickets de caisse | 004, 018 |
| 08 | Voix, texte, saisie simple | 004 |
| 09 | Dates, lots, quantités, unités | 002, 004 |
| 10 | Frigo, congélateur, placards | 003 |
| 11 | Équipements | 016 |
| 12 | Historique, déplacements, corrections | 002, 003 |
| 13 | DLC, DDM, ouverture | 006 |
| 14 | Congélation, décongélation, restes | 003, 006, 016 |
| 15 | Alertes et rappels | 006 |
| 16 | Prioriser ce qui doit partir | 006, 014 |
| 17 | Recettes avec les réserves | 007 |
| 18 | Substitutions | 016 |
| 19 | Cuisine guidée, techniques, batch cooking | 007, 016, 021 |
| 20 | Transformations, portions, préparations | 016 |
| 21 | Apports et équilibre | 005, 011 |
| 22 | Allergies, préférences, objectifs | 017 |
| 23 | Liste de courses et besoins | 008 |
| 24 | Prix locaux, promotions, alternatives | 018 |
| 25 | Dépenses et coût par portion | 009, 019, 020 |
| 26 | Pertes et autonomie | 019 |
| 27 | Planification et anticipation | 008, 020 |
| 28 | Compagnon, personnalité, mémoire, voix | 012 |
| 29 | Apprentissage | 021 |
| 30 | Foyer et partage | 013 |
| 31 | Cuisines du monde, communauté | 022 |
| 32 | Reprendre après une période d'oubli | 014, 015 |
| 33 | Nutrition et sport (partenaire) | 025, par contrat uniquement |
| 34 | Lancement France, consentements | 001, 023 |
| 35 | Offre et trajectoire | 024, 026 |

### Contrôles d'architecture

| Contrôle | Specs |
|---|---|
| ARCH-01 Idempotence | 002, 010 |
| ARCH-02 Concurrence | 002, 013 |
| ARCH-03 Filiation et coût | 016, 019 |
| ARCH-04 Science et rappels | 006 |
| ARCH-05 Autorisation | 001, 013, 025 |
| ARCH-06 Perception et Reset | 010, 015 |
| ARCH-07 Reprise et effacement | 023, 027 |
| ARCH-08 Économie | 018, 020 |
| ARCH-09 Contrats publics | 001, 025 |

## Décisions ouvertes (à trancher avant la bêta)

PV-01 à PV-08 du référentiel produit (privé) : périmètre, nom, public prioritaire, offre, prix
locaux, nutrition et santé, intégrations partenaires, avatar et proactivité. Chaque spec concernée
les rappelle dans sa section « Questions ».
