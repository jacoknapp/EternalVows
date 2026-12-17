ARG NODE_IMAGE=node:lts-alpine
ARG ARM_IMAGE=node:22-alpine
ARG NODE_ARM64_IMAGE=${NODE_IMAGE}
ARG NODE_ARM_V6_IMAGE=${ARM_IMAGE}
ARG NODE_ARM_V7_IMAGE=${ARM_IMAGE}
FROM --platform=$BUILDPLATFORM ${NODE_IMAGE} AS deps
WORKDIR /app
COPY package*.json ./
# Production dependencies are pure JS. Install once without target emulation.
RUN npm ci --omit=dev --omit=optional --no-audit --no-fund

FROM ${NODE_IMAGE} AS runtime-amd64
FROM ${NODE_ARM64_IMAGE} AS runtime-arm64
FROM runtime-arm64 AS runtime-arm64v8
FROM ${NODE_ARM_V6_IMAGE} AS runtime-armv6
FROM ${NODE_ARM_V7_IMAGE} AS runtime-armv7
FROM runtime-${TARGETARCH}${TARGETVARIANT}
RUN apk upgrade --no-cache
WORKDIR /app
ENV NODE_ENV=production
COPY --from=deps /app/node_modules ./node_modules
COPY package*.json ./
# Copy application files
COPY server.mjs ./
COPY index.html ./
COPY config ./config
COPY favicon ./favicon

ENV PORT=5500
EXPOSE 5500

# Ensure all files are readable/executable by arbitrary users (compose may set user)
RUN chmod -R a+rX /app

# Test the runtime binary and routes in each target before publishing.
RUN --mount=type=bind,source=scripts/smoke-test.mjs,target=/app/smoke-test.mjs \
    test "$(node --version)" = "v${NODE_VERSION}" && node smoke-test.mjs
CMD ["node", "server.mjs"]
