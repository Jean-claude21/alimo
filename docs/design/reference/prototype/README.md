# Alimo — Code source du prototype mobile

Extrais l’archive, puis ouvre `index.html` dans ton navigateur. L’index **Tous les écrans** te donne accès aux parcours du prototype. Garde le dossier `assets` à côté des fichiers sources.

## Structure

- `index.html` contient les écrans Aujourd’hui et Fiche produit, ainsi que l’habillage commun.
- `alimo_mobile_univers.css` et `alimo_mobile_univers.js` contiennent les vues et la navigation des univers.
- `alimo_prototype_state.js` gère les données locales de démonstration.
- `alimo_prototype_flow.js` relie l’inventaire, les repas, les courses, le budget, les dates et les alertes.
- `alimo_prototype_capture.js` gère la caméra, l’import, les repères et la validation.
- `alimo_recall_snapshot.js` contient un relevé de fiches RappelConso. Une requête en ligne permet de les actualiser dans l’application.
- `assets/` contient les ressources graphiques, les photos et la police. Les crédits figurent dans `CREDITS.md`.

## Tester

La démo vidéo et photo fonctionne avec **Essayer avec un exemple**. Pour la caméra réelle et les notifications, le navigateur doit autoriser la fonctionnalité. En cas de restriction à l’ouverture du fichier, sers le dossier depuis `localhost` :

```sh
python -m http.server 8000 --bind 127.0.0.1
```

Ouvre ensuite `http://localhost:8000`. Les données restent dans le stockage local du navigateur. Les notifications ne sont pas planifiées une fois l’aperçu fermé. Les repères de la caméra demandent une confirmation, et le rapprochement des alertes sanitaires demande toujours de vérifier le lot officiel.

Pour relancer les tests automatisés avec Node.js 22+ et Edge ou un navigateur Chromium compatible :

```sh
node tests/test-prototype.mjs
```

Sous Windows, le chemin par défaut pointe vers l’installation standard d’Edge. Définis la variable d’environnement `ALIMO_EDGE_PATH` pour choisir un autre exécutable. Les tests utilisent une caméra simulée et un profil de navigateur temporaire.
