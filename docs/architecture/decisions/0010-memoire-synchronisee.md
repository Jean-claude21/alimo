# 0010 — Mémoire synchronisée : état versionné et fusion à trois

- Date : 2026-12-03 · Statut : acceptée · Specs : 002, 013

## Contexte
L'app fonctionne hors ligne et doit retrouver le foyer sur un autre téléphone ou chez un autre
membre. Food Action (Dart) reste la seule voie d'écriture ; le serveur ne réimplémente pas chaque
commande.

## Décision
1. Le serveur garde l'**état du foyer** (`household.states`) avec un **numéro de version**, et un
   **journal** des versions acceptées (`household.state_log` : auteur, date, résumé).
2. L'app envoie `PUT /v1/households/{id}/state` avec `baseVersion` et l'état. Si `baseVersion` est
   la version courante, le serveur accepte (version + 1). Sinon il répond `409` avec l'état et la
   version du serveur.
3. Sur `409`, l'app **fusionne à trois** : base (dernier état synchronisé), local, serveur. Par
   identifiant d'entité : ce que le téléphone a changé depuis la base l'emporte, le reste vient du
   serveur ; une suppression locale reste une suppression. Puis elle renvoie sur la nouvelle version.
4. Le serveur **projette** les lots dans `household.lots` à chaque version (lecture par l'API et
   MCP).
5. Une réponse perdue puis renvoyée ne duplique rien : la fusion d'un état déjà accepté est vide.

## Conséquences
- Deux membres qui changent des choses différentes ne se marchent pas dessus.
- Deux membres qui changent le **même** lot en même temps : fusion **champ par champ** (ce que
  chaque téléphone a changé l'emporte pour ce champ ; le journal du lot, `events`, se cumule). Si
  les deux changent le même champ (la quantité), le téléphone qui synchronise en dernier
  l'emporte. Le débit concurrent d'un même lot (ARCH-02) passera par des commandes serveur.
- Les journaux sans identifiant (`outcomes`) se cumulent entrée par entrée ; une entrée retirée
  d'un côté (« Annuler ») reste retirée.
- Une relève (toutes les 60 s) renvoie aussi les changements faits hors ligne.
- Taille de l'état bornée (4 Mo, `413 too_large`, affiché « Mémoire du foyer trop lourde »).
  Seules des vignettes y entrent : photos de lots (320 px) et de recettes du foyer (480 px) ;
  les médias plus lourds n'y entrent jamais.
