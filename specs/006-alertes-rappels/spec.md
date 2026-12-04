# Feature Specification: Calendrier de conservation, alertes et rappels

**Feature Branch**: `006-alertes-rappels`

**Created**: 2026-12-03

**Status**: Parties 1 et 2 implémentées : calendrier de conservation, gestes, conseils,
emplacements précis ; notifications sur le téléphone, rappels RappelConso par numéro de lot.

**Input**: feuille de route (006 et 003) et note de cadrage du 2026-12-03, §§ 7 à 12 et 25 : « la
gestion des dates de péremption constitue le point de départ […] chaque produit doit disposer
d'un calendrier de conservation individualisé ».

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Savoir jusqu'à quand, et pourquoi (Priority: P1)

En ouvrant un lot, la personne voit d'abord **l'échéance qui fait foi**, en clair (« À finir avant
le dim. 6 déc. · dans 2 jours »), **sa raison** (« Ouvert le jeu. 3 déc. · 3 jours une fois
ouvert ») et **sa source** (Emballage, Ouverture, Congélation, Décongélation, Estimation).

**Acceptance Scenarios**:

1. **Given** une crème DLC 20/12 ouverte le 03/12, **Then** l'échéance est le 06/12, source
   « Ouverture » ; la DLC reste affichée à part dans « Dates du lot ».
2. **Given** une DDM passée, **Then** Alimo dit « DDM passée » et « reste consommable si
   l'emballage est intact », jamais « ne le consomme pas ».
3. **Given** une DLC passée, **Then** « Date dépassée · ne le consomme pas ».
4. **Given** « DLC ou DDM ? », **Then** une feuille explique la différence en quatre points, dont
   « une date de fabrication ou un numéro de lot ne sont pas des dates limites ».

### User Story 2 - Un produit sans date : une estimation honnête (Priority: P1)

Bananes, pain, légumes : pas de date imprimée. Alimo estime selon la catégorie, l'état et
l'emplacement, l'affiche comme **estimation** (« À regarder vers le… », « pas une date de
l'emballage, ni une garantie ») et demande l'état (« Encore verte · Jaune · Tachetée ») pour
affiner. Rangé là où il se garde mal (pain au frigo), Alimo **n'estime pas** et propose de le
ranger ailleurs. Sans catégorie connue, Alimo **n'invente rien** et demande la date.

**Acceptance Scenarios**:

1. **Given** des bananes « Tachetée » achetées le 03/12, **Then** l'estimation est le 04/12.
2. **Given** une estimation passée, **Then** le statut est « à vérifier » (jamais « périmé »).
3. **Given** un aliment inconnu sans date, **Then** aucune date n'apparaît.

### User Story 3 - Les gestes en un appui (Priority: P1)

« Ce que tu en fais » : Ouvert (ou Coupé pour un produit frais), Congelé, Décongelé, J'en ai
utilisé, Déplacé, Fini, Donné, Jeté. Un appui enregistre le geste aujourd'hui ; un bandeau
propose **Annuler**. « Enregistrer une opération » garde la saisie d'une date passée et d'un
rappel personnel (planche 06.3).

**Acceptance Scenarios**:

1. **Given** un lot congelé puis décongelé, **Then** l'échéance devient « décongélation + délai
   court », la date imprimée n'est **jamais effacée** mais « ne compte plus », et Alimo dit
   « ne le recongèle pas ».
2. **Given** « Congelé » sur un lot déjà décongelé, **Then** Alimo demande confirmation : « cuisiné,
   il peut repartir au congélateur ».
3. **Given** « J'en ai utilisé » 0,5 sur 1, **Then** il reste 0,5 ; tout utilisé retire le lot.

### User Story 4 - Bien le conserver, au bon moment (Priority: P2)

Chaque lot reconnu montre « Bien le conserver » : où, comment, une fois ouvert, au congélateur,
pour décongeler, pourquoi, avec ses sources. Le conseil de rangement apparaît **dès qu'on tape le
nom** dans le formulaire ; la revue de capture range d'après le registre (tomates hors du frigo).

### User Story 5 - Emplacements précis (Priority: P2, spec 003)

« Où exactement » : étagère du haut, bac à légumes, porte, panier à fruits… ou un emplacement
libre. « Ma cuisine » filtre par emplacement dès qu'une zone en compte.

### User Story 6 - Un message par jour, pas plus (Priority: P1, partie 2)

Sur Android et iOS, Alimo envoie **un seul message par jour**, à l'heure choisie, qui regroupe les
aliments à utiliser (« 3 aliments à utiliser : Lait (demain), Steak (aujourd'hui)… »). Chaque
aliment est cité deux fois au plus : quand il entre dans la fenêtre « bientôt », puis le jour J.
Un appui ouvre le lot (s'il est seul) ou Alertes. L'autorisation est demandée quand on active les
rappels, jamais au démarrage. Sur le web, tout reste dans l'app.

### User Story 7 - Rappel de produit sur mon lot (Priority: P1, partie 2)

Pour les produits scannés (code-barres), Alimo interroge RappelConso au démarrage et à chaque
nouveau produit. Si le **numéro de lot** (ou la plage de lots, ou la date imprimée) figure dans
l'avis : « Produit rappelé : ne le consomme pas », en haut d'Aujourd'hui, dans le lot, et en
notification immédiate. Numéro de lot inconnu : « vérifie le numéro de lot ». Autre lot : rien.

## Requirements *(mandatory)*

- **FR-001** Registre de conservation versionné (`apps/alimo/assets/content/conservation.json`) :
  catégories, mots-clés, durées par lieu et par état, délais après ouverture et décongélation,
  conseils, sources. Durées choisies au plus prudent ; **relecture par un référent sécurité des
  aliments avant la bêta**.
- **FR-002** Correspondance nom → catégorie par mots entiers, le plus long gagne, accents exacts
  départagent (« pâté » ≠ « pâtes »), à égalité la catégorie la plus périssable.
- **FR-003** Les repères sont copiés sur le lot (`care`, avec la version du registre) : le moteur
  reste une fonction pure du lot, identique en Dart et en TypeScript (`engine-spec/cases`).
- **FR-004** `deadline(lot)` : date imprimée et délai après ouverture calculés à part, le plus
  proche gagne ; congélation = repère de qualité ; décongélation = délai court de sécurité ;
  estimation seulement sans date imprimée. Sécurité ou qualité est explicite.
- **FR-005** Food Action : nouveaux événements Découpé, Transvasé, Utilisé en partie, Donné ;
  `moveLot`, `setLotState`, `useSome`, `restoreLot` (annulation) ; aucune date imprimée effacée.
- **FR-007** `planNotifications(foyer, maintenant)` est pur et testé ; `matchRecall(avis, lot)`
  aussi (numéro de lot, plage « 299 à 331 », date imprimée).
- **FR-008** Une notification de rappel n'est envoyée qu'une fois par avis et par lot.
- **FR-006** Lots existants : repères ajoutés au démarrage, sans toucher aux dates ni au journal.

## Indicateurs (spec 027)

Part des lots avec une échéance (imprimée ou estimée), part des estimations corrigées, gestes
annulés, lots jetés après échéance.

## Calendrier du foyer

Aujourd'hui (icône calendrier), Ma cuisine, Ma semaine, Dates et alertes et la loupe ouvrent un
calendrier du mois : un point par type d'élément et par jour (échéance de sécurité, autre date,
repas, achat), la liste du jour choisi, un filtre Tout · Dates · Repas · Achats. Chaque ligne
ouvre l'aliment, la recette ou l'achat. Les échéances sont celles du calendrier de conservation
(`deadline`) : DLC, DDM, ouverture, décongélation, congélation, estimation, fait maison ; puis
les rappels personnels, les repas prévus et mangés, les achats (`calendarItems`, `alimo_engine`).
