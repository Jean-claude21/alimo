# 018 · Mes prix : suivi, magasins, prix relevés

**Statut** : fait (J3) pour le suivi et les comparaisons ; promotions des enseignes et
alternatives de produits à venir

Alimo part des **prix réellement payés** par le foyer (009/019), puis ajoute les prix
**relevés par d'autres** (Open Prices), toujours avec leur source. Aucun prix n'est inventé ni
extrapolé.

## Histoires

- **US1 · Mes prix** · Courses › Mes prix (ou Mon budget, ou la loupe) : chaque aliment payé
  avec son dernier prix au kilo, au litre ou à la pièce, sa variation depuis le premier achat
  comparable, « Ce qui a bougé » (±5 % et plus) et « Moins cher ailleurs ».
- **US2 · Le prix d'un aliment** · Dernier prix payé, variation, prix selon le magasin (dernier
  prix connu dans chacun, le moins cher en premier) et historique des achats.
- **US3 · Relevés par d'autres** · Si un lot de cet aliment a un code-barres : les prix relevés
  en France sur douze mois par la communauté Open Prices (magasin, ville, date, promotion),
  fourchette et source. Sans code-barres, l'écran invite à scanner.
- **US4 · Où faire ces courses** · Sous la liste : ce que coûteraient les mêmes articles dans
  chaque magasin déjà fréquenté, d'après les derniers prix payés. Seuls les articles connus
  dans tous les magasins comptent, pour comparer des paniers identiques.
- **US5 · Sur la liste** · « moins cher chez X » sous un article quand un autre magasin l'a été
  d'au moins 5 % au dernier achat.

## Exigences

- **FR-001** `priceTracks`, `PriceTrack` (change, stores, cheaperElsewhere), `trackFor`,
  `compareBaskets` dans `alimo_engine` (`prices.dart`). Comparaisons seulement dans la même base
  (kg, L, pièce). Les lots chiffrés hors passage en caisse comptent, sans doublon.
- **FR-002** `GET /v1/prices/:gtin` relaie Open Prices (pas de CORS côté Open Prices, réponses
  lentes) : euros, France, douze mois, cache 12 h ; 503 `source_unavailable` si la source ne
  répond pas. Source affichée : « Open Prices (Open Food Facts), licence ODbL ».
- **FR-003** Rien n'est envoyé à Open Prices : Alimo ne fait que lire.

## À venir

- Promotions des enseignes (sources ouvertes à trouver), alternatives moins chères à
  qualité comparable, prix lus sur les tickets (010) qui alimentent le carnet.
