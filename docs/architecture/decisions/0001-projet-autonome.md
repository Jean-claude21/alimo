# 0001 — Projet autonome, rien de partagé

- Date : 2026-12-03 · Statut : acceptée

## Décision
Alimo est un dépôt, un projet Neon et un déploiement à lui. Aucun code, paquet, base, schéma ou
compte n'est partagé avec un autre projet. On reprend des **leçons** (écrites
dans les décisions), jamais du code par dépendance ou copie de dépôt.

## Conséquences
- La couche Identité (OFF, Ciqual), le client Neon Auth en Dart et le moteur sont écrits ici.
- Un changement dans un autre projet ne peut pas casser Alimo.
