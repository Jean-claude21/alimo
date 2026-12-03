# Alimo (staging et production) : l'app Flutter compilée pour le web, servie par l'API Node.
# Une seule image, un seul port (8790). Construit par Coolify depuis la racine du dépôt.

# 1. App Flutter web (version lue dans .fvmrc, figée ici pour le cache Docker).
FROM debian:bookworm-slim AS web
ARG FLUTTER_VERSION=3.47.5
RUN apt-get update && apt-get install -y --no-install-recommends git curl unzip xz-utils ca-certificates \
  && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 -b ${FLUTTER_VERSION} https://github.com/flutter/flutter /opt/flutter
ENV PATH="/opt/flutter/bin:${PATH}" FLUTTER_SUPPRESS_ANALYTICS=true CI=true
RUN flutter config --no-analytics --enable-web && flutter precache --web
WORKDIR /src
COPY pubspec.yaml pubspec.lock ./
COPY packages ./packages
COPY apps/alimo ./apps/alimo
RUN flutter pub get
RUN cd apps/alimo && flutter build web --release --no-web-resources-cdn

# 2. API (Hono, bundle esbuild).
FROM node:22-slim AS api
WORKDIR /api
COPY api/package.json api/package-lock.json ./
RUN npm ci
COPY api/tsconfig.json ./
COPY api/src ./src
RUN npm run build && npm prune --omit=dev

# 3. Image finale.
FROM node:22-slim
RUN apt-get update && apt-get install -y --no-install-recommends wget && rm -rf /var/lib/apt/lists/*
ENV NODE_ENV=production PORT=8790 \
    ALIMO_WEB_DIR=/app/web ALIMO_CONTENT_DIR=/app/content
WORKDIR /app/api
COPY --from=api /api/node_modules ./node_modules
COPY --from=api /api/dist ./dist
COPY --from=api /api/package.json ./
COPY --from=web /src/apps/alimo/build/web /app/web
COPY apps/alimo/assets/content /app/content
USER node
EXPOSE 8790
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s CMD wget -qO- http://127.0.0.1:8790/health || exit 1
CMD ["node", "dist/index.js"]
