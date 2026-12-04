# Feature Specification: Navigation et Aujourd'hui vivant

**Feature Branch**: `014-navigation-images`

**Created**: 2026-12-03

**Status**: Implémentée (partie 1). Principe : `docs/design/NAVIGATION.md`.

## Ce qui change

1. **La loupe** en haut à gauche de chaque onglet et en champ sur Aujourd'hui : lots (« Chez
   toi »), recettes, écrans (« Aller à »), conseils de conservation et gestes, et toujours
   « Ajouter « … » aux courses ». Sans rien taper : raccourcis en photos.
2. **Aujourd'hui** suit la planche 01.3 : le plat du moment en grand (photo ronde, temps,
   Cuisiner), « Autres idées », deux tuiles photo (Ajouter, Ma cuisine), « À utiliser bientôt »
   avec la photo de chaque aliment. Une date dépassée unique ouvre directement le lot.
3. **Images** : chaque aliment a une vraie photo (produit scanné, sinon sa catégorie du registre :
   `assets/images/foods/<catégorie>.jpg`), chaque recette la photo du plat
   (`assets/images/recipes/<id>.jpg`). Photos générées d'après `docs/design/IMAGES.md`.
4. **Conseils** : une fiche par catégorie (« Bien conserver : pain »), atteignable par la loupe.
5. **Corpus de recettes** : 36 recettes du quotidien (rapides, petit budget, anti-gaspi, monde,
   four, desserts), avec étiquettes.

## Partie 2 · Moments et retour (fait)

6. **Le repas prévu d'abord** : si Ma semaine (008) prévoit un repas pour ce créneau (midi avant
   15 h, soir ensuite), il prend la place du plat du moment, avec « Prévu ce soir dans ta
   semaine ».
7. **Retour après absence** : après trois jours ou plus sans ouvrir l'app, « Content de te
   revoir » dit depuis combien de jours, combien de dates sont à vérifier, et mène à la cuisine
   pour faire le point.
8. **Autonomie (019)** : « De quoi faire N repas sans courses », pour le nombre de personnes du
   foyer, d'après les recettes d'Alimo et le stock qui s'épuise repas après repas (une recette
   deux fois au plus, sans allergène d'un membre) ; mène aux recettes « Avec ce que j'ai ».
