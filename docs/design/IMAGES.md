# Brief pour demander une image à GPT (Codex CLI)

Commande (en arrière-plan, plusieurs minutes) :
`Get-Content brief.md -Raw | codex exec --skip-git-repo-check -s workspace-write -C <dossier> -`

Toujours inclure dans le brief :
- « Image pour l'app mobile Alimo. Respecte exactement le style des planches jointes
  (docs/design/reference/planches/ALIMO_PLANCHE_01_DEMARRER.png et la planche du parcours). »
- Photos : vrais aliments ou plats du quotidien, lumière naturelle, fond blanc ou très clair,
  cadrage serré, pas de mise en scène publicitaire, format paysage 3:2 (photo d'en-tête 166 px de
  haut dans un écran de 390 px).
- Illustration : même personnage et même trait que `reference/prototype/assets/alimo-clair-personnage.png`
  (aplats, veste vert sauge, touches pêche et vert forêt #163D30), fond transparent.
- Interdits : dashboard, vue bureau, texte incrusté dans l'image, logos de marques réelles.
- Nom de fichier exact, PNG ou JPG, enregistré dans le dossier indiqué, aucun autre fichier.
