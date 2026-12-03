# deploy

Une image Docker par environnement (`deploy/Dockerfile`) : l'app Flutter compilée pour le web,
servie par l'API Node (Hono) sur le port 8790. `/health` ne touche pas la base ; `/health/db` oui.

```
node deploy/deploy.mjs --env staging                # branche staging → alimo-staging.kete.digital
node deploy/deploy.mjs --env staging --branch 001-x # tester une branche de spec en staging
node deploy/deploy.mjs --env production             # branche main
```

Le script lit les secrets hors du dépôt (`../.secrets/.admin.env`, `../.secrets/kete/<projet>.env`),
sans jamais les afficher. Il autorise le domaine dans Neon Auth, règle l'application Coolify
(domaine, variables `DATABASE_URL`, `NEON_AUTH_URL`, `NEON_AUTH_JWKS_URL`, `PUBLIC_URL`, `ALIMO_ENV`)
puis déploie et attend `/health`.

Les migrations se jouent à part, avec le rôle propriétaire : `node db/scripts/alimo-db.mjs migrate`.
