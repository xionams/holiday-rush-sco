#!/usr/bin/env bash
# Fresh-clone install check: clones the repo at HEAD (committed state only) into a temp dir, brings it up
# as a separate compose project on separate host ports, asserts, and always tears it down with `down -v`.
# Safe to run while the dev stack is up. Later tasks append assertions at the marked place.
# Env: SMOKE_SOURCE (default: this repo), SMOKE_WEB_PORT (52873), SMOKE_SS_PORT (1973), SMOKE_TIMEOUT_S (600).
set -euo pipefail

NS=SC
SOURCE=${SMOKE_SOURCE:-$(cd "$(dirname "$0")/.." && pwd)}
export HR_WEB_PORT=${SMOKE_WEB_PORT:-52873}
export HR_SUPERSERVER_PORT=${SMOKE_SS_PORT:-1973}
export HR_PROJECT=hrsmoke
TIMEOUT=${SMOKE_TIMEOUT_S:-600}
BASE=http://localhost:$HR_WEB_PORT

WORK=$(mktemp -d)
FAILS=0
cleanup() {
  (cd "$WORK/clone" 2>/dev/null && docker compose -p "$HR_PROJECT" down -v --remove-orphans) >/dev/null 2>&1 || true
  rm -rf "$WORK"
}
trap cleanup EXIT

check() { # check <description> <command...>
  local what=$1; shift
  if "$@" >/dev/null 2>&1; then echo "ok   - $what"; else echo "FAIL - $what"; FAILS=$((FAILS + 1)); fi
}
http_200() { [ "$(curl -s -o /dev/null -w '%{http_code}' "$1")" = 200 ]; }

echo "== clone $SOURCE"
git clone -q "$SOURCE" "$WORK/clone"
cd "$WORK/clone"

echo "== docker compose -p $HR_PROJECT up -d --build (web $HR_WEB_PORT, superserver $HR_SUPERSERVER_PORT)"
docker compose -p "$HR_PROJECT" up -d --build

echo "== waiting for SCO UI (up to ${TIMEOUT}s)"
SCO_UI="$BASE/csp/sys/%25CSP.Portal.Home.zen?\$NAMESPACE=$NS"
for ((i = 0; i < TIMEOUT; i += 5)); do
  http_200 "$SCO_UI" && break
  sleep 5
done

check "SCO Management Portal answers 200 ($SCO_UI)" http_200 "$SCO_UI"
check "%UnitTest suite passes in the fresh install" scripts/test.sh HolidayRush.Tests
# --- later tasks append assertions below this line ---

if [ "$FAILS" -ne 0 ]; then echo "SMOKE FAILED ($FAILS)"; exit 1; fi
echo "SMOKE OK"
