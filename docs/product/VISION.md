# Vision

Alimo aide un foyer à savoir ce qu'il a chez lui, comment le conserver, quoi cuisiner ce soir avec,
et ce qui reste après le repas.

Promesse : **« Ne plus oublier ce que l'on possède, mieux conserver ce que l'on achète, savoir
quand et comment l'utiliser, sans effort inutile. »** Accroche : « Montre ce que tu as. Trouve quoi
cuisiner. »

Boucle quotidienne : **Entrer** (capture des courses) → **Ranger** (où et comment conserver) →
**Décider** (repas faisable) → **Sortir** (repas déclaré, restes rangés en un geste) →
**Reprendre** (vérification ciblée par la confiance).

Cœur : la mémoire alimentaire du foyer (identité, présence avec confiance, statut, écriture
unique) et le **calendrier de conservation** de chaque lot. Autour : les douze univers des
planches. Détails : `docs/architecture/` (référentiel produit complet : privé, hors dépôt).

## Pour qui, d'abord

Étudiants, jeunes actifs, personnes qui vivent seules. Budget serré, peu de temps, peu
d'équipement, conditionnements trop grands pour une personne. **Alimo ne suppose jamais** que
l'on sait cuisiner, ranger un frigo, lire une étiquette ou connaître une durée de conservation.
Ensuite : couples, colocations, familles (inventaire commun, préférences individuelles).
L'architecture le permet dès le départ.

## Principes d'expérience

1. **Pas de comptabilité.** Saisie par photo, code-barres, étiquette, ticket, voix ; la saisie
   manuelle reste le dernier recours. Une confirmation n'est demandée que si elle est utile.
2. **Un lot vit.** Achat, ouverture, découpe, transfert, congélation, décongélation, consommation,
   don, perte : chaque geste met à jour son calendrier. La congélation ne remet jamais l'historique
   à zéro.
3. **Deux échéances, jamais confondues.** La date imprimée (DLC : sécurité ; DDM : qualité) et le
   délai après ouverture sont suivis séparément ; la plus proche fait foi.
4. **Sans date imprimée, une estimation honnête.** Selon la nature, l'état (vert, mûr, entamé,
   tranché), le contenant et l'emplacement. Toujours affichée comme estimation, jamais comme
   garantie. Si l'info manque, Alimo demande au lieu d'inventer.
5. **Chaque information dit d'où elle vient** : emballage, base produit, toi, estimation.
6. **Apprendre au bon moment.** Un conseil lié au produit qu'on range (la viande au plus froid,
   les tomates hors du frigo), pas un cours à l'inscription.
7. **Sécurité d'abord.** Une allergie est une contrainte de sécurité, vérifiée aussi dans les
   ingrédients composés ; sans information suffisante, rien n'est garanti. Dans le doute, la
   prudence.
8. **Discret.** Peu de notifications, regroupées, hiérarchisées. Utile même après des jours sans
   ouvrir l'app ; on ne recommence jamais son inventaire après un oubli.
9. **Personnel sans stéréotype.** Longueur, ton, niveau de détail appris de chaque personne, jamais
   déduits du genre. Une action isolée n'est pas une habitude.
10. **Données minimales.** Photos prises dans l'app, jamais copiées dans la galerie ; tickets traités
    comme données personnelles ; export et suppression à tout moment.

## Ce qui fait la différence

L'association de cinq capacités : reconnaissance multimodale, suivi du cycle de vie de chaque lot,
estimation raisonnée de la conservation, anticipation des pertes, accompagnement personnel.

## Mesurer la réussite

Pas les téléchargements : le temps pour enregistrer un produit, la fiabilité de lecture des dates,
le nombre de corrections, la précision des quantités, les aliments oubliés et les pertes évitées,
les économies, l'usage réel des recettes, et le sentiment d'autonomie sans « travailler pour
l'app ». Mesure : spec 027.
