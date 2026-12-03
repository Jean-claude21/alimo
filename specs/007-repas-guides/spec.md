# 007 · Repas guidés : trois façons de choisir

**Statut** : trois modes faits (J2) · recettes personnelles et cuisines du monde élargies à venir

La note de cadrage demande trois entrées, pas une liste unique :

| Mode | Question | Règle |
|---|---|---|
| **Avec ce que j'ai** | « Qu'est-ce que je peux faire tout de suite ? » | Aucun ingrédient obligatoire à acheter ; les recettes qui utilisent des aliments à finir passent d'abord. |
| **Quelques achats** | « Qu'est-ce que je ferais de mieux en achetant un peu ? » | Un à trois manquants, et la cuisine fournit plus d'ingrédients qu'il n'en manque. Les manquants sont écrits sur la carte et s'ajoutent aux courses depuis la fiche. |
| **Découvrir** | « Qu'est-ce qui changerait ? » | Toutes les recettes ; jamais cuisinées ou pas depuis 14 jours d'abord, puis les styles (repères) peu mangés ces deux dernières semaines. Sans culpabiliser : rien n'est caché. |

Dans les trois modes, une recette qui contient un allergène déclaré d'un membre passe en dernier
et porte l'avertissement (spec 017).

## Histoires

- **US1** · Depuis Repas, j'ouvre l'un des trois modes ; je change de mode d'un appui en haut
  de la liste.
- **US2** · Je filtre par repère (rapide, végétarien, monde, anti-gaspi, batch…).
- **US3** · Sur la fiche, je vois **ce qu'il restera** de chaque aliment entamé : la quantité
  quand l'unité est la même, sinon « Entamé · tu diras ce qu'il reste » (on ne devine pas).
- **US4** · La loupe trouve « Avec ce que j'ai » et « Quelques achats » par leurs mots.

## Exigences

- **FR-001** `recipesFor(mode, recettes, lots, maintenant, repas)` et `leftoversAfter` dans
  `alimo_engine` (`recipe_modes.dart`), construits sur `fit` (moteur partagé, décision 0008).
- **FR-002** Chaque recette porte des `tags` dans `recipes.json`.
- **FR-003** Le coût des achats en plus viendra avec les prix (018, 019).

## À venir

Recettes personnelles (texte, photo, voix) structurées par l'IA, privées par défaut ;
bibliothèque élargie (petit-déjeuner, cuisines ouest-africaines) ; repas répétitifs repérés.
