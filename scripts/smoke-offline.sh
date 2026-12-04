#!/usr/bin/env bash
# Opt-in check that the install works with no internet (judges may be offline): clones HEAD, builds and starts it as a
# separate compose project, disconnects the sco container from its network, then checks that the demo humidity issue
# is there and that a forced poll reports sourceStatus "unavailable" without throwing. Always tears down with `down -v`.
# Env: SMOKE_WEB_PORT (52874), SMOKE_SS_PORT (1974), SMOKE_TIMEOUT_S (600).
set -euo pipefail

NS=SC
SOURCE=$(cd "$(dirname "$0")/.." && pwd)
export HR_WEB_PORT=${SMOKE_WEB_PORT:-52874}
export HR_SUPERSERVER_PORT=${SMOKE_SS_PORT:-1974}
export HR_PROJECT=hroffline
TIMEOUT=${SMOKE_TIMEOUT_S:-600}
SCO_UI="http://localhost:$HR_WEB_PORT/csp/sys/%25CSP.Portal.Home.zen?\$NAMESPACE=$NS"

WORK=$(mktemp -d)
FAILS=0
cleanup() {
  (cd "$WORK/clone" 2>/dev/null && docker compose -p "$HR_PROJECT" down -v --remove-orphans) >/dev/null 2>&1 || true
  rm -rf "$WORK"
}
trap cleanup EXIT
check() { local what=$1; shift; if "$@" >/dev/null 2>&1; then echo "ok   - $what"; else echo "FAIL - $what"; FAILS=$((FAILS + 1)); fi; }
iris_value() {
  docker compose -p "$HR_PROJECT" exec -T sco iris session IRIS -U "$NS" 2>/dev/null <<EOS | tr -d '\r' | sed -n 's/^HR-VAL://p' | head -1
write "HR-VAL:", $1, !
halt
EOS
}

git clone -q "$SOURCE" "$WORK/clone"
cd "$WORK/clone"
echo "== build and start ($HR_PROJECT, web $HR_WEB_PORT)"
docker compose -p "$HR_PROJECT" up -d --build
READY=0
for ((i = 0; i < TIMEOUT; i += 5)); do
  [ "$(curl -s -o /dev/null -w '%{http_code}' "$SCO_UI")" = 200 ] && READY=1 && break
  sleep 5
done
if [ "$READY" != 1 ]; then
  echo "FAIL - the SCO portal did not answer 200 within ${TIMEOUT}s ($SCO_UI)"
  docker compose -p "$HR_PROJECT" ps || true
  echo "SMOKE-OFFLINE FAILED (not ready)"
  exit 1
fi

CID=$(docker compose -p "$HR_PROJECT" ps -q sco)
NET=$(docker inspect -f '{{range $k, $v := .NetworkSettings.Networks}}{{$k}} {{end}}' "$CID")
echo "== disconnecting sco from: $NET"
for n in $NET; do docker network disconnect "$n" "$CID"; done

check "no internet: the container cannot reach api.open-meteo.com" \
  bash -c "! docker exec $CID sh -c 'curl -s -m 5 -o /dev/null https://api.open-meteo.com/'"
check "offline: exactly 1 open demo humidity issue" \
  test "$(iris_value '##class(HolidayRush.Tests.Humidity).Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE source = '"'"'demo'"'"' AND status = '"'"'open'"'"'")')" = 1
iris_value '##class(HolidayRush.Humidity.PollService).PollOnce()' >/dev/null
check "offline: a forced poll sets humidity.sourceStatus to unavailable" \
  test "$(iris_value '##class(HolidayRush.Config).Get("humidity.sourceStatus")')" = unavailable

if [ "$FAILS" -ne 0 ]; then echo "SMOKE-OFFLINE FAILED ($FAILS)"; exit 1; fi
echo "SMOKE-OFFLINE OK"
