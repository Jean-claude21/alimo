# Registre des traitements (spec 023)

Registre des activités de traitement d'Alimo (RGPD, article 30). À relire par la personne
responsable avant la bêta publique ; à tenir à jour à chaque nouvelle donnée ou nouveau
sous-traitant.

**Responsable du traitement** : l'éditeur d'Alimo (coordonnées à compléter avant la bêta).

| Traitement | Finalité | Données | Base légale | Où | Durée |
|---|---|---|---|---|---|
| Mémoire du foyer sur le téléphone | Suivre stock, dates, listes, repas, prix | Aliments, dates, quantités, prix payés, repas, membres locaux | Exécution du service | Téléphone | Jusqu'à suppression par la personne |
| Compte | Se connecter, retrouver son foyer | E-mail, nom facultatif, identifiant de connexion | Exécution du service | Neon Auth (projet Neon, UE pour le staging : `aws-eu-central-1`) | Jusqu'à suppression du compte |
| Foyer synchronisé | Partager et sauvegarder la mémoire du foyer | État du foyer (sans les champs des profils privés), rôle, nom affiché | Exécution du service | Neon Postgres | Jusqu'à suppression ; journal des changements 12 mois |
| Invitations | Faire entrer un membre | Code, auteur, date | Exécution du service | Neon Postgres | 30 jours après expiration |
| Profils alimentaires | Écarter les recettes dangereuses, signaler | Allergies, régimes, aversions, objectif | **Consentement explicite** (donnée de santé), daté sur le profil | Téléphone ; partagé au foyer sauf champs privés (objectif, aversions) | Jusqu'à « Effacer ces informations » |
| Lecture par IA | Lire tickets, dictées, étiquettes | Texte ou photo, le temps de la lecture | **Consentement** demandé à la première lecture, retirable | API d'Alimo → Cloudflare Workers AI (sous-traitant) | Non conservé par Alimo |
| Prix de ma zone | Montrer les prix payés dans le département ; prix classés par zone pour l'équipe | Prix, quantité, produit, magasin, date, département, identifiant du compte | **Consentement**, retirable (« Retirer tous mes prix partagés ») | Neon Postgres (`market.price_observations`) ; montré seulement à partir de 3 foyers | 24 mois après l'achat ; à la suppression du compte, détaché (identifiant aléatoire) |
| Connexion d'une IA (MCP) | Laisser l'assistant de la personne lire et mettre à jour le foyer | Nom du jeton, empreinte, droit, dates de création et d'utilisation | Exécution du service, à la demande de la personne | Neon Postgres (`household.access_tokens`) ; ce que lit l'IA dépend de son fournisseur, choisi par la personne | Jusqu'à révocation ou 1 an ; effacé 30 jours après ; supprimé avec le compte |
| Statistiques anonymes | Améliorer l'app | Compteurs par jour, sans identifiant | Intérêt légitime, désactivable | Neon Postgres (`ops.events`) | 400 jours |
| Erreurs de l'app | Corriger les pannes | Message nettoyé (adresses, jetons, numéros retirés), version, plateforme | Intérêt légitime, désactivable | Neon Postgres (`ops.errors`) | 90 jours |
| Preuve de suppression | Prouver qu'un compte a été effacé | Date, nombre de foyers, sans identifiant | Obligation légale | Neon Postgres (`household.deletions`) | Conservée |

## Sous-traitants

- **Neon** (base de données et authentification).
- **Cloudflare** (Workers AI), seulement après accord pour la lecture par IA.
- **Hébergeur de l'API** (Coolify, serveur de l'éditeur) : à préciser avant la bêta.

Sources publiques consultées sans donnée personnelle (un code-barres seulement) : Open Food
Facts, Open Prices, RappelConso.

## Durées appliquées

La purge tourne chaque jour à 4 h pile dans l'API (`scheduleRetention`, `api/src/ops.ts`) et
peut se lancer à la main : `POST /v1/ops/retention` avec le jeton d'exploitation. Les durées
sont dans `RETENTION`.

## Droits des personnes

Export et suppression dans l'app (Mon compte), tout ou rien. Retrait des consentements dans
Profil › Confidentialité et sur chaque profil alimentaire.
