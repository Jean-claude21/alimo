# 0002 — Deux environnements : staging et production

- Date : 2026-12-03 · Statut : acceptée

## Décision
| Branche git | Environnement | Neon | Coolify |
|---|---|---|---|
| `main` | Production | projet `alimo`, branche `main` (seule, protégée) | `alimo` |
| `staging` | Staging | projet `alimo-staging`, branche durable `staging` | `alimo-staging` |
| `NNN-slug` | Une spec | branche Neon de test jetable (2 jours) dans `alimo-staging` | — |
| `hotfix/<slug>` | Correctif urgent | — | — |

- Une spec = une branche `NNN-slug` créée depuis `staging` = une PR vers `staging`.
- Mise en production : PR `staging` → `main`.
- Correctif urgent : depuis `main`, PR vers `main`, puis report dans `staging`.
- `main` et `staging` protégées sur GitHub : PR obligatoire, CI verte requise. Jamais `--admin`.
- Staging et production ne partagent jamais un projet Neon (quota par projet).
