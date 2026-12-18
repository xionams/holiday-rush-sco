# Stage 1: fetch the CrunchCo dataset from the contest template, pinned to a commit.
FROM alpine:3.20 AS dataset
ARG TEMPLATE_REPO=https://github.com/isc-chlangle/sc-developer-contest-setup
ARG TEMPLATE_COMMIT=90f15b90705043aab2cd79092db925acc3604a62
RUN apk add --no-cache git \
 && git init -q /tpl && cd /tpl \
 && git fetch -q --depth 1 "$TEMPLATE_REPO" "$TEMPLATE_COMMIT" \
 && git checkout -q FETCH_HEAD

# Stage 2: build Sam's Morning (React + Vite) and run its tests. Judges need no Node: only dist leaves this stage.
FROM node:24.23.0-alpine AS web
WORKDIR /web
# swagger-ui-dist depends on Scarf's install-time analytics; turned off (also in package.json's scarfSettings).
ENV SCARF_ANALYTICS=false
COPY web/package.json web/package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY web/ ./
# The API reference: web/scripts/apidocs.mjs turns it into dist/apidocs/openapi.json, next to Swagger UI's files.
COPY docs/openapi.yaml /docs/openapi.yaml
RUN npm test && npm run build

# Stage 3: SCO Community Edition + our code + dataset, installed at build time.
FROM containers.intersystems.com/intersystems/supplychainorchestrator-community:2026.1-1.7.3
USER root
COPY --from=dataset --chown=irisowner:irisowner /tpl/dataset /opt/holidayrush/dataset
COPY --chown=irisowner:irisowner src /opt/holidayrush/src
# Our own dataset (data/humid-week.csv), replayed at install as the demo humidity stream.
COPY --chown=irisowner:irisowner data /opt/holidayrush/data
COPY --chown=irisowner:irisowner iris.script /opt/holidayrush/iris.script
USER irisowner
RUN iris start IRIS \
 && iris session IRIS -U SC < /opt/holidayrush/iris.script | tee /tmp/install.log \
 && grep -q '^INSTALL-OK$' /tmp/install.log \
 && iris stop IRIS quietly \
 && rm /tmp/install.log
# After the install so a UI-only change does not rerun it. Setup.SetupWeb() serves this directory as /sam.
COPY --from=web --chown=irisowner:irisowner /web/dist /opt/holidayrush/web
