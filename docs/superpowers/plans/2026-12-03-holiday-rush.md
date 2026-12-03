# Holiday Rush Supply Chain — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A contest entry on InterSystems SCO that solves the four CrunchCo tasks natively and adds a "Sam's Morning" screen, installable by a judge with one command.

**Architecture:** One IRIS container built FROM the SCO Community Edition image. ObjectScript package `HolidayRush.*` holds pure, unit-tested business rules; thin layers on top expose them as IRIS BI cubes/KPIs, a REST API, an interoperability production and a React page served by IRIS. All SCO table/class names are isolated in one data-access class so the rest of the code never depends on the dataset's naming.

**Tech Stack:** InterSystems SCO CE 2026.1-1.7.3 (IRIS, ObjectScript, IRIS BI/DeepSee, Interoperability, %CSP.REST, %UnitTest), Open-Meteo HTTP API, React 18 + Vite + TypeScript + Vitest, Docker Compose, GitHub Actions, IPM.

**Spec:** `docs/superpowers/specs/2026-12-03-holiday-rush-design.md` — read it first; this plan argues from it.

## Global Constraints

- Platform image: SCO Community Edition **2026.1-1.7.3**; start from the organizers' template `sc-developer-contest-setup` (Open Exchange / GitHub).
- Dataset is fetched at setup from the organizers' artifacts — **never commit the dataset**.
- Install for a judge: `git clone …` then `docker compose up -d`. No API keys, no accounts, no Node or other tools on the host.
- Business date default: **2026-12-11** (`$ZDH("2026-12-11",3)`), overridable by setting and by `asOf=YYYY-MM-DD`.
- Expiry window: **21 days**; a lot with expiry ≤ asOf+21 is "within 3 weeks"; expiry ≤ asOf is "expired".
- Supplier status thresholds: green ≥ 90%, amber 75–90%, red < 75%.
- Humidity: threshold **70%** RH, hysteresis **5** points (close below 65%), source Open-Meteo (no key), humidity runs on **real time**, not the business date.
- Code package `HolidayRush`; REST base path `/api/holidayrush/v1`; UI path `/sam/`.
- README and all code/comments in English.
- Final code freeze: **Sun 2026-12-20, Israel evening** (contest deadline 23:59 ET); publish an Open Exchange release **and** git tag `contest-final`.
- Before 2026-12-07: only Task 0 (environment) and throwaway spikes. Real repo work starts with Task 1 on Dec 7. (Check the contest terms; relax if pre-contest code is allowed.)
- Every setup step is idempotent: `docker compose down && docker compose up -d` twice in a row must not duplicate data, issues or the demo episode.

## Review Focus

1. **Item ids a judge types by hand** (unknown id, URL-encoded characters, different case) → 404 with a JSON error, never a 500. Test in Task 4.
2. **No internet in the judge's container** (Open-Meteo unreachable, SSL error) → setup completes, demo episode still seeded, UI shows "source unavailable". Test in Task 6.
3. **Container restart** → no duplicate demo episode, no second open humidity issue for the same episode. Test in Task 6.
4. **Lots with no expiry date or zero/negative quantity** (non-perishables, adjustments) → never returned, counted in `excluded`. Test in Task 3.
5. **Invalid or missing business-date setting** → falls back to 2026-12-11; invalid `asOf` → 400. Tests in Tasks 2 and 4.

---

## File Map

```
docker-compose.yml, Dockerfile, iris.script        (from template, extended)
module.xml                                          IPM package
scripts/test.sh                                     runs %UnitTest inside the container
scripts/smoke.sh                                    fresh-clone gate + curl assertions
src/cls/HolidayRush/Config.cls                      settings + business date
src/cls/HolidayRush/Data/Access.cls                 ONLY place that names SCO tables/classes
src/cls/HolidayRush/Lots/Rule.cls                   pure FEFO+21d rule
src/cls/HolidayRush/Lots/Service.cls                rule + data access
src/cls/HolidayRush/Timeliness.cls                  pure on-time/late classifier (POs and sales orders)
src/cls/HolidayRush/Facts/*.cls                     persistent fact tables + Builder
src/cls/HolidayRush/BI/*.cls                        cubes, KPIs
src/cls/HolidayRush/Humidity/*.cls                  OpenMeteo client, Reading, Episode, Rule, PollService, Demo
src/cls/HolidayRush/Issues.cls                      wraps SCO issue management
src/cls/HolidayRush/Production.cls                  interoperability production
src/cls/HolidayRush/API/v1.cls                      %CSP.REST dispatch
src/cls/HolidayRush/API/Morning.cls                 summary payload builder
src/cls/HolidayRush/Setup.cls                       idempotent post-load setup
src/dfi/HolidayRush-Warehouse.dashboard.DFI         dashboard
src/cls/HolidayRush/Tests/*.cls                     %UnitTest cases
web/                                                React app (Vite)
docs/data-model.md                                  recon results
.github/workflows/ci.yml
README.md
```

---

### Task 0: Machine readiness (Omarchy, tonight)

**Files:** none in repo.

- [ ] **Step 1: Verify Docker works without sudo**
Run: `docker run --rm hello-world` → Expected: "Hello from Docker!"
- [ ] **Step 2: Verify sleep is disabled**
Run: `systemctl status sleep.target suspend.target | grep -i masked` → Expected: both masked. If not: `sudo systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target`.
- [ ] **Step 3: Verify GitHub CLI login**
Run: `gh auth status` → Expected: logged in. If not: `sudo pacman -S --needed github-cli && gh auth login` (the user completes the browser step).
- [ ] **Step 4: Check free disk and RAM**
Run: `df -h ~ && free -g` → Expected: ≥ 30 GB free disk, ≥ 8 GB RAM. Report to the user if lower.
- [ ] **Step 5: Place spec and plan**
Create `~/holiday-rush/docs/superpowers/{specs,plans}` and move the two downloaded files there from `~/Downloads`. `git init` in `~/holiday-rush` and commit them: `docs: add design and plan`.

---

### Task 1: Repo from template, one-command install, test harness (Dec 7)

**Files:**
- Create from template: `docker-compose.yml`, `Dockerfile`, `iris.script`
- Create: `scripts/test.sh`, `scripts/smoke.sh`, `src/cls/HolidayRush/Tests/Smoke.cls`, `src/cls/HolidayRush/Setup.cls`

**Interfaces:**
- Produces: `scripts/test.sh [TestClassOrPackage]` → exit 0 iff all %UnitTest asserts pass. `scripts/smoke.sh` → exit 0 iff fresh-clone install works and every curl assertion passes (later tasks append assertions). `##class(HolidayRush.Setup).Run() As %Status` — idempotent, called at the end of container setup; later tasks add one call each.
- Namespace: whatever the template uses; record it as `NS` in `scripts/*.sh` and in `docs/data-model.md`.

- [ ] **Step 1:** Copy the organizers' template into the repo root (keep their license/attribution), keeping the existing `docs/`. Create a public GitHub repo `holiday-rush-sco` with `gh repo create --public --source . --push`.
- [ ] **Step 2:** `docker compose up -d --build` → Expected: container healthy; dataset loaded per template docs; SCO UI reachable at the template's URL.
- [ ] **Step 3: Write failing smoke test** `HolidayRush.Tests.Smoke:TestSetupRuns` — `$$$AssertStatusOK(##class(HolidayRush.Setup).Run())`, then run twice and assert OK again.
- [ ] **Step 4:** Run `scripts/test.sh HolidayRush.Tests.Smoke` → Expected: FAIL (class missing). Implement `Setup.Run()` as an empty idempotent shell; wire it into `iris.script`. Re-run → PASS.
- [ ] **Step 5:** `scripts/smoke.sh`: clones the repo into a temp dir, `docker compose -p hrsmoke up -d --build`, waits for health, asserts the SCO UI URL returns 200, tears down with `down -v`. Run it → Expected: exit 0.
- [ ] **Step 6: Commit** `chore: bootstrap from contest template with test and smoke harness`.

---

### Task 2: Data-model recon, data access layer, business date

**Files:**
- Create: `docs/data-model.md`, `src/cls/HolidayRush/Config.cls`, `src/cls/HolidayRush/Data/Access.cls`, `src/cls/HolidayRush/Tests/Config.cls`, `src/cls/HolidayRush/Tests/Access.cls`

**Interfaces:**
- Produces (Config): `ClassMethod BusinessDate() As %Date`; `ClassMethod SetBusinessDate(pDate As %String) As %Status` (ODBC `YYYY-MM-DD`); `ClassMethod ParseAsOf(pValue As %String, Output pDate As %Date) As %Boolean` (empty → BusinessDate(), invalid → 0); `ClassMethod Get(pKey As %String, pDefault As %String = "") As %String`; `ClassMethod Set(pKey As %String, pValue As %String) As %Status`. Storage: `^HolidayRush.Config(key)`.
- Produces (Access) — every method returns `%DynamicArray` of `%DynamicObject` with the exact keys listed:
  - `LotsForItem(pItemId As %String)` → `{lotId, itemId, locationId, quantity, expiry}` (`expiry` ODBC date or `""`)
  - `ItemExists(pItemId As %String) As %Boolean`
  - `AllLots()` → same keys as `LotsForItem`, plus `unitValue` (`""` if unknown)
  - `PurchaseOrderLines()` → `{poId, lineId, supplierId, supplierName, itemId, orderedQty, receivedQty, expectedDate, lastReceiptDate}`
  - `SalesOrderLines()` → `{soId, lineId, customerId, itemId, productName, qty, amount, promisedDate, shippedDate}`
  - `Warehouses()` → `{warehouseId, name, latitude, longitude}` (lat/lon `""` if absent)
- `docs/data-model.md` must record: namespace; SCO class/table for each list above and the join used; how SCO **Issue Management** raises/closes an issue (class or REST endpoint, required fields); how SCO **Business KPI** is defined and registered; where the dataset's warehouse coordinates live (or that they don't).

- [ ] **Step 1:** Inspect SCO schema (SQL catalog, SCO docs, template examples). Write `docs/data-model.md` with the items above. Commit `docs: record SCO data model`.
- [ ] **Step 2: Failing tests** `Tests.Config`: `TestDefaultBusinessDate` — with setting killed, `BusinessDate() = $ZDH("2026-12-11",3)`; `TestOverride` — after `SetBusinessDate("2026-12-15")`, equals `$ZDH("2026-12-15",3)`; `TestInvalidSettingFallsBack` — `Set("businessDate","garbage")` → default; `TestParseAsOf` — `""`→1 & BusinessDate, `"2026-12-20"`→1, `"20/12/2026"`→0, `"2026-02-30"`→0.
- [ ] **Step 3:** Implement `Config`. Run `scripts/test.sh HolidayRush.Tests.Config` → PASS.
- [ ] **Step 4: Failing tests** `Tests.Access`: each list method returns ≥1 row on the loaded dataset and every row has exactly the documented keys; `ItemExists` true for an id taken from `AllLots()`, false for `"NO-SUCH-ITEM"`.
- [ ] **Step 5:** Implement `Access` with embedded SQL / `%SQL.Statement` against the names in `docs/data-model.md`. Run tests → PASS.
- [ ] **Step 6: Commit** `feat: config, business date and SCO data access layer`.

---

### Task 3: Next-expiring lot rule (spec 8.3)

**Files:**
- Create: `src/cls/HolidayRush/Lots/Rule.cls`, `src/cls/HolidayRush/Lots/Service.cls`, `src/cls/HolidayRush/Tests/LotRule.cls`

**Interfaces:**
- Consumes: `Access.LotsForItem`, `Access.ItemExists`.
- Produces: `##class(HolidayRush.Lots.Rule).Pick(pLots As %DynamicArray, pAsOf As %Date) As %DynamicObject` → `{"lot": <lot object + daysToExpiry> | null, "excluded": {"expired":n, "within3Weeks":n, "noStock":n, "noExpiry":n}}`. Also `ClassMethod AtRisk(pLots As %DynamicArray, pAsOf As %Date) As %DynamicArray` → lots with stock and asOf < expiry ≤ asOf+21, sorted by expiry. `##class(HolidayRush.Lots.Service).NextLot(pItemId As %String, pAsOf As %Date, Output pFound As %Boolean) As %DynamicObject` (pFound=0 when item unknown).

Rule order (spec): stock>0 → drop expiry≤asOf → drop expiry≤asOf+21 → earliest expiry; tie: larger quantity, then lotId ascending. A lot failing several checks is counted once, under the first failing check in the order noStock, noExpiry, expired, within3Weeks.

- [ ] **Step 1: Failing tests** in `Tests.LotRule`, asOf = 2026-12-11 (`+$H` form):
  - `TestPicksEarliestEligible`: lots A exp 2027-01-10 qty 5, B exp 2027-01-05 qty 5 → B, `daysToExpiry`=25.
  - `TestDay21Excluded`: exp 2027-01-01 (asOf+21) → lot null, within3Weeks=1.
  - `TestDay22Included`: exp 2027-01-02 → returned.
  - `TestExpiredToday`: exp 2026-12-11 → expired=1.
  - `TestZeroAndNegativeQty`: qty 0 and qty −3 → noStock=2.
  - `TestNoExpiry`: expiry "" → noExpiry=1, lot null.
  - `TestTieBreak`: same expiry, qty 3 vs 9 → qty 9; same expiry and qty → lower lotId.
  - `TestAtRisk`: returns only asOf<expiry≤asOf+21 with stock, sorted.
  - `TestServiceUnknownItem`: `NextLot("NO-SUCH-ITEM",…,.found)` → found=0.
- [ ] **Step 2:** Run → FAIL. Implement `Rule` and `Service`. Run → PASS.
- [ ] **Step 3: Commit** `feat: next-expiring lot rule (FEFO, 21-day window)`.

---

### Task 4: REST API — next-lot endpoint

**Files:**
- Create: `src/cls/HolidayRush/API/v1.cls`, `docs/openapi.yaml`; Modify: `Setup.cls` (create web app `/api/holidayrush/v1`, idempotent), `scripts/smoke.sh`

**Interfaces:**
- Consumes: `Lots.Service.NextLot`, `Config.ParseAsOf`.
- Produces: `GET /api/holidayrush/v1/items/:itemId/next-lot?asOf=` → 200 `{"itemId","asOf","lot":{lotId,itemId,locationId,quantity,expiry,daysToExpiry}|null,"excluded":{…},"reason":<string, only when lot null>}`; 404 `{"error":"item not found","itemId"}`; 400 `{"error":"invalid asOf, expected YYYY-MM-DD"}`. `GET /api/holidayrush/v1/health` → `{"status":"ok","businessDate":"2026-12-11"}`. Errors are always JSON; unexpected errors → 500 JSON without stack traces. CORS off (same origin).

- [ ] **Step 1: Failing smoke assertions** appended to `scripts/smoke.sh`: health 200 with `businessDate` 2026-12-11; next-lot for a real item id (taken from SQL in the script) → 200 and `.lot.expiry > asOf+21`; `NO-SUCH-ITEM` → 404; `no%2Fsuch` → 404; `asOf=2026-13-01` → 400.
- [ ] **Step 2:** Run smoke → FAIL. Implement `API.v1` + web app in `Setup`. Run → PASS.
- [ ] **Step 3:** Write `docs/openapi.yaml` for both endpoints (it becomes the README's API reference).
- [ ] **Step 4: Commit** `feat: REST API for next-expiring lot`.

---

### Task 5: Timeliness classifier, facts and supplier on-time cube + KPI (spec 8.2)

**Files:**
- Create: `src/cls/HolidayRush/Timeliness.cls`, `src/cls/HolidayRush/Facts/POLine.cls`, `src/cls/HolidayRush/Facts/Builder.cls`, `src/cls/HolidayRush/BI/SupplierCube.cls`, `src/cls/HolidayRush/BI/SupplierOnTimeKPI.cls`, `src/cls/HolidayRush/Tests/Timeliness.cls`, `src/cls/HolidayRush/Tests/Facts.cls`; Modify: `Setup.cls`

**Interfaces:**
- Produces: `##class(HolidayRush.Timeliness).Classify(pQty As %Numeric, pDoneQty As %Numeric, pDueDate As %Date, pDoneDate As %Date, pAsOf As %Date) As %String` → one of `"onTime"`, `"late"` (completed after due), `"openLate"` (not complete, asOf > due), `"open"` (not complete, not yet due). Complete ⇔ doneQty ≥ qty. Due day itself counts as on time. Also `DaysLate(...) As %Integer` (0 unless late/openLate; openLate counts to asOf).
- `Facts.POLine` persistent (one row per PO line): `PoId, LineId, SupplierId, SupplierName, ItemId, ExpectedDate As %Date, Status, DaysLate, IsOnTime As %Boolean, IsCounted As %Boolean` (counted = status ≠ "open").
- `Facts.Builder.BuildPOLines(pAsOf As %Date) As %Status` — truncates and rebuilds (idempotent).
- Cube `SupplierDelivery` on `Facts.POLine`: measures LinesCounted (sum IsCounted), LinesOnTime, OnTimePct (calculated), AvgDaysLate; dimensions Supplier, Item, ExpectedWeek.
- KPI registered through the SCO Business KPI mechanism recorded in `docs/data-model.md`, value = OnTimePct per supplier, thresholds from Global Constraints.

- [ ] **Step 1: Failing tests** `Tests.Timeliness` (asOf 2026-12-11): complete on due date → onTime; complete one day after → late, DaysLate 1; partial and asOf after due → openLate; partial, due 2026-12-20 → open; doneQty > qty counts complete.
- [ ] **Step 2:** Run → FAIL; implement; → PASS.
- [ ] **Step 3: Failing tests** `Tests.Facts`: after `BuildPOLines`, row count = `Access.PurchaseOrderLines().%Size()`; building twice keeps the same count; at least one supplier with OnTimePct < 100 (sanity that the dataset has lateness).
- [ ] **Step 4:** Implement facts + builder + cube + KPI; `Setup.Run` builds facts then the cube. Run tests → PASS. Check in the Analyzer that OnTimePct per supplier is between 0 and 100 and suppliers spread across green/amber/red; if not, record the observed distribution in `docs/data-model.md` and tell the user before tuning thresholds.
- [ ] **Step 5: Commit** `feat: supplier on-time cube and KPI`.

---

### Task 6: Humidity alerts (spec 8.4)

**Files:**
- Create: `src/cls/HolidayRush/Humidity/OpenMeteo.cls`, `Reading.cls`, `Episode.cls`, `Rule.cls`, `PollService.cls`, `Demo.cls`, `src/cls/HolidayRush/Issues.cls`, `src/cls/HolidayRush/Production.cls`, `src/cls/HolidayRush/BI/HumidityKPI.cls`, `src/cls/HolidayRush/Tests/Humidity.cls`, `src/cls/HolidayRush/Humidity/demo-episode.json`; Modify: `Setup.cls`

**Interfaces:**
- `OpenMeteo.Current(pLat As %Numeric, pLon As %Numeric, Output pRH As %Numeric, Output pTime As %TimeStamp) As %Status` — GET `https://api.open-meteo.com/v1/forecast?latitude=…&longitude=…&current=relative_humidity_2m`; SSL config `HolidayRushSSL` created by `Setup`; timeout 10 s.
- `Reading` persistent: `WarehouseId, ReadAt As %TimeStamp, RH As %Numeric, Source` (`"live"`/`"demo"`); unique index (WarehouseId, ReadAt, Source).
- `Episode` persistent: `WarehouseId, OpenedAt, ClosedAt, PeakRH, IssueId, IsDemo As %Boolean`; at most one open episode per warehouse.
- `Rule.Evaluate(pWarehouseId As %String, pRH As %Numeric, pAt As %TimeStamp, pIsDemo As %Boolean = 0) As %String` → `"open"`, `"close"`, `"none"`. Opens when the **two most recent** readings (including this one) are > 70 and no episode is open; closes an open episode when RH < 65. Stores the reading first.
- `Issues.RaiseHumidity(pEpisode As Episode) As %Status` / `Issues.ResolveHumidity(pEpisode As Episode) As %Status` — via the SCO issue mechanism in `docs/data-model.md`; issue text: title "High humidity at <warehouse name>", severity high if PeakRH ≥ 80 else medium, suggested action "Move humidity-sensitive items (chocolate, cookies, paper packaging) to a dry zone and check them".
- `PollService` (Ens.BusinessService, Ens.InboundAdapter, CallInterval 600): for each warehouse, call `OpenMeteo.Current`; on failure log a warning, set `Config.Set("humidity.sourceStatus","unavailable")`, continue; on success set it `"ok"`.
- Warehouse coordinates: from `Access.Warehouses()`; if empty, `Config.Get("humidity.lat","40.71")` / `Config.Get("humidity.lon","-74.01")` (author's call; change to CrunchCo's city if the dataset names one).
- `Demo.SeedEpisode(pForce As %Boolean = 0) As %Status` — feeds `demo-episode.json` (≥ 6 hourly readings rising past 80 then back to 60, timestamps = now−6h…now−1h) through `Rule.Evaluate(…, 1)`; skipped if a demo episode already exists unless pForce. Called from `Setup.Run`.
- `Production`: PollService → Rule/Issues (direct class calls, no BP needed); auto-started by `Setup`.
- `HumidityKPI`: current RH per warehouse and hours above 70 in the last 24 h.

- [ ] **Step 1: Failing tests** `Tests.Humidity`: one reading 75 → none; second 75 → open (episode + one issue); third 78 → none (no duplicate); 66 → none; 64 → close; `SeedEpisode()` twice → exactly one demo episode; `OpenMeteo.Current` with host forced unreachable (`Config.Set("humidity.baseUrl","https://127.0.0.1:9")`) → error status, no exception, sourceStatus = "unavailable".
- [ ] **Step 2:** Run → FAIL; implement; → PASS.
- [ ] **Step 3:** Smoke additions: after fresh install, SCO shows ≥ 1 humidity issue (query via the issue mechanism); `docker compose restart` then still exactly one demo-episode issue. Run smoke with network blocked for the container (`docker network disconnect`) after build → setup completes, demo issue present.
- [ ] **Step 4: Commit** `feat: humidity ingestion, episodes and SCO issues`.

---

### Task 7: Warehouse cubes, KPIs and dashboard (spec 8.5)

**Files:**
- Create: `src/cls/HolidayRush/Facts/LotSnapshot.cls`, `Facts/SOLine.cls`, `src/cls/HolidayRush/BI/InventoryCube.cls`, `BI/SalesCube.cls`, `BI/WarehouseKPIs.cls`, `src/dfi/HolidayRush-Warehouse.dashboard.DFI`, `src/cls/HolidayRush/Tests/Warehouse.cls`; Modify: `Facts/Builder.cls`, `Setup.cls`

**Interfaces:**
- Consumes: `Access.AllLots`, `Access.SalesOrderLines`, `Timeliness.Classify`, `Lots.Rule.AtRisk`.
- `Builder.BuildLots(pAsOf)` → `LotSnapshot`: `LotId, ItemId, LocationId, Quantity, Expiry, Bucket` (`"expired"`, `"within3Weeks"`, `"ok"`, `"noExpiry"`), `Value` (qty × unitValue or "").
- `Builder.BuildSOLines(pAsOf)` → `SOLine`: `SoId, LineId, ItemId, ProductName, Amount, PromisedDate, Status` (Classify with qty/shipped), `IsLate` (late or openLate).
- KPIs: `ExpiringPct` = qty in within3Weeks / qty with stock (and by value if all unitValue present); `LateSalesOrders` count and %; `RevenueByProduct` (sum Amount by ProductName); plus SupplierOnTime and Humidity from earlier tasks.
- Dashboard `HolidayRush-Warehouse`: four KPI widgets on top (Expiring %, Late SO %, Worst supplier on-time %, Humidity now), revenue-by-product bar chart, at-risk lots table, late sales orders table.

- [ ] **Step 1: Failing tests** `Tests.Warehouse`: bucket counts sum to `AllLots().%Size()`; `ExpiringPct` between 0 and 100 and equals a recomputation from `Rule.AtRisk`; SOLine count equals `SalesOrderLines().%Size()`; rebuild twice → same counts.
- [ ] **Step 2:** Run → FAIL; implement facts, cubes, KPIs; → PASS.
- [ ] **Step 3:** Build the dashboard in the SCO/BI UI, export to `src/dfi/`, confirm it loads after a fresh install (add URL check to smoke).
- [ ] **Step 4: Commit** `feat: warehouse KPIs and dashboard`.

---

### Task 8: Morning summary endpoint (spec 8.6 backend)

**Files:**
- Create: `src/cls/HolidayRush/API/Morning.cls`, `src/cls/HolidayRush/Tests/Morning.cls`; Modify: `API/v1.cls`, `docs/openapi.yaml`, `scripts/smoke.sh`

**Interfaces:**
- `GET /api/holidayrush/v1/morning?asOf=` → exactly this shape (the React app's contract):

```json
{
  "businessDate": "2026-12-11",
  "actions":   [{"issueId","title","severity","createdAt","link"}],
  "atRisk":    [{"lotId","itemId","itemName","locationId","quantity","expiry","daysToExpiry"}],
  "useNext":   [{"itemId","itemName","lotId","expiry","daysToExpiry"}],
  "suppliers": [{"supplierId","name","onTimePct","status","overduePoLines"}],
  "lateSales": {"count", "pct", "oldest": [{"soId","productName","promisedDate","daysLate"}]},
  "humidity":  {"sourceStatus","warehouses":[{"warehouseId","name","rh","readAt","threshold":70,"trend24h":[{"at","rh"}],"openEpisode": true}]},
  "links":     {"dashboard","issues"}
}
```
- Limits: `actions` all open; `atRisk` top 10 by expiry; `useNext` one per item with stock, top 10 by earliest expiry; `suppliers` all, sorted by onTimePct ascending; `lateSales.oldest` top 5.
- `Morning.Build(pAsOf As %Date) As %DynamicObject`.

- [ ] **Step 1: Failing tests** `Tests.Morning`: every top-level key present; `atRisk` all have 0 < daysToExpiry ≤ 21; `suppliers` sorted ascending; `humidity.warehouses` non-empty after demo seed.
- [ ] **Step 2:** Run → FAIL; implement + route; → PASS. Smoke: `/morning` 200, `/morning?asOf=bad` 400.
- [ ] **Step 3: Commit** `feat: morning summary endpoint`.

---

### Task 9: Sam's Morning React screen (spec 8.6 UI)

**Files:**
- Create: `web/` (Vite React TS), `web/src/types.ts` (Morning payload types, mirror of Task 8), `web/src/App.tsx`, `web/src/sections/{Actions,AtRisk,Suppliers,LateSales,Humidity}.tsx`, `web/src/__tests__/App.test.tsx`, `web/src/fixtures/morning.json`; Modify: `Dockerfile` (node build stage → copy `dist` into the IRIS image), `Setup.cls` (CSP app `/sam/` serving the static files)

**Interfaces:**
- Consumes: `/api/holidayrush/v1/morning` (Task 8 shape, typed in `types.ts`).
- Layout: header with "Good morning, Sam" + business date + date picker (sets `asOf`); sections in spec order; each section links to the dashboard or issue view (`links`). Humidity card says "live" with `readAt`; when `sourceStatus` = "unavailable" it says "Weather source unavailable — showing last readings". Light holiday accent; readable on a 1366×768 laptop without scrolling for the first two sections.

- [ ] **Step 1: Failing tests** (Vitest + Testing Library, fixture JSON): renders all five section headings; renders "Weather source unavailable" when sourceStatus is "unavailable"; an at-risk lot with daysToExpiry 3 is shown before one with 10; changing the date calls fetch with `asOf=2026-12-15`.
- [ ] **Step 2:** `cd web && npm test` → FAIL; implement; → PASS.
- [ ] **Step 3:** `docker compose up -d --build` → `http://localhost:<port>/sam/` loads with live data. Take screenshots into `docs/screenshots/`.
- [ ] **Step 4: Commit** `feat: Sam's Morning screen`.

---

### Task 10: Release gate — IPM, CI, first Open Exchange release (Mon Dec 14 checkpoint)

**Files:**
- Create: `module.xml`, `.github/workflows/ci.yml`; Modify: `README.md` (minimal version)

- [ ] **Step 1:** `module.xml` declaring all `HolidayRush` classes, the DFI, the CSP apps and `Setup.Run` as an invoke; verify `zpm "load /home/irisowner/dev -v"` in a clean container succeeds.
- [ ] **Step 2:** CI: on push, build the image, start it, run `scripts/test.sh` and the curl part of `scripts/smoke.sh`, run `npm test` in `web/`. Push → Expected: green check.
- [ ] **Step 3:** Run full `scripts/smoke.sh` from a fresh clone on the Omarchy machine → exit 0.
- [ ] **Step 4:** Minimal README (TL;DR, install, URLs, credentials). Tag `v0.9`, publish the Open Exchange app (the user logs in and clicks publish; prepare all fields in `docs/open-exchange.md`).
- [ ] **Step 5:** Report to the user: checkpoint status and the decision options (tier-2 issues, AI assistant, second entry). Stop and wait for the decision.

---

### Task 11: Submission package (Dec 15–20)

**Files:** `README.md`, `docs/video-script.md`, `docs/article-draft.md`

- [ ] **Step 1:** Full README per spec §10: TL;DR, screenshots, step-by-step install, URLs and credentials, how each task is met (table mapping task → classes → technologies), business definitions (on-time, within 3 weeks, humidity episode, business date), API reference link, video link placeholder, **Bonus Table** (fill when bonuses are published).
- [ ] **Step 2:** `docs/video-script.md`: ~3 min "Sam's Monday morning" walkthrough — opens `/sam/`, follows one humidity issue, one at-risk lot via the API, one red supplier into the dashboard.
- [ ] **Step 3:** Final smoke from fresh clone → exit 0. Tag `contest-final`, update the Open Exchange release. Code freeze.
- [ ] **Step 4:** `docs/article-draft.md` for the Developer Community (publish during voting).
- [ ] **Step 5: Commit** `docs: submission package`.
