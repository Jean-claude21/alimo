# Exploitation

| | Staging | Production |
|---|---|---|
| Branche git | `staging` | `main` |
| Neon (organisation Kete) | projet `alimo-staging`, branche `staging`, Francfort, 0,25 CU | projet `alimo`, branche `main` (à créer) |
| Neon Auth | activé sur la branche `staging` | à activer |
| Coolify | application `alimo-staging` (projet « Alimo ») | application `alimo` |
| Domaine | `https://alimo-staging.kete.digital` | `https://alimo.kete.digital` |
| Jobs | aucun | horaires au plus, à heure pile |

## Commandes

```
node db/scripts/alimo-db.mjs migrate     # migrations, rôle propriétaire (adresse hors dépôt)
node db/scripts/alimo-db.mjs test        # invariants SQL, puis ROLLBACK
node deploy/deploy.mjs --env staging     # image, variables, déploiement, attente de /health
node ../bases.mjs status                 # consommation Neon, le lendemain d'un déploiement
```

- Secrets : hors du dépôt (`../.secrets/`), puis variables Coolify. Jamais affichés.
- L'API se connecte avec le rôle `alimo_app` (NOBYPASSRLS, aucun DDL, connexion poolée).
- `/health` ne touche pas la base ; `/health/db` la vérifie. Aucune boucle sur la base : l'app
  interroge l'API toutes les 60 s seulement quand elle est ouverte et connectée.
- `staging` et `main` sont protégées : PR et CI verte obligatoires, jamais `--admin`.
