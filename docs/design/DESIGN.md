# Design system d'Alimo

**Source de vérité :** les 12 planches (`reference/planches/`) et le prototype HTML
(`reference/prototype/`). Ce document les décrit. En cas de doute, ce sont la planche et le CSS
du prototype qui font foi. Le design system proposé par GPT le 2026-12-03 a été **refusé**.

## Principes
- 100 % mobile. Le web est la même app, centrée dans un cadre de 430 px (décision 0005). Jamais de
  dashboard, jamais de mise en page bureau, jamais de grille de chiffres.
- **Une action principale par écran**, en bas, dans la barre d'actions : un bouton plein vert forêt,
  au plus un bouton contour en dessous.
- Titres très gras et serrés, texte court au tutoiement : un fait, une action.
- Surfaces blanches, filets fins, aplats sauge pour l'information, pêche pour ce qui demande
  attention (date proche, alerte). Pas d'ombre portée, pas de dégradé.
- Les saisies se font dans une **feuille modale** (titre, champs, Enregistrer, Annuler).

## Couleurs (prototype `index.html`, `:root`)
| Token | Valeur | Rôle |
|---|---|---|
| `forest` | `#163D30` | Actions, onglet actif, titres d'accent |
| `ink` | `#152720` | Texte principal |
| `muted` | `#4E6258` | Texte secondaire |
| `line` | `#E4E9E3` | Filets, bordures de listes |
| `sage` | `#EDF3E8` | Aplats d'information, vignettes, notes |
| `peach` | `#FFF1E6` | Date proche, alerte (texte `#674832`) |
| `surface` | `#FFFFFF` | Fond des écrans |
| `segment` | `#F0F3ED` | Fond des sélecteurs segmentés |
| `tabPill` | `#E8F0E2` | Pastille de l'onglet actif |
| `field` | `#C8D6CA` | Bordure des champs |
| `progress` | `#448365` | Barre de budget |
| `marker` / `markerFocus` | `#D6FFBB` / `#FFB36C` | Repères de capture |

## Typographie
Manrope (SIL OFL), une seule famille.
| Style | Taille / graisse / interlettrage |
|---|---|
| Accueil (`welcome`) | 44 / 800 / −0,078 em, interligne 1,015 |
| Titre d'écran | 35 / 800 / −0,068 em (31 sous 365 px) |
| Titre de carte compagnon | 20 / 800 / −0,043 em |
| Titre de groupe | 16 / 800 / −0,034 em |
| Ligne de liste (titre / sous-titre) | 13 / 800 · 11 / 680 |
| Sous-titre d'écran | 13 / 650, `muted` |
| Bouton | 13 / 800 |
| Libellé de champ | 12 / 750 |
| Chiffre mis en avant (budget) | 36 / 800 / −0,066 em |

## Formes et mesures
- Rayons : bouton et champ 7, note 9, liste 11, carte recette 12, sélecteur 9 (segment 6),
  photo d'en-tête 16, carte compagnon 14.
- Cible tactile ≥ 44 px (boutons 44–46, lignes 56).
- Écran : marges latérales 20 px ; en-tête avec bouton retour rond à gauche, titre court centré,
  bouton historique ou scanner à droite.
- Photo d'en-tête 166 px (134 en version courte).

## Composants (planche de référence)
Bouton plein · bouton contour (1,5 px forêt) · liste de lignes (vignette 39 px, titre, sous-titre,
chevron) · ligne alerte (fond pêche) · note (sauge ou pêche) · sélecteur segmenté (Frigo / Placard /
Congélateur) · puces de mode de capture · zone média avec repères numérotés · ligne à cocher
(« Vérifier N articles ») · feuille modale de formulaire · tuile nutrition (2 × 3) · carte recette
(photo 130 px + légende) · bloc chiffre (budget) avec barre · carte compagnon avec illustration ·
barre d'onglets à 4 entrées (Aujourd'hui, Cuisine, Repas, Courses) avec pastille sur l'actif.

## Images
Photos réelles de plats et d'aliments (lumière naturelle, fond clair), illustration du personnage
(`alimo-clair-personnage.png`) et atlas d'icônes nutrition. Pour toute nouvelle image, la demander à
GPT via Codex CLI avec le brief `IMAGES.md`, qui reprend ce document.
