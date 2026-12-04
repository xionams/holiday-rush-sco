#!/usr/bin/env bash
# Screenshots of Sam's Morning (and the DeepSee dashboard) from the running dev stack, into docs/screenshots/.
# Needs only Docker: a pinned Playwright image with --network host. Not part of the install.
# Env: HR_WEB_PORT (52773).
set -euo pipefail
cd "$(dirname "$0")/.."
PW=1.65.2
mkdir -p docs/screenshots
docker run --rm --network host --user "$(id -u):$(id -g)" -e HOME=/tmp \
  -e BASE="http://localhost:${HR_WEB_PORT:-52773}" \
  -v "$PWD/scripts/screenshots.mjs:/in/screenshots.mjs:ro" -v "$PWD/docs/screenshots:/out" \
  "mcr.microsoft.com/playwright:v$PW-noble" \
  bash -c "mkdir -p /tmp/w && cd /tmp/w && npm i --silent --no-audit --no-fund playwright@$PW >/dev/null && cp /in/screenshots.mjs . && node screenshots.mjs"
