# Exploitation

| | Staging | Production |
|---|---|---|
| Branche git | `staging` | `main` |
| Neon | projet `alimo-staging`, branche `staging` | projet `alimo`, branche `main` |
| Coolify | application `alimo-staging` | application `alimo` |
| Domaine | à définir (`*.kete.digital`) | à définir |
| Jobs | horaires au plus, ou coupés | horaires, à heure pile |

- Créer les projets Neon : 0,25 CU, Francfort, `neon deploy --branch staging` puis `--branch main`.
- Secrets : hors du dépôt, dans le coffre local de l'équipe et les variables Coolify.
- `/health` ne touche pas la base ; `/health/db` la vérifie.
- Le lendemain d'un déploiement : `node ../bases.mjs status`.
