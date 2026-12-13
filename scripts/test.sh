#!/usr/bin/env bash
# Run %UnitTest inside the dev container (namespace NS) for a test class or package.
# Usage: scripts/test.sh [HolidayRush.Tests.Smoke | HolidayRush.Tests]   (default: HolidayRush.Tests)
# Exit code 0 iff every test passed. Sources (src/) and our own dataset (data/) are copied in first, so no image rebuild is needed.
# HR_PROJECT selects a compose project other than the default one.
set -euo pipefail
cd "$(dirname "$0")/.."

NS=SC
SPEC=${1:-HolidayRush.Tests}
COMPOSE=(docker compose ${HR_PROJECT:+-p "$HR_PROJECT"})

"${COMPOSE[@]}" exec -T -u root sco sh -c 'rm -rf /opt/holidayrush/src /opt/holidayrush/data'
"${COMPOSE[@]}" cp src sco:/opt/holidayrush/src
"${COMPOSE[@]}" cp data sco:/opt/holidayrush/data
"${COMPOSE[@]}" exec -T -u root sco chown -R irisowner:irisowner /opt/holidayrush/src /opt/holidayrush/data

OUT=$(mktemp)
trap 'rm -f "$OUT"' EXIT
"${COMPOSE[@]}" exec -T sco iris session IRIS -U "$NS" >"$OUT" 2>&1 <<EOS || true
set sc = \$system.OBJ.LoadDir("/opt/holidayrush/src", "ck", .errs, 1)
if 'sc { write "LOAD FAILED: ", \$system.Status.GetErrorText(sc), ! }
if sc { do ##class(HolidayRush.Tests.Runner).Main("$SPEC") } else { write "HR-TESTS-FAILED", ! }
halt
EOS
cat "$OUT"
grep -q '^HR-TESTS-PASSED$' "$OUT"
