# Sauvegardes et restauration (spec 027)

Les données d'Alimo vivent dans Neon (un projet par environnement : `alimo-staging`, `alimo`).
Deux filets, l'un sur l'autre :

1. **L'historique de Neon** : Neon garde l'historique des écritures pendant la durée de rétention
   du projet. On peut revenir à n'importe quel instant de cette fenêtre (« restauration à un
   instant précis »). C'est le premier recours après une mauvaise manipulation.
2. **Une sauvegarde par jour** : `deploy/backup.mjs` crée une branche figée
   `sauvegarde-AAAA-MM-JJ` à partir de la branche principale et garde les 14 dernières.

```sh
node deploy/backup.mjs --env production          # sauvegarde du jour, élague au-delà de 14
node deploy/backup.mjs --env production --list   # liste
node deploy/backup.mjs --env staging --keep 7
```

À lancer une fois par jour, à l'heure pile (règle Kete : tâches au plus horaires), par exemple
via une tâche planifiée Coolify à `0 3 * * *`. Le script lit les clés dans `../.secrets`
et n'affiche aucun secret.

## Restaurer

**Une erreur récente (moins que la rétention)** : dans la console Neon, *Restore* sur la branche
principale, choisir l'instant juste avant l'erreur. Neon garde une copie de l'état remplacé.

**Revenir à une sauvegarde du jour** :

1. Dans Neon, ouvrir la branche `sauvegarde-AAAA-MM-JJ` et vérifier les données (lecture seule).
2. Sur la branche principale, *Restore* depuis cette branche.
3. Relancer `node db/scripts/alimo-db.mjs migrate` (les migrations sont rejouables) pour
   remettre le schéma à jour si la sauvegarde est antérieure à une migration.
4. Vérifier `/health`, puis l'ouverture de l'app avec un compte de test.

**Restaurer un seul foyer** : se connecter à la branche de sauvegarde avec l'adresse
propriétaire (jamais affichée), exporter les lignes du foyer, les réinsérer sur la branche
principale. L'export RGPD de l'app (spec 023) donne le même contenu côté personne.

## Essai de restauration

Une fois par mois sur le staging : créer une sauvegarde, supprimer un lot de test, restaurer,
vérifier que le lot est revenu. Noter la date de l'essai ici.

| Date | Environnement | Résultat |
|---|---|---|
| à faire | staging | |
