# Feature Specification: Lire l'étiquette et dire ce qu'on a utilisé

**Feature Branch**: `014-navigation-images` (avec 004 / 010)

**Created**: 2026-12-03

**Status**: Partie 1 implémentée : date et numéro de lot lus en photo, consommation dictée.

## User Story 1 - La date en photo (Priority: P1)

Dans « Ajouter un aliment » ou « Modifier le lot », « Lire la date en photo » ouvre l'appareil.
Le téléphone lit le texte (ML Kit, sans réseau) ; sur le web, l'IA de l'API le recopie
(`POST /v1/ai/label-text`, compte connecté, modèle `AI_VISION_MODEL`). Les **règles restent dans
l'app** (`alimo_capture/label.dart`) :

1. « À consommer jusqu'au » → DLC ; « de préférence avant », DDM, DLUO, « best before » → DDM.
2. « Fabriqué le », « emballé le », « conditionné le » → **jamais** une date limite : affichée
   comme ignorée.
3. Une mention seule sur sa ligne vaut pour la date de la ligne suivante.
4. « 03/2027 » → fin du mois ; « 14 DEC 2026 » ; dates impossibles écartées.
5. Une date sans mention est proposée seulement si elle est seule, et à confirmer.
6. Le numéro de lot est rempli (il sert aux rappels de produits).

La personne confirme toujours, et peut basculer DLC / DDM.

## User Story 2 - « J'ai utilisé… » (Priority: P1)

Ma cuisine › « J'ai utilisé… » (ou la loupe) : dicté ou écrit, « j'ai fini le lait, mangé deux
yaourts et jeté le pain ». Alimo retrouve les lots (celui qui doit partir en premier), montre ce
qu'il va faire (« 2 pots en moins · il en restera 2 », « Jeté · sort de ta cuisine »), et
n'applique qu'après « Enregistrer ». Un aliment introuvable ne change rien.

## Requirements

- **FR-001** `readLabel(text)` et `parseUse(text)` sont purs et testés (`alimo_capture/test`).
- **FR-002** L'IA ne fait que recopier le texte ; elle ne décide d'aucune date.
