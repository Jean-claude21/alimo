// Politique Neon d'Alimo (Config-as-Code), appliquée par `neon deploy --branch <branche>`.
// Aucune valeur secrète. Deux projets : `alimo` (production, branche `main`) et
// `alimo-staging` (branche durable `staging` + branches de test jetables). Décision 0002.
// L'API et le site tournent sur Coolify ; Neon fournit Postgres, Neon Auth et le stockage objet.
import { defineConfig } from "@neon/config/v1";

/** Médias privés : captures photo/vidéo, tickets, photos de dates. URL signées seulement. */
export const MEDIA_BUCKET = "alimo-media";

export default defineConfig({
  auth: true,
  // Pas de Data API : l'app passe uniquement par l'API (décision 0004).
  buckets: {
    [MEDIA_BUCKET]: { access: "private" },
  },
  // `main` (production) et `staging` sont durables ; toute autre branche (tests) expire.
  branch: (branch) => ({
    protected: branch.name === "main",
    ...(branch.isDefault || branch.name === "staging" ? {} : { ttl: "2d" }),
  }),
});
