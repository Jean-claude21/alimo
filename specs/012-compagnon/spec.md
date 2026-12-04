# 012 · Le compagnon : demander à Alimo

**Statut** : fait pour les questions du quotidien (J2) · conversation libre par IA, voix et
avatar à venir (J4)

Le compagnon répond avec ce qu'Alimo sait déjà (stock, dates, registre de conservation, prix
payés, recettes) : il ne redemande pas ce qui est connu et n'invente rien. Les règles de
sécurité viennent du moteur.

## Histoires

- **US1 · « Est-ce encore bon ? »** · D'après l'échéance qui fait foi (006) : oui jusqu'à quand ;
  limite de sécurité dépassée (DLC, ouvert au frigo, décongelé) → « Non, ne le mange pas »,
  mis en avant ; repère de qualité dépassé (DDM, congélateur, estimation) → explication
  prudente. Sans date connue : regarder l'emballage, avec la règle DLC / DDM.
- **US2 · « Où ranger ? »** · Le conseil du registre de conservation (où, comment, une fois
  ouvert, congélation).
- **US3 · « Qu'est-ce qui doit partir ? »** · Les aliments à finir et des recettes qui les
  utilisent.
- **US4 · « Il me reste du… ? »** · Quantité et emplacement ; sinon, proposer de l'ajouter aux
  courses.
- **US5 · « Ajoute du lait »** · Propose l'article, ajouté après un appui.
- **US6 · Prix** · Le dernier prix payé, au kilo ou au litre (018).
- **US7 · « Quoi faire avec… ? »** · Des recettes avec ce qui est nommé, sinon avec le stock ;
  jamais d'allergène d'un membre.
- **US8 · Style** · Réponses courtes ou détaillées, au choix, retenu sur le téléphone.

## Exigences

- **FR-001** `intentOf`, `answer`, `CompanionAnswer` dans `alimo_data` (`companion.dart`),
  testés (`companion_test.dart`).
- **FR-002** Aucun appel réseau : le compagnon marche hors ligne.

## À venir

- Questions libres par l'IA de l'API (avec les mêmes outils et l'accord 023), voix, avatar,
  proactivité réglable, mémoire des habitudes confirmées.
