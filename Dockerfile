# Open Design daemon — hosted image for the Creative Ops "Creative Suite" embed.
#
# Multi-stage: the builder carries the native-compile toolchain; the runtime
# stage uses the SAME base image so better-sqlite3's compiled binding is
# ABI-compatible (a Node major/ABI mismatch between build and runtime is the
# top deploy-failure risk).
ARG NODE_IMAGE=node:24-bookworm-slim

# ---- builder --------------------------------------------------------------
FROM ${NODE_IMAGE} AS builder
WORKDIR /app

# Toolchain for better-sqlite3's native build.
RUN apt-get update \
  && apt-get install -y --no-install-recommends python3 make g++ \
  && rm -rf /var/lib/apt/lists/*

# Electron (apps/desktop) is never run in this container — skip its binary.
ENV ELECTRON_SKIP_BINARY_DOWNLOAD=1
RUN corepack enable && corepack prepare pnpm@10.33.2 --activate

COPY . .
RUN pnpm install --frozen-lockfile
# Web static export (-> apps/web/out) + compiled daemon (-> apps/daemon/dist).
RUN pnpm build && pnpm --filter @open-design/daemon run build

# ---- runtime --------------------------------------------------------------
FROM ${NODE_IMAGE} AS runtime
WORKDIR /app
ENV NODE_ENV=production
# Bind all interfaces inside the container; the platform terminates TLS.
ENV OD_HOST=0.0.0.0
ENV OD_PORT=7456
# SQLite + project files + artifacts live on the mounted volume.
ENV OD_DATA_DIR=/data/.od
# NOTE: never bake OD_OPENAI_API_KEY / OD_FAL_KEY into this image — all model
# calls route through the Creative Ops metering proxy. OD_SHARED_SECRET,
# OD_FRAME_ANCESTORS and OD_PUBLIC_ORIGIN are injected per-Machine at
# provisioning time (per-agency values).

COPY --from=builder /app /app
EXPOSE 7456
CMD ["node", "apps/daemon/dist/cli.js", "--no-open"]
