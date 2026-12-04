# 025 · Écosystème MCP : connecter son IA au foyer

**Statut** : fait pour le foyer (jetons personnels, outils de lecture et d'écriture) · OAuth,
webhooks et contrats partenaires à venir

La personne branche son propre assistant (Claude Code, Claude Desktop, Cursor, tout client MCP
qui accepte un en-tête) sur Alimo. L'IA lit la cuisine du foyer et, si la personne l'autorise,
la met à jour ; l'app reprend les changements à sa relève suivante (60 s au plus).

## Histoires

- **US1 · Créer un jeton** · Profil › Connecter mon IA : un nom, « Peut modifier le foyer » ou
  lecture seule. Le jeton s'affiche une seule fois, à copier ; l'adresse du serveur et des
  exemples de configuration (Claude Code, fichier `mcpServers`) sont copiables.
- **US2 · Gérer ses jetons** · La liste montre le début du jeton, son droit, sa dernière
  utilisation ; « Révoquer » le coupe aussitôt. 10 jetons au plus, valables un an.
- **US3 · L'IA connaît le foyer** · `household_summary` : membres et leurs allergies, régimes
  et aversions (sans les champs privés), équipement de cuisine, budget, ce qui presse.
- **US4 · Des propositions cohérentes** · `suggest_meals` classe recettes Alimo et recettes du
  foyer avec le stock, écarte celles qui contiennent un allergène d'un membre et celles qui
  demandent un appareil absent (016) ; `get_recipe` donne ingrédients, étapes, équipement.
- **US5 · Les dates** · `list_stock` (échéance qui fait foi, état) et `calendar` (échéances,
  rappels, repas prévus sur N jours), comme le calendrier de l'app (006).
- **US6 · Mettre à jour** · `add_to_stock`, `use_food` (mangé, jeté, donné ; valeur des pertes
  comme l'app, 019), `add_to_shopping_list`, `plan_meal`, `record_purchase` (prix des lignes,
  budget, entrée en cuisine au choix), `set_equipment`.

## Exigences

- **FR-001** Jetons `alimo_…` (32 octets aléatoires) ; la base ne garde que l'empreinte SHA-256
  (`household.access_tokens`, migration 0008). Routes `GET/POST /v1/me/tokens`,
  `DELETE /v1/me/tokens/:id` (compte Neon Auth).
- **FR-002** `/mcp` sans en-tête : outils publics (`product_by_barcode`, `food_recalls`,
  `what_to_cook`). Avec `Authorization: Bearer alimo_…` valide : outils du foyer en plus ; jeton
  inconnu, révoqué ou expiré → 401.
- **FR-003** Une écriture verrouille l'état du foyer, applique le changement, crée une nouvelle
  version, journalise `{ via: "mcp", tool }` au nom de la personne et projette les lots. Les
  téléphones fusionnent comme pour un autre membre (décision 0010).
- **FR-004** Le jeton agit avec le rôle de la personne : rôle « lecture » ou jeton en lecture
  seule → aucune écriture, message clair.
- **FR-005** RGPD : les jetons figurent dans l'export (sans empreinte) et sont supprimés avec
  le compte ; révoqués ou expirés, effacés 30 jours après.
- **FR-006** Les instructions du serveur rappellent à l'IA de lire le foyer d'abord, de dire ce
  qu'elle va modifier, et qu'aucune recette n'est garantie sans risque.

## À venir

- OAuth (connecteurs qui l'exigent, dont ceux de claude.ai), propositions à confirmer dans
  l'app, webhooks, contrats partenaires (nutrition, sport).
