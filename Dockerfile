# Node LTS currently provides amd64 and arm64. Keep the supported Node 22
# maintenance line for the two 32-bit ARM variants missing from current LTS.
ARG NODE_IMAGE=node:lts-alpine
ARG ARM_IMAGE=node:22-alpine
FROM --platform=$BUILDPLATFORM ${NODE_IMAGE} AS deps
WORKDIR /app
COPY package*.json ./
# Production dependencies are pure JS. Install once without target emulation.
RUN npm ci --omit=dev --omit=optional --no-audit --no-fund

FROM ${NODE_IMAGE} AS runtime-amd64
FROM ${NODE_IMAGE} AS runtime-arm64
FROM ${ARM_IMAGE} AS runtime-arm
FROM runtime-${TARGETARCH}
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

# Start the real server on each target with synthetic requests only.
RUN node server.mjs & pid=$!; trap 'kill "$pid" 2>/dev/null || true' EXIT; \
    node -e 'const probe=async()=>{for(let n=0;n<30;n++){try{const r=await fetch("http://127.0.0.1:5500/api/photos");if(r.ok && Array.isArray((await r.json()).files))return}catch{}await new Promise(done=>setTimeout(done,1000))}process.exit(1)};probe()'
CMD ["node", "server.mjs"]
