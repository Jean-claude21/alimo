# Architecture d'Alimo

Référence visuelle : les 12 planches `ALIMO_PLAQUETTES` et le prototype HTML `ALIMO_CODE_SOURCE`.
Cible : **une seule app Flutter, mobile**. Le web est la même app mobile, centrée dans un cadre de téléphone. Jamais de dashboard, jamais de mise en page bureau.

---

## 1. Le nœud central : la mémoire alimentaire du foyer

Tout ce qui est autour lit cette mémoire et n'écrit **que** par elle.

| Couche | Rôle | Où ça vit |
|---|---|---|
| Identité | Ce qu'est un aliment : GTIN, nom, catégorie, nutrition, allergènes | Miroir OFF local + Ciqual + synonymes FR (schéma `catalog`, séparé, ODbL) |
| Présence | Ce que le foyer a : lots, quantité, emplacement, **confiance** (vu / probable / à vérifier) | Table `lot` + journal `lot_event` |
| Statut | Ce que vaut le lot maintenant : DLC/DDM, ouvert, congelé, rappel sanitaire | Moteur Food Science (Dart + TS, mêmes cas de test JSON) |
| Écriture unique | Toute modification passe par une commande confirmée, idempotente, compensable | Food Action |

Le journal reprend exactement les opérations du prototype : `achat`, `ouverture`, `congelation`, `decongelation`, `consommation`, `perte`, `correction`, `rangement`, plus `verification` (pour la confiance).

Règle : **le moteur calcule, l'IA propose** (décision 0008). L'IA ne modifie jamais le stock. Elle produit une proposition, et c'est l'utilisateur qui confirme.

---

## 2. Les éléments autour du nœud (planche par planche)

Chaque élément suit le **contrat d'univers** :
- il lit une projection ;
- il demande des propositions ;
- il envoie des commandes.

Aucun univers ne possède son propre stock ni ses propres règles sanitaires.

### 01 · Aujourd'hui (accueil)
- **Écran** : « Ce soir, on cuisine. » Une carte repas faisable, les ingrédients disponibles, « À utiliser bientôt », et les raccourcis Scanner et Ma cuisine.
- **Implémentation** : la vue `TodayView` (Stacked) lit trois projections locales :
  - `feasible_meals`, calculé par le moteur Dart à partir du stock et du corpus de recettes ;
  - `use_soon`, avec les DLC proches et les lots ouverts ;
  - `alerts_top`, la seule alerte prioritaire.
  
  L'écran fonctionne hors ligne. Il n'y a aucun appel réseau au rendu.
- **Vision** : une seule décision par écran. Le soir, l'app répond à « on mange quoi » avant qu'on pose la question. Un rappel sanitaire passe devant tout le reste, sans animation.

### 02–03 · Capture (6 modes : Vidéo, Photo, Code-barres, Ticket, Voix, Saisie)
- **Écran** : l'image avec des repères numérotés, la liste « Vérifier N articles », « Ajouter N articles à ma cuisine » et le formulaire d'édition.
- **Implémentation** : un paquet `alimo_capture` qui expose une interface `CaptureSource` par mode et produit des **lignes candidates**. Les lignes candidates ne sont jamais écrites directement dans le stock.
  - Code-barres : `mobile_scanner`, qui marche sur mobile et sur web (ZXing en JS).
  - Photo et vidéo : enregistrement local, envoi vers le stockage objet Neon, puis `POST /v1/captures`.
    - Côté serveur, FFmpeg extrait environ 1 image par seconde.
    - gpt-5.5 (AI SDK) identifie les produits.
    - Une photo rapprochée sert à lire les dates.
    - Sur mobile, ML Kit lit le texte en direct. Sur web, la lecture se fait côté serveur (`camera_web` ne donne pas accès au flux d'images).
  - Ticket : photo du ticket, puis OCR et analyse par l'IA côté serveur, ce qui donne les lignes et les **prix réels**.
  - Voix : la dictée du clavier, comme dans le prototype. Elle est fiable, gratuite et marche partout. La transcription serveur viendra plus tard si besoin.
  - Saisie : un formulaire partagé, `LotForm`.
  - Validation : une seule commande `AddLots` contenant tous les articles cochés.
- **Vision** : « Montre ce que tu as. » Filmer ses courses doit prendre moins de temps que de les ranger. L'IA repère, l'humain valide d'un geste. Chaque ligne affiche sa confiance.

### 04 · Fiche produit
- **Écran** : la photo, le nom, les ingrédients, les valeurs nutritionnelles pour 100 g, les allergènes et la source, puis « Ajouter à ma cuisine » et « Ajouter à ma liste de courses ».
- **Implémentation** : `GET /v1/products/{gtin}`, servi par le **miroir OFF local** (import du dump puis deltas quotidiens à heure pile), complété par Ciqual quand l'aliment est générique. Le résultat est mis en cache dans Drift. La mention de source (OFF / Ciqual, licence, date) est **obligatoire**.
- **Vision** : remplacer les « valeurs fictives de maquette » par des données réelles, sourcées et datées. Quand on ne sait pas, on le dit.

### 05 · Ma cuisine (Frigo / Placard / Congélateur) et Réconcilier
- **Écran** : des onglets par zone, une liste d'aliments, « Vérifier cette zone » et « Vérifier avec la caméra ».
- **Implémentation** : la projection `inventory_by_zone` est triée par confiance puis par date. « Réconcilier » est le parcours **Magic Reset** :
  - l'app ne montre que les lots « à vérifier » de la zone ;
  - chaque geste (là / plus là / quantité) émet une commande `VerifyLot` ou `ConsumeLot` ;
  - « Vérifier avec la caméra » réutilise la Capture en mode comparaison.
- **Vision** : l'inventaire n'est jamais parfait, et c'est normal. La confiance baisse avec le temps, et l'app demande une vérification ciblée plutôt qu'un inventaire complet.

### 06 · Vie d'un lot
- **Écran** : le détail du lot, la modification de la date DLC/DDM, une opération avec sa date réelle et un rappel personnel, puis l'historique.
- **Implémentation** : la timeline vient directement de `lot_event`. Les commandes sont `EditLot`, `LogLotEvent(type, date réelle)` et `SetReminder`. Le moteur recalcule le statut après chaque opération (ouverture → délai après ouverture, congélation → nouvelle échéance). Les règles viennent de `engine-spec/` et sont testées des deux côtés.
- **Vision** : le lot est l'unité de vérité. Deux paquets d'œufs = deux lots, deux dates.

### 07 · Alertes, notifications, RappelConso
- **Écran** : le centre d'alertes, le réglage du délai (J-2) et de l'heure (18:00), le test, la recherche par code-barres et les avis publics.
- **Implémentation** :
  - Les rappels DLC/DDM sont **planifiés localement** (`flutter_local_notifications`) à partir des projections, donc ils marchent hors ligne.
  - RappelConso : un job **horaire, à heure pile** importe le jeu de données V2, puis fait la correspondance GTIN + lot + marque avec les lots de tous les foyers. En cas de correspondance, une alerte est créée et un push FCM part.
  - Web : notifications FCM web. Sur iOS, elles ne marchent qu'avec la PWA installée sur l'écran d'accueil. Sinon, l'alerte s'affiche dans l'app, comme le dit la planche 07.
- **Vision** : la sécurité prime sur tout. Statut, raison, source, action, sans ton festif. Jamais anxiogène : un fait, une action.

### 08 · Cuisine guidée et déclaration du repas
- **Écran** : le menu Repas, les étapes de la recette avec minuteur, puis « Repas et restes » (portions mangées, restes, rangement, « Déduire les ingrédients du stock »).
- **Implémentation** :
  - Le corpus de recettes est **le nôtre, en français**. TheMealDB est exclu (anglais, clé payante).
  - Les recettes sont un modèle structuré : ingrédients normalisés vers l'Identité, étapes, techniques liées.
  - Le minuteur est local, avec une notification et `wakelock` pendant la cuisson.
  - La fin du repas est **une seule commande** `LogMeal`, qui :
    - déduit les ingrédients ;
    - crée un lot « restes » avec une DLC calculée par le moteur ;
    - enregistre le repas pour l'Équilibre.
- **Vision** : c'est le moment « Sortir » de la boucle quotidienne. Un seul geste ferme la boucle : on a mangé, il reste deux portions, au frigo.

### 09 · Équilibre, techniques, découverte
- **Écran** : le bilan des repas déclarés, « Apprendre un geste » / « Geste marqué comme vu », puis Découvrir.
- **Implémentation** :
  - L'Équilibre est une projection des repas déclarés croisés avec la nutrition Ciqual/OFF. Il est présenté **en phrases, pas en graphiques en grille**.
  - Les techniques sont du contenu structuré avec une commande `MarkTechniqueSeen`.
  - Découvrir propose des recettes faisables ou presque faisables (« 1 ingrédient à compléter »), classées par le moteur.
- **Vision** : une progression sans culpabilité. On apprend des gestes, on découvre des plats. Pas de série perdue, pas de score.

### 10 · Planning et courses
- **Écran** : les repas de la semaine, « Planifier un repas », « Ajouter les manquants aux courses », la liste de courses avec prix estimés et « Enregistrer les achats cochés ».
- **Implémentation** :
  - Tables `plan_slot` et `shopping_item`.
  - « Manquants » = besoins des recettes planifiées − stock projeté, **calculé par le moteur**.
  - Le prix estimé vient de l'historique des achats du foyer, puis d'Open Prices en complément.
  - La liste est partagée dans le foyer.
- **Vision** : la semaine se prépare en deux gestes. La liste se remplit toute seule à partir des repas prévus.

### 11 · Achats et budget
- **Écran** : confirmer le total payé, ranger les achats préremplis, le budget de la semaine (prévu, dépensé, restant), « Repas avec tes réserves » et la modification du plafond.
- **Implémentation** :
  - « Enregistrer les achats cochés » est la commande `RecordPurchase(total réel)`.
  - Les lignes sont préremplies dans la Capture (mode Saisie), puis la commande `AddLots` est envoyée.
  - Le budget est une projection hebdomadaire (plafond − somme des achats).
  - Les prix viennent **des achats réels du foyer** (tickets, totaux confirmés). Pas de scraping de drive.
- **Vision** : **Magic Budget**. On ne montre pas que des euros : on montre ce qu'on peut cuisiner avec ce qu'on a déjà, pour rester dans le budget.

### 12 · Compagnon et foyer
- **Écran** : « Demander à Alimo », les suggestions tirées du stock, Mon foyer (membres, espaces partagés) et l'invitation.
- **Implémentation** :
  - Compagnon : `POST /v1/companion` (streaming) avec gpt-5.5 via l'AI SDK. Le compagnon utilise **les mêmes outils que le serveur MCP** (lecture du stock, recettes faisables, proposer un plan). Toute action sort sous forme de proposition, que l'utilisateur confirme dans l'app.
  - Foyer : tables `household` et `member` avec rôles. Invitation par lien signé. La synchronisation multi-membres repose sur un « sync hint » FCM, puis une récupération par curseur.
- **Vision** : un compagnon qui connaît la cuisine du foyer. Il ne fait rien sans confirmation. Le foyer est l'unité, pas l'individu.

---

## 3. L'app Flutter (mobile + web en tant que mobile)

```
alimo/                         (monorepo Melos, FVM 3.47.5, pub workspaces)
├─ apps/alimo/                 app Flutter unique : android, ios, web
├─ packages/
│  ├─ alimo_design/            tokens DTCG → ThemeData généré, composants, Rive (pousse), goldens
│  ├─ alimo_core/              modèles (freezed), commandes, contrats d'univers
│  ├─ alimo_engine/            Food Science en Dart (dates, confiance, faisabilité, restes)
│  ├─ alimo_data/              Drift (SQLite / wasm+OPFS sur web), outbox, sync, client API
│  └─ alimo_capture/           CaptureSource par mode + implémentations par plateforme
├─ engine-spec/                cas de test JSON partagés Dart ⇄ TS
└─ api/                        Node 22 · Hono · zod · pg · esbuild → 1 fichier
   ├─ src/modules/{knowledge,memory,science,action,economy,intelligence,companion,household}
   ├─ src/engine/              Food Science en TS (mêmes cas engine-spec)
   ├─ src/mcp/                 @modelcontextprotocol/sdk (Streamable HTTP)
   └─ src/jobs/                OFF delta, RappelConso, rappels (à heure pile)
```

- **Web = mobile** : un widget `MobileFrame` à la racine. Au-delà de 480 px de large, l'app est centrée dans un cadre de 430 px sur fond crème. **Aucun** point de rupture bureau, aucune mise en page adaptative.
- **Capacités par plateforme** : un `CapabilityRegistry` (flux caméra, ML Kit, haptique, notifications, vibrations). Sur le web, chaque capacité manquante bascule vers son équivalent serveur ou vers une version simplifiée, jamais vers un écran cassé.
- **Hors ligne d'abord** :
  - Une commande est appliquée localement par le moteur Dart (mise à jour optimiste), placée dans l'outbox avec une clé d'idempotence, puis envoyée par `POST /v1/commands`.
  - Le serveur valide avec le moteur TS, écrit l'événement **et les projections dans la même transaction**, puis renvoie la version qui fait foi.
  - La récupération se fait avec `GET /v1/sync?since=curseur` au retour dans l'app, ou sur un sync hint FCM. **Pas de WebSocket, pas de LISTEN/NOTIFY** (Neon peut se mettre en veille).
- **Design** : `alimo.tokens.json` est aligné sur les planches (Manrope, vert profond, surfaces vert-gris clair, 4 onglets Aujourd'hui · Cuisine · Repas · Courses). Les tokens génèrent le thème. Le design passe par le skill Impeccable.

## 4. Le serveur

- **API `/v1`** : REST + zod, OpenAPI générée, client Dart généré. Routes principales :
  - `commands`, `sync`
  - `products/{gtin}`, `captures`
  - `recipes`, `companion`
  - `recalls`, `households`, `invitations`
- **MCP** :
  - Outils de lecture : `inventory`, `use_soon`, `feasible_meals`, `shopping_list`, `budget`.
  - Outils de proposition : `propose_meal_plan`, `propose_shopping`.
  - Outils de commande : `add_to_shopping_list`, `log_meal`. Ils passent par Food Action et renvoient une **proposition à confirmer** tant que le foyer n'a pas autorisé l'écriture directe.
  
  L'authentification se fait par OAuth, par foyer. Le compagnon de l'app et les clients MCP externes partagent **le même registre d'outils**.

  **État actuel (spec 025)** : jetons personnels (`Authorization: Bearer alimo_…`, créés dans
  l'app, empreinte seule en base) au lieu d'OAuth ; outils `household_summary`, `list_stock`,
  `calendar`, `shopping_list`, `suggest_meals`, `get_recipe`, `add_to_stock`, `use_food`,
  `add_to_shopping_list`, `plan_meal`, `record_purchase`, `set_equipment`, plus les outils
  publics. L'écriture est directe (jeton « écriture » et rôle non « lecture »), journalisée.
- **Jobs**, au plus horaires et toujours à heure pile :
  - RappelConso toutes les heures ;
  - deltas OFF chaque jour ;
  - baisse de confiance chaque jour ;
  - préparation des pushes.
  
  `/health` ne touche jamais la base de données.
- **Données** :
  - Neon Postgres, un projet par environnement.
  - Schéma `catalog` (ODbL, public, jamais mélangé avec les données privées) et schéma `household` (privé).
  - Médias dans le stockage objet Neon (`alimo-media`), URL signées.
- **Déploiement** : une image Docker (Node + FFmpeg) sur Coolify. Secrets dans `.secrets/` (hors dépôt). Sentry côté app et côté serveur.

## 5. Phasage (spec-kit : une spec = branche `NNN-slug` = PR vers `staging`)

On garde la largeur : tous les univers sont prévus. L'ordre suit la profondeur, le nœud d'abord.

| # | Branche | Contenu | Planches |
|---|---|---|---|
| 001 | `001-socle` | Monorepo, FVM, Melos, tokens → thème, MobileFrame, CI, serveur Hono, Neon, Coolify | 01 (coquille) |
| 002 | `002-memoire-foyer` | Lots, journal, Drift, outbox, sync, Food Action, engine-spec v1 (dates, confiance) | — |
| 003 | `003-ma-cuisine-lots` | Zones, détail lot, opérations, Réconcilier | 05, 06 |
| 004 | `004-saisies` | Saisie, code-barres, dictée, ticket texte | 03 |
| 005 | `005-fiche-produit` | Miroir OFF, Ciqual, fiche sourcée | 04 |
| 006 | `006-alertes-rappels` | Rappels locaux, RappelConso horaire, FCM | 07 |
| 007 | `007-repas-guides` | Corpus FR, cuisine guidée, LogMeal, restes | 08 |
| 008 | `008-planning-courses` | Planning, manquants, liste partagée | 10 |
| 009 | `009-achats-budget` | RecordPurchase, prix réels, budget | 11 |
| 010 | `010-capture-magique` | Photo/vidéo, FFmpeg, IA, repères, ticket photo | 02 |
| 011 | `011-equilibre-decouverte` | Équilibre en phrases, techniques, découvrir | 09 |
| 012 | `012-compagnon-mcp` | Compagnon, serveur MCP, registre d'outils commun | 12.1-12.2 |
| 013 | `013-foyer-partage` | Membres, invitations, sync multi-membres | 12.3-12.4 |
| 014 | `014-aujourdhui-vivant` | Accueil complet, pousse Rive, moments ludiques | 01 |

## 6. Authentification
Neon Auth (décision 0003) : l'app obtient une session et un JWT auprès de Neon Auth, appelle l'API
avec le JWT ; l'API vérifie par JWKS et seule l'API touche la base.

## 7. Points ouverts
- Licence Ciqual, à confirmer avant publication.
- Taille et rédaction du corpus de recettes de départ.
