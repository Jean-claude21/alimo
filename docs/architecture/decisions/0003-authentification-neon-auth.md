# 0003 — Authentification : Neon Auth, l'app ne touche jamais la base

- Date : 2026-12-03 · Statut : acceptée

## Contexte
Neon Auth est un service d'authentification géré (Better Auth) rattaché au projet Neon : les comptes
vivent dans le schéma `neon_auth` de la base, par branche. TanStack Start est un framework web : il
n'a rien à voir avec l'authentification, il peut utiliser Neon Auth comme n'importe quel client.

## Décision
1. L'app ne se connecte **jamais** à Postgres. Elle parle à Neon Auth pour se connecter, reçoit
   une session, puis un JWT court, et appelle **notre API** avec ce JWT.
2. L'API vérifie le JWT par JWKS (clés publiques de Neon Auth), puis lit et écrit la base.
3. Méthodes : Google en un geste, code à usage unique par email en repli, Apple sur iOS si la
   règle 4.8 de l'App Store l'exige.
4. Sur le web, Neon Auth est relayé sous notre domaine (`/auth/*`) pour que le cookie de session
   soit propriétaire (pas de cookie tiers bloqué par Safari). À vérifier dans `001-socle`.
5. Le client Dart de Neon Auth est écrit dans `alimo_data` (décision 0001). Leçons connues : pas de
   plugin bearer, le JWT s'obtient par `GET /token`, la session tient dans un cookie signé rejoué en
   en-tête `Cookie` sur mobile.
6. Un compte appartient à un **foyer** ; le foyer est l'unité des données.
