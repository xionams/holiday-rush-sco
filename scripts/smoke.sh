#!/usr/bin/env bash
# Fresh-clone install check: clones the repo at HEAD (committed state only) into a temp dir, brings it up
# as a separate compose project on separate host ports, asserts, and always tears it down with `down -v`.
# Safe to run while the dev stack is up. Later tasks append assertions at the marked place.
# --no-clone: run the same assertions against an already-running stack in the current repo (used by CI);
#   nothing is cloned or torn down. Env then: HR_WEB_PORT (52773), HR_PROJECT (unset = default project).
# Env: SMOKE_SOURCE (default: this repo), SMOKE_WEB_PORT (52873), SMOKE_SS_PORT (1973), SMOKE_TIMEOUT_S (600).
set -euo pipefail

NS=SC
NOCLONE=0
[ "${1:-}" = "--no-clone" ] && NOCLONE=1
TIMEOUT=${SMOKE_TIMEOUT_S:-600}
FAILS=0
if [ "$NOCLONE" = 1 ]; then
  cd "$(dirname "$0")/.."
  export HR_WEB_PORT=${HR_WEB_PORT:-52773}
  DC=(docker compose ${HR_PROJECT:+-p "$HR_PROJECT"})
  cleanup() { :; }
else
  SOURCE=${SMOKE_SOURCE:-$(cd "$(dirname "$0")/.." && pwd)}
  export HR_WEB_PORT=${SMOKE_WEB_PORT:-52873}
  export HR_SUPERSERVER_PORT=${SMOKE_SS_PORT:-1973}
  export HR_PROJECT=hrsmoke
  DC=(docker compose -p "$HR_PROJECT")
  WORK=$(mktemp -d)
  cleanup() {
    (cd "$WORK/clone" 2>/dev/null && "${DC[@]}" down -v --remove-orphans) >/dev/null 2>&1 || true
    rm -rf "$WORK"
  }
fi
BASE=http://localhost:$HR_WEB_PORT
trap cleanup EXIT

check() { # check <description> <command...>
  local what=$1; shift
  if "$@" >/dev/null 2>&1; then echo "ok   - $what"; else echo "FAIL - $what"; FAILS=$((FAILS + 1)); fi
}
http_200() { [ "$(curl -s -o /dev/null -w '%{http_code}' "$1")" = 200 ]; }

if [ "$NOCLONE" = 0 ]; then
  echo "== clone $SOURCE"
  git clone -q "$SOURCE" "$WORK/clone"
  cd "$WORK/clone"
  echo "== docker compose -p $HR_PROJECT up -d --build (web $HR_WEB_PORT, superserver $HR_SUPERSERVER_PORT)"
  "${DC[@]}" up -d --build
fi

echo "== waiting for SCO UI (up to ${TIMEOUT}s)"
SCO_UI="$BASE/csp/sys/%25CSP.Portal.Home.zen?\$NAMESPACE=$NS"
for ((i = 0; i < TIMEOUT; i += 5)); do
  http_200 "$SCO_UI" && break
  sleep 5
done

check "SCO Management Portal answers 200 ($SCO_UI)" http_200 "$SCO_UI"
# The unauthenticated, read-only role must be enough for the morning summary on a stack no test has touched yet.
check "cold stack, before any test: /morning answers 200 without credentials" http_200 "$BASE/api/holidayrush/v1/morning"

# Fresh-install state, read before the unit suite (which writes test rows of its own).
iris_value() { # iris_value <objectscript expression>: prints the value of the expression
  "${DC[@]}" exec -T sco iris session IRIS -U "$NS" 2>/dev/null <<EOS | tr -d '\r' | sed -n 's/^HR-VAL://p' | head -1
write "HR-VAL:", $1, !
halt
EOS
}
sql_count() { # sql_count <SELECT COUNT(*) ...>: prints the count; the SQL goes into an ObjectScript string literal
  local q=${1//\"/\"\"}   # double every " (ObjectScript escaping); single quotes need nothing
  iris_value "##class(HolidayRush.Tests.Humidity).Count(\"$q\")"
}
OPEN_DEMO="SELECT COUNT(*) FROM SC_Data.Issue WHERE source = 'demo' AND status = 'open' AND impactedObjectType = 'Location'"
check "fresh install: exactly 1 open demo humidity issue (SCO Issue Management)" test "$(sql_count "$OPEN_DEMO")" = 1
check "fresh install: our own dataset data/humid-week.csv replayed (168 demo readings, 5 demo episodes, 1 open)" \
  test "$(sql_count "SELECT COUNT(*) FROM HolidayRush_Humidity.Reading WHERE Source = 'demo'") $(sql_count "SELECT COUNT(*) FROM HolidayRush_Humidity.Episode WHERE IsDemo = 1") $(sql_count "SELECT COUNT(*) FROM HolidayRush_Humidity.Episode WHERE IsDemo = 1 AND ClosedAt IS NULL")" = "168 5 1"
check "fresh install: humidity KPI HolidayRushHumidity registered once" \
  test "$(sql_count "SELECT COUNT(*) FROM SC_Core_Analytics_KPI.KpiDefinition WHERE name = 'HolidayRushHumidity'")" = 1
check "fresh install: dashboard HolidayRush/Warehouse.dashboard exists once in the BI user library" \
  test "$(sql_count "SELECT COUNT(*) FROM %DeepSee_UserLibrary.FolderItem WHERE fullName = 'HolidayRush/Warehouse.dashboard'")" = 1
check "fresh install: warehouse KPIs registered once each" \
  test "$(sql_count "SELECT COUNT(*) FROM SC_Core_Analytics_KPI.KpiDefinition WHERE name IN ('HolidayRushExpiringPct','HolidayRushLateSalesOrders','HolidayRushRevenueByProduct')")" = 3
if [ "$NOCLONE" = 0 ]; then
  # The image carries no live humidity data: the only live rows are from polls since this container started,
  # and two readings are needed to open an episode, so a container this young has no live episode or issue.
  check "fresh container: 0 live humidity episodes and 0 live (open-meteo) issues from the image build" \
    test "$(sql_count "SELECT COUNT(*) FROM HolidayRush_Humidity.Episode WHERE IsDemo = 0")/$(sql_count "SELECT COUNT(*) FROM SC_Data.Issue WHERE source = 'open-meteo'")" = 0/0
fi
check "%UnitTest suite passes in the fresh install" scripts/test.sh HolidayRush.Tests
# --- later tasks append assertions below this line ---

# --- Task 4: REST API, called without credentials (the web app is unauthenticated, read-only) ---
API=$BASE/api/holidayrush/v1
BIZ=2026-12-11
# An item that really has a lot expiring well beyond the window (the first such product in the data).
ITEM=$("${DC[@]}" exec -T sco iris session IRIS -U "$NS" 2>/dev/null <<'EOS' | tr -d '\r' | sed -n 's/^HR-ITEM://p' | head -1
set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 productId FROM SC_Data.ProductInventory WHERE quantity > 0 AND expirationDate > '2027-01-15' ORDER BY productId")
if rs.%Next() { write "HR-ITEM:", rs.%GetData(1), ! }
halt
EOS
)
echo "== API checks with item '$ITEM'"
code() { curl -s -o /dev/null -w '%{http_code}' "$@"; }
jtype() { curl -s -D - -o /dev/null "$1" | tr -d '\r' | grep -qi '^content-type: application/json'; }
HEALTH=$(curl -s "$API/health" || true)
check "health: 200" test "$(code "$API/health")" = 200
check "health: valid JSON with status ok and businessDate $BIZ" \
  test "$(echo "$HEALTH" | jq -r '[.status, .businessDate] | join(" ")' 2>/dev/null)" = "ok $BIZ"
check "next-lot $ITEM: 200" test -n "$ITEM" -a "$(code "$API/items/$ITEM/next-lot")" = 200
NEXT=$(curl -s "$API/items/$ITEM/next-lot?asOf=$BIZ" || true)
LIMIT=$(date -u -d "$BIZ + 21 days" +%F)
check "next-lot $ITEM: lot.expiry > asOf+21 ($LIMIT)" \
  test "$(echo "$NEXT" | jq -r --arg l "$LIMIT" '.lot.expiry[0:10] > $l' 2>/dev/null)" = true
check "next-lot: echoes itemId and asOf" \
  test "$(echo "$NEXT" | jq -r '[.itemId, .asOf] | join(" ")' 2>/dev/null)" = "$ITEM $BIZ"
check "next-lot NO-SUCH-ITEM: 404" test "$(code "$API/items/NO-SUCH-ITEM/next-lot")" = 404
check "next-lot NO-SUCH-ITEM: JSON error body" \
  test "$(curl -s "$API/items/NO-SUCH-ITEM/next-lot" | jq -r .error 2>/dev/null)" = "item not found"
check "next-lot no%2Fsuch: 404" test "$(code "$API/items/no%2Fsuch/next-lot")" = 404
LOWER=$(echo "$ITEM" | tr 'A-Z' 'a-z')
check "next-lot $LOWER (lowercase of a real id): 404, ids are case-sensitive" \
  test "$(code "$API/items/$LOWER/next-lot")" = 404
check "next-lot asOf=2026-13-01: 400" test "$(code "$API/items/$ITEM/next-lot?asOf=2026-13-01")" = 400
check "next-lot asOf=2026-13-01: JSON error body" \
  test "$(curl -s "$API/items/$ITEM/next-lot?asOf=2026-13-01" | jq -r .error 2>/dev/null)" = "invalid asOf, expected YYYY-MM-DD"
check "unmatched route: 404 JSON" bash -c "[ \"\$(curl -s -o /dev/null -w '%{http_code}' '$API/nope')\" = 404 ] && curl -s '$API/nope' | jq -e .error"
check "wrong method (POST health): 405 JSON" bash -c "[ \"\$(curl -s -o /dev/null -w '%{http_code}' -X POST '$API/health')\" = 405 ] && curl -s -X POST '$API/health' | jq -e .error"
check "errors are Content-Type application/json" jtype "$API/items/NO-SUCH-ITEM/next-lot"
check "no CORS header on responses" bash -c "! curl -s -D - -o /dev/null '$API/health' | grep -qi '^access-control-allow-origin'"

# --- Task 6: humidity alerts (demo episode, SCO issue, production host); the fresh-install counts are above ---
echo "== ${DC[*]} restart"
"${DC[@]}" restart
for ((i = 0; i < TIMEOUT; i += 5)); do http_200 "$SCO_UI" && break; sleep 5; done
HOST=0
for ((i = 0; i < 180; i += 5)); do
  HOST=$(iris_value '##class(HolidayRush.Tests.Humidity).Count("SELECT COUNT(*) FROM Ens.Job_Enumerate() WHERE ConfigName = '"'"'HolidayRush Humidity Poll'"'"'")')
  [ "${HOST:-0}" -ge 1 ] && break
  sleep 5
done
check "after restart: still exactly 1 open demo humidity issue" test "$(sql_count "$OPEN_DEMO")" = 1
check "after restart: the humidity poll host is running in SCO's production" test "${HOST:-0}" -ge 1

# --- Task 7: warehouse cubes, KPIs and dashboard ---
DASH_URL="$BASE/csp/$NS/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=HolidayRush/Warehouse.dashboard"
# Not logged in, the viewer answers 200 with the login page (it never gave 401 or a redirect when checked).
check "dashboard viewer URL answers 200 ($DASH_URL)" http_200 "$DASH_URL"

# --- Task 8: morning summary ---
MORNING=$(curl -s "$API/morning" || true)
check "morning: 200" test "$(code "$API/morning")" = 200
check "morning: JSON with every top-level key" \
  test "$(echo "$MORNING" | jq -r '[.businessDate, .actions, .atRisk, .atRiskTotal, .useNext, .useNextTotal, .suppliers, .lateSales, .humidity, .links] | map(. != null) | all' 2>/dev/null)" = true
check "morning: businessDate $BIZ, links.issues null, 6 suppliers sorted ascending by onTimePct" \
  test "$(echo "$MORNING" | jq -r '[.businessDate, .links.issues, (.suppliers | length), ([.suppliers[].onTimePct] == ([.suppliers[].onTimePct] | sort))] | map(tostring) | join(" ")' 2>/dev/null)" = "$BIZ null 6 true"
check "morning: the open demo humidity issue is an action" \
  test "$(echo "$MORNING" | jq -r '.actions | map(select(.isDemo == true)) | length' 2>/dev/null)" = 1
ACTION_LINK=$(echo "$MORNING" | jq -r '.actions[0].link' 2>/dev/null)
check "morning: the first action's link resolves ($ACTION_LINK)" test "$(code "$BASE$ACTION_LINK")" = 200
check "morning: atRisk has 1 to 10 lots, each 1 to 21 days from expiry" \
  test "$(echo "$MORNING" | jq -r '[(.atRisk | length) as $n | ($n >= 1 and $n <= 10), (.atRisk | all(.daysToExpiry >= 1 and .daysToExpiry <= 21))] | all' 2>/dev/null)" = true
check "morning: atRiskTotal counts every lot in the window (at least the listed ones, units >= listed units)" \
  test "$(echo "$MORNING" | jq -r '(.atRiskTotal.lots >= (.atRisk | length)) and (.atRiskTotal.units >= ([.atRisk[].quantity] | add // 0)) and (.useNextTotal >= (.useNext | length))' 2>/dev/null)" = true
check "morning: humidity has a warehouse with threshold 70" \
  test "$(echo "$MORNING" | jq -r '(.humidity.warehouses | length >= 1) and (.humidity.warehouses | all(.threshold == 70))' 2>/dev/null)" = true
check "morning: every warehouse has a trend (the Embedded Python forecast; null only with too little data)" \
  test "$(echo "$MORNING" | jq -r '.humidity.warehouses | all(has("trend") and (.trend == null or (.trend.ratePerHour | type) == "number"))' 2>/dev/null)" = true
check "morning?asOf=bad: 400" test "$(code "$API/morning?asOf=bad")" = 400
check "morning?asOf=bad: JSON error body" \
  test "$(curl -s "$API/morning?asOf=bad" | jq -r .error 2>/dev/null)" = "invalid asOf, expected YYYY-MM-DD"
check "morning?asOf=2026-12-15: 200 with businessDate 2026-12-15" \
  test "$(curl -s "$API/morning?asOf=2026-12-15" | jq -r .businessDate 2>/dev/null)" = 2026-12-15
check "issues/NO-SUCH-ISSUE: 404" test "$(code "$API/issues/NO-SUCH-ISSUE")" = 404

# --- Task 9: Sam's Morning (static web app /sam, built in the image's node stage) ---
SAM_HTML=$(curl -sL "$BASE/sam/" || true)
check "/sam/ answers 200 (after the gateway's redirect to index.html)" test "$(curl -sL -o /dev/null -w '%{http_code}' "$BASE/sam/")" = 200
check "/sam/ is the app's HTML with its root element" bash -c 'grep -q "<div id=\"root\"></div>" <<<"$1"' _ "$SAM_HTML"
SAM_JS=$(echo "$SAM_HTML" | grep -o 'src="/sam/assets/[^"]*\.js"' | head -1 | sed 's/^src="//; s/"$//')
check "/sam/ script ($SAM_JS) answers 200" test -n "$SAM_JS" -a "$(code "$BASE$SAM_JS")" = 200
SAM_CSS=$(echo "$SAM_HTML" | grep -o 'href="/sam/assets/[^"]*\.css"' | head -1 | sed 's/^href="//; s/"$//')
check "/sam/ stylesheet ($SAM_CSS) answers 200" test -n "$SAM_CSS" -a "$(code "$BASE$SAM_CSS")" = 200

# --- Community Idea DPI-I-767: interactive API docs (GET /openapi.json and /docs on the API, Swagger UI under /sam) ---
SPEC=$(curl -s "$API/openapi.json" || true)
check "openapi.json: 200, application/json" bash -c "[ \"\$(curl -s -o /dev/null -w '%{http_code}' '$API/openapi.json')\" = 200 ] && curl -s -D - -o /dev/null '$API/openapi.json' | tr -d '\r' | grep -qi '^content-type: application/json'"
check "openapi.json: parses as OpenAPI 3, servers is the API path, every route listed" \
  test "$(echo "$SPEC" | jq -r '[(.openapi | startswith("3.")), (.servers[0].url == "/api/holidayrush/v1"), ((.paths | keys | sort) == ["/docs","/health","/issues/{issueId}","/items/{itemId}/next-lot","/morning","/openapi.json"])] | all' 2>/dev/null)" = true
DOCS_HTML=$(curl -s "$API/docs" || true)
check "docs: 200 text/html with the Swagger UI root" bash -c "[ \"\$(curl -s -o /dev/null -w '%{http_code}' '$API/docs')\" = 200 ] && grep -q 'id=\"swagger-ui\"' <<<\"\$1\"" _ "$DOCS_HTML"
check "docs: no absolute URL (no CDN; works offline)" bash -c '! grep -qE "https?://" <<<"$1"' _ "$DOCS_HTML"
check "docs: Swagger UI script and stylesheet answer 200" \
  test "$(code "$BASE/sam/apidocs/swagger-ui-bundle.js") $(code "$BASE/sam/apidocs/swagger-ui.css")" = "200 200"
check "docs: POST /docs is 405" test "$(code -X POST "$API/docs")" = 405

if [ "$FAILS" -ne 0 ]; then echo "SMOKE FAILED ($FAILS)"; exit 1; fi
echo "SMOKE OK"
