# 021 · Conseils et gestes (Academy)

**Statut** : capsules et conseil au bon moment faits (J2) · parcours débutant et versions des
règles à venir

## Histoires

- **US1** · Dans Repas › Conseils et gestes, je trouve les capsules « Conserver sans risque »
  (DLC/DDM, congeler, décongeler, restes, frigo, chaîne du froid, viande crue, pain) et les gestes
  de cuisine.
- **US2 · Au bon moment** · Sur Aujourd'hui, « Le conseil du moment » propose la capsule qui
  répond à ce qui se passe dans la cuisine, sécurité d'abord : aliment décongelé, restes, viande
  crue, congélation, aliments à finir, aliment ouvert, grosses courses, pain. Une capsule lue
  laisse la place à la suivante.
- **US3** · Sur la fiche d'un aliment, « Bon à savoir » montre les capsules qui le concernent.
- **US4** · La loupe trouve les conseils par leurs mots (congeler, restes, DLC, hygiène…).

## Exigences

- **FR-001** Les capsules vivent dans `techniques.json` avec `kind: "conseil"`, `summary` et
  `when` (moments). `adviceFor` et `momentsOf` sont dans `alimo_engine` (`advice.dart`).
- **FR-002** Les restes se rangent au frigo ou au congélateur, jamais au placard (cohérent avec
  la capsule « Garder les restes »).
- **FR-003** Les textes de sécurité sont à relire par un référent avant la bêta.
