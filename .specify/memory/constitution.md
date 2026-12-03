# Alimo — Constitution

> Dérivée des règles communes de l'équipe, des décisions `docs/architecture/decisions/0001` à
> `0009` et du référentiel produit privé (hors dépôt, `.local/sources/`). Elle gouverne le cycle Spec Kit (specify → clarify → plan → tasks →
> analyze → implement → converge). Tout agent s'y conforme.

## Core Principles

### I. Projet autonome — NON NÉGOCIABLE

Alimo vit dans son propre dépôt. Aucun code, aucune base, aucune configuration, aucun secret n'est
partagé avec un autre projet (décision 0001). Une intégration future
passe uniquement par un contrat public (MCP, REST) que la personne autorise et peut retirer.

### II. Mobile uniquement — NON NÉGOCIABLE

Une seule app Flutter pour Android, iOS et le web (décision 0005). Le web est la même app mobile,
centrée. Jamais de dashboard, jamais de mise en page bureau.

### III. Les planches font foi

Le design system est celui des 12 planches et du prototype (`docs/design/`, décision 0007). Un écran
se compare à sa planche avant d'être déclaré fini. Une image manquante se demande à GPT via
`codex exec` avec un brief tiré des planches. Le design passe par le skill Impeccable.

### IV. La mémoire du foyer est le noyau

Identité (OFF, Ciqual), présence (lots et journal, avec confiance), statut (moteur Food Science) et
une seule voie d'écriture : Food Action. Le journal ne s'efface jamais ; une correction est un
nouvel événement. Chaque univers lit la mémoire et n'écrit que par Food Action.

### V. Le moteur calcule, l'IA propose, la personne confirme — NON NÉGOCIABLE

Les règles (dates, conservation, confiance, recettes faisables, coûts) sont calculées par le moteur,
identique en Dart et en TypeScript et vérifié par `engine-spec/cases` (décision 0008). L'IA ne fait
que proposer. Rien n'entre, ne sort ou ne change dans le stock sans confirmation de la personne. Un
scan ambigu n'ajoute rien à lui seul ; un produit absent d'une image n'est jamais supprimé.

### VI. La sécurité alimentaire passe avant tout

Un rappel officiel prime sur tout conseil anti-gaspillage. Une situation « à vérifier » empêche de
recommander la consommation. Chaque verdict dit sa raison, sa source et la date en cause. Une
allergie n'est jamais déclarée compatible sur une donnée incomplète.

### VII. Chaque donnée dit sa source et sa certitude

Mesurée, déclarée, estimée ou inconnue. Un prix a un lieu, une date et un statut. Un inconnu reste
inconnu dans les totaux. Les sources publiques gardent leur licence et leur attribution
(Open Food Facts ODbL, RappelConso Licence Ouverte 2.0, Ciqual).

### VIII. L'API seule touche la base

L'app ne parle jamais à Postgres (décision 0004). Neon Auth émet la session et le JWT ; l'API Hono le
vérifie par JWKS (décision 0003). Chaque donnée du foyer est isolée par foyer ; une invitation ne
donne pas accès aux historiques individuels.

### IX. Que du réel, prouvé

Aucun texte ne promet une fonctionnalité qui n'existe pas. Aucune donnée fictive dans un flux de
production. Une fonctionnalité est finie quand sa preuve est écrite (test, capture, mesure) dans sa
spec. Aucun secret dans le dépôt, un message, un journal ou une réponse d'API.

### X. Largeur et profondeur

La feuille de route couvre les 12 univers, les 4 expériences Magic, les règles transversales et les
35 entrées de la vision d'origine (`docs/product/ROADMAP.md`). Rien n'est retiré du périmètre sans
décision écrite ; une entrée reportée reste visible avec sa raison.

## Contraintes

- Flutter (FVM 3.47.5), pub workspaces, Melos, very_good_analysis ; paquets `alimo_core`,
  `alimo_engine`, `alimo_data`, `alimo_design`, `alimo_capture`.
- API : TypeScript strict, Hono, Zod, `pg`, jose, SDK MCP, Vitest, esbuild.
- Neon : un projet `alimo` (production, branche `main`) et un projet `alimo-staging` ; Neon Auth ;
  `/health` ne touche jamais la base ; tâches au plus horaires, à l'heure pile.
- Coolify : une image Docker par environnement.
- Site commercial : TanStack Start, sans aucune fonctionnalité de l'app (décision 0006).
- Interface en français. Code en anglais ou en français selon le paquet existant.

## Workflow

- Branches (décision 0002) : `main` = production, `staging` = staging. Une spec = un dossier
  `specs/NNN-slug` = une branche `NNN-slug` tirée de `staging` = une PR vers `staging`. Mise en
  production : PR `staging` → `main`. Correctif urgent : `hotfix/<slug>` depuis `main`.
- `staging` et `main` protégées, CI verte obligatoire, jamais `--admin`.
- Tests utiles, pas systématiques : moteur sur les cas partagés ; commandes Food Action et
  migrations sur une vraie base (branche Neon jetable) ; écrans : une fumée par univers et une
  vérification visuelle contre la planche.
- Commits : `feat:`, `fix:`, `docs:`… en français, avec les preuves dans le message.

## Governance

Cette constitution prime sur les habitudes. Toute spec, tout plan et toute PR vérifient sa
conformité ; un écart se justifie par écrit dans le plan. Les décisions d'architecture vivent dans
`docs/architecture/decisions/` et priment sur ce résumé en cas de conflit. Un amendement modifie ce
fichier, sa version et la décision concernée dans la même PR.

**Version**: 1.0.0 | **Ratified**: 2026-12-03 | **Last Amended**: 2026-12-03
