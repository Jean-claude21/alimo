# 0004 — L'app passe uniquement par l'API (pas de Data API)

- Date : 2026-12-03 · Statut : acceptée

## Décision
Toute écriture est une commande de Food Action ; toute lecture passe par `/v1`. La Data API de Neon
n'est pas activée. RLS reste activé sur toutes les tables sans droit pour les rôles de la Data API.
L'API Hono (Node) tourne sur Coolify, avec FFmpeg dans l'image (captures vidéo).

## Conséquences
Une seule surface à sécuriser et à tester. Le compagnon et le serveur MCP passent par le même chemin.
