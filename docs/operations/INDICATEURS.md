# Indicateurs de réussite (spec 027)

Les indicateurs du cadrage, reliés aux compteurs anonymes que l'app envoie (`ops.events`,
un total par jour et par nom, sans personne ni foyer). La personne peut couper l'envoi dans
**Profil › Confidentialité › Statistiques anonymes**.

| Indicateur (cadrage) | Calcul | Compteurs |
|---|---|---|
| Fiabilité des dates | part des aliments ajoutés avec une date lue ou saisie | `lot.with_date` / `lot.added` |
| Lecture des étiquettes | photos d'étiquette qui donnent une date | `label.date_found` / `label.read` |
| Corrections | estimations corrigées, fiches modifiées | `estimate.corrected`, `lot.edited` |
| Précision des quantités | gestes partiels plutôt que « tout fini » | `lot.used_some` / (`lot.used_some` + `lot.consommation`) |
| Oublis et pertes évités | aliments finis ou donnés face aux aliments jetés | (`lot.consommation` + `lot.don`) / `lot.perte` |
| Gestes défaits | erreurs de manipulation | `gesture.undone` |
| Usage des recettes | plats lancés en mode cuisine | `recipe.cook` |
| Trouver vite | recherches faites avec la loupe | `search.used` |
| Saisie à la voix | « J'ai utilisé… » enregistrés | `use.spoken` |
| Économies | à venir avec les achats réels et les prix (019, 018) | — |
| Autonomie ressentie | questionnaire de la bêta, hors app | — |

Le temps d'enregistrement sera mesuré pendant la bêta (observation), pas par l'app.

## Lire les chiffres

```sh
curl -H "Authorization: Bearer $ALIMO_OPS_TOKEN" https://alimo-staging.kete.digital/v1/ops/metrics
```

Le jeton est dans `.secrets/kete/<projet>.env` (`ALIMO_OPS_TOKEN`), créé par `deploy.mjs`.
La réponse donne les totaux des 30 derniers jours (`?days=` jusqu’à 90) et les erreurs regroupées par type.

## Interrupteurs

Table `ops.flags` (`name`, `enabled`). Une fonctionnalité absente est allumée. Pour couper
la lecture d'étiquette en photo sans republier l'app :

```sql
insert into ops.flags (name, enabled, note) values ('label_photo', false, 'modèle en panne')
on conflict (name) do update set enabled = excluded.enabled, note = excluded.note;
```

L'app relit les interrupteurs au démarrage (`GET /v1/config`, cache d'une minute côté API).
