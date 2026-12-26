# syntax=docker/dockerfile:1
# Janus web (Next.js standalone). Build context: repository root.
# Base images are multi-arch (linux/amd64, linux/arm64).
FROM node:24.24.0-alpine@sha256:deb5d6677935319519001805859a80efb24b45a7e9e291f574809f3b938eba6f AS base
ENV NEXT_TELEMETRY_DISABLED=1
RUN corepack enable
WORKDIR /app

FROM base AS deps
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
COPY apps/web/package.json ./apps/web/
RUN --mount=type=cache,target=/root/.local/share/pnpm/store \
    pnpm install --frozen-lockfile --filter @janus/web

FROM deps AS build
# Address of the API for the /api/* rewrite (read by next.config.ts at build time).
ARG JANUS_API_ORIGIN=http://api:8000
ENV JANUS_API_ORIGIN=$JANUS_API_ORIGIN
# Service-worker cache version (DP22): the deployed commit when given, else the build time.
ARG JANUS_COMMIT=""
ENV JANUS_BUILD_ID=$JANUS_COMMIT
COPY apps/web ./apps/web
# Scanner wasm, OCR worker and pinned OCR models into public/vendor/ (DP9; not committed).
RUN node apps/web/scripts/vendor-assets.mjs
RUN pnpm --filter @janus/web build

FROM node:24.24.0-alpine@sha256:deb5d6677935319519001805859a80efb24b45a7e9e291f574809f3b938eba6f AS runner
# Security fixes after the base image, and no package managers at run time: npm and corepack (and
# their bundled modules) are not needed to serve the standalone build (deploy C3: image scan in CI).
RUN apk upgrade --no-cache \
    && rm -rf /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/corepack \
        /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack /opt/yarn-* \
        /usr/local/bin/yarn /usr/local/bin/yarnpkg
ENV NODE_ENV=production \
    NEXT_TELEMETRY_DISABLED=1 \
    HOSTNAME=0.0.0.0 \
    PORT=3000
WORKDIR /app
COPY --from=build --chown=node:node /app/apps/web/.next/standalone ./
COPY --from=build --chown=node:node /app/apps/web/.next/static ./apps/web/.next/static
# Standalone output leaves out public/ (home images and video, fonts, service worker, scanner files).
COPY --from=build --chown=node:node /app/apps/web/public ./apps/web/public
USER node
EXPOSE 3000
CMD ["node", "apps/web/server.js"]
