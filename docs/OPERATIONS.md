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

## IA (facultative)

L'API parle à un fournisseur compatible OpenAI. Sans clé, `/v1/ai/*` répond 503 et l'app garde
ses règles locales. Dans `../.secrets/.admin.env` :

- `ALIMO_AI_API_KEY` : la clé (par défaut Cloudflare Workers AI, avec `CLOUDFLARE_ACCOUNT_ID`) ;
- `ALIMO_AI_BASE_URL`, `ALIMO_AI_MODEL` : pour un autre fournisseur (Mistral, Groq, OpenRouter).

Puis `node deploy/deploy.mjs --env staging`. L'IA propose, la personne confirme ; seul le texte à
lire est envoyé, jamais le foyer.
