#!/usr/bin/env bash
# Screenshots of Sam's Morning, the interactive API docs (and the DeepSee dashboard) from the running dev stack, into docs/screenshots/.
# Needs only Docker: a pinned Playwright image with --network host. Not part of the install.
# Env: HR_WEB_PORT (52773); SHOTS, pages to take (default sam,dashboard,apidocs); HR_SU_PASSWORD, the SuperUser password, for the dashboard (skipped when unset).
#   It is passed to the container by name only (docker run -e HR_SU_PASSWORD), so it is not on any command line.
set -euo pipefail
cd "$(dirname "$0")/.."
PW=1.65.2
mkdir -p docs/screenshots
docker run --rm --network host --user "$(id -u):$(id -g)" -e HOME=/tmp \
  -e BASE="http://localhost:${HR_WEB_PORT:-52773}" -e HR_SU_PASSWORD -e SHOTS \
  -v "$PWD/scripts/screenshots.mjs:/in/screenshots.mjs:ro" -v "$PWD/docs/screenshots:/out" \
  "mcr.microsoft.com/playwright:v$PW-noble" \
  bash -c "mkdir -p /tmp/w && cd /tmp/w && npm i --silent --no-audit --no-fund playwright@$PW >/dev/null && cp /in/screenshots.mjs . && node screenshots.mjs"
