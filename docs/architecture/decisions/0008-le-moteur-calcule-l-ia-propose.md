# 0008 — Le moteur calcule, l'IA propose

- Date : 2026-12-03 · Statut : acceptée

## Décision
Les règles alimentaires (dates DLC/DDM, après ouverture, congélation, restes, confiance,
faisabilité des recettes, manquants) vivent dans un moteur écrit deux fois : Dart (`alimo_engine`,
dans l'app, hors ligne) et TypeScript (`api/src/engine`, qui fait foi). Les deux passent les mêmes cas
JSON (`engine-spec/cases`). L'IA (gpt-5.5, côté serveur) identifie et propose ; elle n'écrit jamais.
