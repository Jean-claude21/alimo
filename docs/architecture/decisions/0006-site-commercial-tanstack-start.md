# 0006 — Le site commercial en TanStack Start

- Date : 2026-12-03 · Statut : acceptée

## Décision
`site/` (TanStack Start) porte ce qui est commercial : page d'accueil, offre et abonnement, compte,
pages légales, aide. Il ne contient **aucune fonctionnalité de l'app** et aucun dashboard.

Une image Docker par environnement : le serveur du site (port 3000, seul exposé) sert le site, l'app
Flutter web sous `/app`, et relaie `/v1`, `/mcp`, `/auth` et `/health` vers l'API (port 8790).
Un domaine, pas de CORS, cookies propriétaires.
