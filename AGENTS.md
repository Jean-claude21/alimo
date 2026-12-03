# AGENTS.md — Guide opérationnel d'Alimo

Règles communes : `../REGLES.md`. Décisions : `docs/architecture/decisions/` (elles priment).

## Avant une tâche
0. Constitution : `.specify/memory/constitution.md`. Cycle Spec Kit (skills `speckit-*`) :
   specify → clarify → plan → tasks → analyze → implement → converge.
1. Lire la ligne de `docs/product/ROADMAP.md` et la spec `specs/NNN-*` concernée.
2. Tâche d'interface : `docs/design/DESIGN.md` et la planche de `docs/design/reference/planches/`.
   La planche et le prototype font foi. Le design passe par le skill Impeccable.

## Où trouver quoi
| Besoin | Fichier |
|---|---|
| Vision, univers | `docs/product/VISION.md` ; référentiel privé `.local/sources/` (hors dépôt) |
| Roadmap | `docs/product/ROADMAP.md` |
| Architecture | `docs/architecture/ARCHITECTURE.md` |
| Design system | `docs/design/DESIGN.md`, `docs/design/tokens/alimo.tokens.json` |
| Nouvelles images (GPT / Codex) | `docs/design/IMAGES.md` |
| Exploitation | `docs/OPERATIONS.md` |

## Arborescence
| Dossier | Contenu |
|---|---|
| `apps/alimo` | L'app Flutter unique (Android, iOS, web en version mobile) |
| `packages/alimo_design` | Tokens → thème, composants des planches |
| `packages/alimo_core` | Modèles, commandes, contrats d'univers |
| `packages/alimo_engine` | Moteur Food Science Dart |
| `packages/alimo_data` | Stockage local, outbox, sync, client API, client Neon Auth |
| `packages/alimo_capture` | Modes de capture |
| `engine-spec/cases` | Cas JSON communs aux moteurs Dart et TS |
| `api` | API Hono `/v1`, Food Action, MCP, jobs, moteur TS |
| `site` | Site commercial TanStack Start (aucune fonctionnalité de l'app) |
| `db` | Migrations SQL, tests pgTAP, scripts |
| `deploy` | Image Docker, démarrage |
| `specs` | Specs `NNN-slug` |

## Commandes
```bash
fvm flutter pub get                 # racine : tout le workspace
fvm flutter analyze
cd apps/alimo && fvm flutter run -d chrome
cd packages/alimo_engine && fvm dart test
cd api && npm ci && npm run check && npm test && npm run dev   # :8790
```

## Branches (décision 0002)
`main` = production · `staging` = staging · `NNN-slug` depuis `staging`, PR vers `staging` ·
release : PR `staging` → `main` · `hotfix/<slug>` depuis `main`.

## Tests : utiles, pas systématiques
- Moteur (Dart et TS) : tests sur les cas `engine-spec` à chaque changement de règle.
- Commandes Food Action et migrations : tests sur une vraie base (branche Neon jetable).
- Écrans : un test de fumée par univers et une vérification visuelle contre la planche ; pas de
  test widget par bouton.

## Interdits
Partager du code avec un autre projet · écrire hors de Food Action · données fictives dans un flux de
production · secret dans le dépôt · dashboard ou mise en page bureau.
