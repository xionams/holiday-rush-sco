# Decisions log

Decisions made after the design and plan (2026-12-03). They take precedence over the spec and plan where they differ. Zion delegated these calls ("do whatever you think is right").

## D1. Start before Dec 7, but keep the repo private until the contest opens (2026-12-03)

- The organizers' template `isc-chlangle/sc-developer-contest-setup` and the CrunchCo dataset have been public since 2026-11-23, so Task 1 is no longer blocked.
- Nobody has checked yet whether the contest rules allow code written before Dec 7. To keep both options open, the GitHub repo `holiday-rush-sco` stays **private** until Dec 7. It goes public on Dec 7 after a check of the terms page. If the terms forbid earlier work, we rebuild from the design on Dec 7, using what we learned.
- Terms check, 2026-12-03: neither the contest post nor the general Contest Terms say anything about code written before the start date. The post accepts "new to Open Exchange apps or existing ones, but with a significant improvement", which suggests earlier work is fine. A commenter asked the same question and had no answer yet. Code deadline: Dec 20, 23:59 ET. Voting runs Dec 21–27; during voting no code changes are allowed, but articles and videos may still be added. The judged version is still unconfirmed, so we keep releasing **and** tagging. The repo must be open source on GitHub. Setup must work "from a clean clone in a fresh container". Freshmen nomination = no more than 5 previous contests and never in a top 3, so Zion qualifies.

## D2. "On time" for suppliers = against the PO's RequestedDeliveryDate (2026-12-03)

- PO lines carry no due date. The candidate dates are `PurchaseOrder.RequestedDeliveryDate` (what CrunchCo asked for) and `SupplyShipment.CommittedDeliveryDate` (what the supplier promised).
- **The KPI uses RequestedDeliveryDate**, because the question is whether Sam got goods when needed. A line is received on the latest `SupplyShipment.DeliveryDate` among the shipments whose lines point to it (`SupplyShipmentLine.OrderLineId`). It is complete when the shipped quantity is at least the ordered quantity.
- Lateness against the committed date is a second measure in the same cube ("broken promises"), shown next to the KPI and not used for status.

## D3. SCO Workbench = builder's tool; we stay SCO-native and keep the `/sam` screen (2026-12-03)

- Workbench is an admin and builder app (port 3000) that creates SCO artifacts through SCO's own APIs. It is not a screen for a warehouse manager.
- Everything we build is an ordinary SCO artifact: SC_Data rows, cube classes, KPI definitions through `/api/{ns}/scbi/v1/kpi/definitions`, issues in `SC_Data.Issue`. Judges who open Workbench therefore see our cubes, KPIs, issues and dashboard tiles there as well.
- Sam's front end stays our `/sam` React screen (spec 8.6). Workbench is mentioned in the README as the place to inspect the artifacts.

## D4. Dataset loading: fetch from the template repo at build time (2026-12-03)

- The CSVs live in the template repo under `dataset/` rather than as a separate download. The Docker build fetches them from that repo (pinned to a commit) and loads them with `LOAD DATA` into `SC_Data`, following Workbench's convention: file name = table and header = column, with `ID` mapped to `uid`. Rows are loaded in foreign-key order, and rows whose uid already exists are skipped, so reloading changes nothing. The CSVs are never committed (`.gitignore`).

## D5. Warehouse coordinates from the data (2026-12-03)

- There is one warehouse: `LOC-WARE-001`, CrunchCo Distribution Center, Harrisburg PA, at `40.264070, -76.795410` (`locations.csv` `Coordinates`). Humidity polling uses these coordinates; the New York fallback in the plan is dropped.

## D6. Bonuses are known; IPM and CI de-prioritised (2026-12-03)

- The template's CONTEST_DESCRIPTION lists 4 bonuses: own dataset, the survey, a demo video (≤ 5 min), and a Developer Community article about SCO or Workbench. A separate "Technology Bonuses" announcement is still due; a commenter says Open Exchange lists 13. Re-check when it appears and update the README Bonus Table (mandatory for claims). Organizers will also provide an online-demo platform (20 credits). Until then, IPM and CI are not on the known list. CI stays because it is cheap and protects the install. IPM (`module.xml`) moves to "only if time allows".
- New candidate: "Build your own dataset" — a small extra dataset (e.g. a humid week or an extra supplier) is cheap to add. Revisit at the Dec 14 checkpoint.

## D7. Lots = inventory rows (2026-12-03)

- `productInventory` has no lot id: each row (`id`, `LocationId`, `ProductId`, `Quantity`, `ExpirationDate`) is one lot, and the row `id` (uid) is used as `lotId`.

### D2 check on the CSVs (asOf 2026-12-11, thresholds green ≥ 90, amber 75–90, red < 75)

| Supplier | on time | late | open & past due | open | on-time % | status |
|---|---|---|---|---|---|---|
| SUP-0001 | 438 | 28 | 6 | 66 | 93 | green |
| SUP-0002 | 280 | 161 | 8 | 71 | 62 | red |
| SUP-0003 | 362 | 41 | 15 | 83 | 87 | amber |
| SUP-0004 | 343 | 27 | 11 | 108 | 90 | green (on the edge) |
| SUP-0005 | 239 | 154 | 4 | 54 | 60 | red |
| SUP-0006 | 384 | 8 | 3 | 80 | 97 | green |

The planned thresholds already give a green/amber/red mix, so no tuning is needed (plan Task 5 Step 4). These figures come from a Python check of the CSVs; the cube must reproduce them.

## D8. Warehouse dashboard built in code (2026-12-04)

- No one can click through the BI UI here, so the pivots and the dashboard were generated with `%DeepSee.Dashboard.*` objects and exported as one container file (`src/dfi/HolidayRush-Warehouse.dashboard.DFI`). Setup imports it with replace on every run. Expiring % is by quantity (no inventory value in the data). Revenue ignores `CANCELLED` lines (none exist). KPI thresholds: expiring 10/20, late sales orders 5/15.

## D9. Morning summary (2026-12-04)

- `/morning` computes supplier and late-sales figures in memory for every asOf (one path, `Timeliness` over the Access lines, about 0.17 s per request), so the read-only `HolidayRushReader` never reads or writes the fact tables. Lots and issues are as of now, expiry days from asOf.
- SCO ships no page for one issue or for the issue list (checked the web applications and the SC csp folder): `actions[].link` is the API's own `GET /issues/{uid}` and `links.issues` is null.
- The role gained SELECT only on `SC_Data.Issue`, `HolidayRush_Humidity.Reading` and `HolidayRush_Humidity.Episode`.
- Humidity per warehouse is the live stream when it has a reading, else the demo stream (`source` says which); `openEpisode` is the episode of that same stream. (Changed 2026-12-13, see D14: the live stream takes over only once it can give a forecast.)

## D10. Sam's Morning screen (2026-12-04)

- React 18 + Vite 8 + TypeScript, plain CSS in one file, system fonts, no UI library and no network call except the same-origin `/morning`. Bundle: about 155 kB JS (50 kB gzip, mostly React) and 8 kB CSS.
- Built in the Dockerfile's `node:24.23.0-alpine` stage (`npm ci && npm test && npm run build`). Node 24 rather than 22 because jsdom 31 needs Node ≥ 22.22.2; only `dist` reaches the IRIS image, copied after the install step so a UI change does not rerun it.
- `/sam` is a static-file web application: unauthenticated, no dispatch class, no MatchRoles (UnknownUser holds no roles). IRIS has no default document for such an app, so `webgateway/CSP.conf` redirects `/sam` and `/sam/` to `/sam/index.html` (302; the gateway has mod_alias but no mod_rewrite).
- IRIS serves `.html` as ISO-8859-1, so `index.html` and the CSS are kept ASCII (`&middot;`, CSS shapes); the JS is a module script, which browsers always read as UTF-8.
- "Also on the list" under the SCO issues: up to four follow-ups read off the same payload (lots to sell within 3 days, humidity over threshold, the two red suppliers with the most overdue PO lines, the oldest late order), each linking to its section. They are not SCO issues and are labelled apart.
- At-risk urgency labels: 1–3 days red, 4–7 amber, later neutral. The action link opens the API's issue JSON (SCO has no issue page, D9).
- Screenshots come from `scripts/screenshots.sh` (Playwright image, `--network host`). The DeepSee dashboard is captured only when `HR_SU_PASSWORD` is set (see D12).

## D11. Final review fixes (2026-12-04)

- **asOf cuts deliveries off.** `Data.Access.PurchaseOrderLines(asOf)` and `SalesOrderLines(asOf)` count only shipments that arrived on or before asOf; the facts and `/morning` pass their asOf. A past date now shows lines delivered later as open or openLate. Business-date figures are unchanged (the last arrival in the data is 2026-12-11 09:00).
- **Totals, not the top 10.** `/morning` returns `atRiskTotal` and `useNextTotal`; the screen says "10 of 54 lots" and the summary line and follow-up count every lot in the window. `lateSales.oldest` lists lines still open past their date first (with `status`), and the "Oldest late order" follow-up uses only those.
- **Loopback by default.** Both host ports are published on 127.0.0.1; `HR_BIND=0.0.0.0` opens the web port for hosted demos. The superserver mapping is kept (on 127.0.0.1) for IDE connections, though no script uses it. `System_Manager` is removed from `webgateway/CSP.ini`: the gateway then allows its management page only from inside its own container, where its health check runs (checked: the health check still passes; from the host the page answers "not authorized"). No user or password was changed.
- **`/sam/%25CSP.Broker.cls` answers 200.** IRIS's CSP server handles the broker itself, whatever the application says: with `CSPZENEnabled`=0, `HyperEvent`=0 and even a `PermittedClasses` pattern that matches no class (tried, then reverted), it still answers 200 with a 387-byte hyperevent error ("invalid hyperevent request") and runs nothing. Other classes under `/sam` answer 404 (`%CSP.Login.cls`, `HolidayRush.API.v1.cls`) or 403 (`%ZEN.Dialog.finderDialog.cls`). `Security.Applications` has no "static files only" switch (`ServeFiles` only chooses how files are served), so this is documented rather than changed; blocking `*.cls` under `/sam` would take a Web Gateway rule. The Web test asserts `CSPZENEnabled`=0 and `HyperEvent`=0.

## D12. Dashboard that renders; tests that leave live data alone (2026-12-08)

- **The dashboard was broken in the browser.** The bar chart had `type="barChart"` (no such widget class), every pivot ran an empty `userMDX` (manual mode), the tables had `pageSize` 0, the supplier meter's band was inverted, and `/csp/sc` had DeepSee off (Forbidden). All fixed in the DFI and Setup; `Tests.Warehouse:TestDashboardWidgetsResolve` checks every widget against IRIS's widget classes and its pivot's query.
- **Warm the result cache.** Queries the viewer starts in the background are cancelled in this container, so Setup computes the dashboard's queries in-process after each cube build (`BI.Dashboard:Warm`), and the viewer reads them from the cache. This is a workaround, not a fix of the viewer's background execution: a filter or drill-down chosen in the viewer is a new query and may still come back cancelled. Details in data-model.md. (Removed in D13: the background queries were cancelled by the dashboard's own drawing errors.)
- **`SetupDeepSee`** sets only `DeepSeeEnabled` on `/csp/sc`; no user, role or password is changed.
- **Screenshot login.** `scripts/screenshots.sh` logs in to the viewer as SuperUser with the password from `HR_SU_PASSWORD` (passed by name to the container, never stored), checks there is no error banner, that every meter has a value and every widget has data, saves `docs/screenshots/warehouse-dashboard.png` and logs out (a session holds one of the 8 Community license units until it ends).
- **Tests and live data.** `Setup.ClearLive(verbose, warehouse)` can be limited to one warehouse; the humidity test uses its own `HR-TEST-WH` and `HR-TEST-WH2`, so `scripts/test.sh` no longer deletes the instance's live readings, episodes or Open-Meteo issues.
- **CI** runs on pushes to main and develop and on pull requests (once each), cancels a superseded run, and uses checkout v7 and setup-node v7 (Node 24).

## D13. No result-cache warm-up: the cancellations were the dashboard's own errors (2026-12-08)

- **Cause.** `%DeepSee.Component.pivotTable:%DrawHTML` calls `%DeepSee.ResultSet:%CancelQuery` on its query whenever it hits an error while drawing. The DFI's `pageSize` 0 (a `<DIVIDE>` in `%DrawTable`), its empty `userMDX` and its `barChart` type were such errors, so every background query the viewer started was cancelled by the viewer's own request process a few milliseconds after it was queued. The workers then logged `<EXTERNAL INTERRUPT>Setup+1^%SYSTEM.AbstractWorkMgr`, and the widget showed "Query cancelled (5)" in place of the first error. Reproduced on the dev stack: an Analyzer query with `pageSize` 0 is cancelled ("Task group destroyed" by the CSP process), and the same query with `pageSize` 100 completes. Nothing in the gateway, the web application, the license or the work queue was involved; all of them were left unchanged.
- **Warm removed.** D12 fixed those DFI errors, so `BI.Dashboard:Warm` and its three calls (`SetupDashboard`, `SetupBI`, `HumidityKPI.Refresh`) are gone. The viewer computes the dashboard's queries, and any filter, drill-down or Analyzer query, in the background. The first view after a build computes its queries (fast on cubes of this size).
- **Test.** `Tests.Warehouse:TestDashboardPivotsRenderInTheViewer` replaces `TestDashboardQueriesAreCachedAfterEachBuild`. It draws every pivot of the dashboard with `pivotTable:%DrawHTML`, polling as the browser does, after each cube build and from an empty cache, and requires a complete query, no error and data cells. With one pivot's `pageSize` set to 0 it fails on that pivot.

## D14. Embedded Python: the humidity trend forecast (2026-12-13)

- **Where.** IRIS Embedded Python computes the forecast Sam sees under the humidity reading: "at the current rate, RH goes above 70% in about N hours" (or, with an episode open, "below 65% in about N hours", when the episode would close). It is `HolidayRush.Humidity.Trend:Fit`, a `[ Language = python ]` class method: a least-squares line through the readings of the last 3 hours of the stream the screen shows. `/morning` returns it per warehouse as `trend`; the screen prints "Trend (3 h): ...".
- **Why this part.** It is the question the humidity card cannot answer from the current value alone (is it getting worse, and how soon does it matter?), and a small numeric fit reads naturally in Python. The rule that opens and closes episodes and raises SCO issues stays in ObjectScript: the forecast informs, it never raises or closes an issue.
- **Offline, no packages.** Standard library only (`json`, `datetime`, plain arithmetic); nothing is pip-installed. The SCO image ships Python 3.12, which IRIS uses for Embedded Python.
- **Live takes over with a forecast (fix round 1).** Open-Meteo gives a new value every 15 minutes, so right after an online start the live stream had one reading and no forecast for 30 to 45 minutes, while the demo week has one. `/morning` now shows the live stream only once `Trend:HasEnoughData` holds for it (at least two readings within 3 hours spanning 30 minutes, the same rule as `Fit`); before that it shows the demo stream with its forecast, and `source` says `demo`. A warehouse with live readings and no demo stream still shows live. Test: `Tests.Morning:TestLiveTakesOverOnceItHasATrend`.
- **Bounds.** No forecast with fewer than two readings spanning 30 minutes; no crossing beyond 24 hours (a 3-hour trend says nothing about tomorrow), when rising with an episode already open, or falling with none. Any failure in the fit gives `trend: null`; `/morning` never fails because of it.
- **Tests first.** `HolidayRush.Tests.Trend` (method language is python, rising/falling crossings, window, horizon, too little data, bad input, reading from the table) failed with `<CLASS DOES NOT EXIST>` before the class existed. `Tests.Morning` checks that `/morning` carries the same forecast as `Trend.ForStream`.

## D15. Our own dataset: a real humid week replaces the hand-written demo episode (2026-12-13)

- **What.** `data/humid-week.csv`: 168 hourly relative-humidity values at the warehouse, 2025-12-01 08:00 to 2025-12-08 07:00 UTC, from the Open-Meteo Historical Weather API (CC BY 4.0, attribution in NOTICE). It replaces `demo-episode.json` (6 hand-written readings) as the demo stream. Origin, columns and purpose: data-model.md.
- **Why this one.** CrunchCo has no humidity data, so the humidity task is the scenario the contest data lacks. A real week shows the rule doing its whole job (four episodes opened and closed, SCO issues raised and resolved, a fifth still open) instead of one synthetic rise. An extra supplier was the other candidate; it would have changed the documented supplier table and late-order figures, so it was not chosen.
- **Same fail-loud rule as the CrunchCo load.** The Embedded Python reader `Demo:ParseWeek` rejects any malformed row with the file and line; the image build then fails. The file is checked before the old demo stream is deleted. Tests: `HolidayRush.Tests.HumidWeek`.
- **Kept as before.** The stream is still `demo`, still shifted to end 1 hour ago, still replaced by live readings on the screen once Open-Meteo answers. Exactly one demo issue is open after install, as smoke.sh and smoke-offline.sh check.

## D16. IPM package: module.xml runs the same Setup as the image (2026-12-13)

- **module.xml** (`holiday-rush-sco`, version 0.10.0) loads `HolidayRush.PKG` from `src/cls` and, in the Activate phase, calls `HolidayRush.Setup:InstallModule(${root})`. That sets `install.root` in `^HolidayRush.Config` and runs `Setup.Run(1, 0)`: the same install as the image build, except that the humidity poll starts at once and live data is kept.
- **Paths.** `Setup.Path(name)` replaces the hard-coded `/opt/holidayrush/...` parameters: the image layout by default, the repository layout under `install.root` (the built screen is `web/dist/` there). `SetupWeb` reads the path before it switches to `%SYS`, where our classes do not exist (found by the first IPM run).
- **Dataset.** The CrunchCo CSVs are read from `dataset/` in the module folder (copied from the contest template; `.gitignore` keeps them out of git). If there are none and `SC_Data.Supplier` already has rows (data loaded another way, such as SCO Workbench), the load is skipped; if SC_Data is empty too, the install fails. Without `web/dist`, `/sam` is skipped with a message.
- **IPM itself.** The SCO Community image (2026.1-1.7.3) does not ship IPM (`%IPM.Main` does not exist; `zpm "list"` later shows SCO's own `isc-supply-chain` modules, but the `zpm` command is not there). It is installed from the release file `zpm-0.10.11.xml` (github.com/intersystems/ipm) with `$system.OBJ.Load` in `%SYS`; that step pip-installs Python packages, so it needs internet. Then `zpm "enable -map -globally"`: without it `zpm "load"` in `SC` fails with "User defined document 'holiday-rush-sco.ZPM' not supported". The organizers' template does not install IPM.
- **Transaction.** IPM runs Activate inside a transaction and commits it afterwards. Adding the poll host to the running production (`Ens.Director:UpdateProduction`, inside `SetupHumidity`) commits that transaction early, so the first real `zpm "load"` ended with `<COMMAND>LoadNewModule+170^%IPM.Utils.Module.1 *NoTransaction` after Activate SUCCESS (found by probing `$TLEVEL` after each Setup step on a fresh container). `InstallModule` reopens the transaction to the level it was called at; the work is already committed by then.
- **Packaged install (fix round 1).** A package built with `zpm "package"` holds only the module's resources, so `module.xml` lists `data/` and `src/dfi/` as `FileCopy` resources: they go into the `.tgz` and are copied to `${mgrdir}holidayrush/` at Activate, which `Setup.Path` uses for `data` and `src` (`install.files`). `dataset/` and `web/dist` are not in the package: the CSVs come from `-DDataset=/path` (a module `Default`) or SC_Data, and `/sam` is skipped. The test classes are a separate `HolidayRush.Tests.PKG` resource with `Scope="test"`, so neither the package nor a plain install carries them (checked: the `.tgz` has no `Tests` file and `HolidayRush.Tests.Trend` is not compiled after the install). Checked in two fresh containers: in the first, `zpm "load -dev"` from a checkout, then `zpm "holiday-rush-sco package -only -DPath=/home/irisowner/pkg"`; in the second, the `.tgz` extracted under a filesystem repo (`zpm "repo -fs ... -depth 1"`), then `zpm "install holiday-rush-sco -DDataset=/home/irisowner/dataset"`: every phase SUCCESS, no error; `/health`, `/morning` and `/next-lot` 200, `/sam` 404 (skipped, as documented), dashboard imported, 168 demo readings, the documented figures, and the demo forecast in `/morning`.
- **Checked.** A fresh container from the plain SCO Community image, IPM 0.10.11 loaded and mapped, the module folder (`git archive` of this commit, plus the template dataset and a built `web/dist`) copied in, then `zpm "load /home/irisowner/holiday-rush-sco"` in `SC`: every phase SUCCESS, no error, `zpm "list"` shows `holiday-rush-sco 0.10.0`. Inside the container `/api/holidayrush/v1/health`, `/morning`, `/items/PART002/next-lot` and `/sam/index.html` answer 200, and `/morning` has the documented figures (suppliers 60.2 / 62.4 / 86.6 / 90 / 92.8 / 97.2, 1,785 late lines, 54 lots at risk).

## D17. Community Idea DPI-I-767: interactive API docs on the REST API (2026-12-18)

- **What.** [DPI-I-767](https://ideas.intersystems.com/ideas/DPI-I-767) (Community Opportunity) asks for a default `/docs` endpoint on `%CSP.REST` dispatch classes. `HolidayRush.API.Docs` extends `%CSP.REST` and adds `GET <app>/openapi.json` and `GET <app>/docs` to any class that extends it; `HolidayRush.API.v1` does.
- **One source.** `docs/openapi.yaml` stays the only spec. The node stage converts it with `yaml` 2.9.1 to `dist/apidocs/openapi.json` (`web/scripts/apidocs.mjs`, run by `npm run build`; `.dockerignore` lets that one file of `docs/` into the build). Converting at build time keeps a YAML parser out of IRIS. The REST class reads the JSON file at request time (`v1:OpenAPIFile`, under `Setup.Path("web")`).
- **Routes from the UrlMap.** `Docs:Routes` is an object generator: at compile time it runs `%CSP.REST:ParseUrlMap` (the parser `DispatchMap` itself uses) on the class and emits the list, `:name` becoming `{name}`. The served `paths` are exactly those routes plus the two of the mixin; each uses the spec file's operation if it documents it, else a generated one (summary, `operationId` = the `Call`, path parameters). A path in the file that is not a route is dropped. `servers` is set to the request's application path, so "Try it out" calls the host and port the page came from, whatever `HR_WEB_PORT` is. `Tests.ApiDocs` fails when `openapi.yaml` misses a route or lists one that does not exist.
- **How the URLs are answered.** In `OnPreDispatch`, before the UrlMap, so the class's own `UrlMap` is not touched (an XData `UrlMap` in a superclass would be replaced by the subclass's anyway). Another method gets 405 through the class's `ReportHttpStatusCode` (JSON in v1). A subclass that overrides `OnPreDispatch` must call `##super()`. `Map` (forward) entries are not listed.
- **Swagger UI offline.** `swagger-ui-dist` 5.36.0 (pinned exactly, Apache 2.0; its LICENSE and NOTICE are copied with it) is bundled by the node stage into `dist/apidocs/`, which the existing static app serves as `/sam/apidocs/`. The page itself is written by the REST class (`Docs:DocsHTML`): it loads the bundle and stylesheet from `SWAGGERUIPATH`, sets `validatorUrl: null` (Swagger UI otherwise calls validator.swagger.io), and enables "Try it out" for GET only. It has no absolute URL. `swagger-ui-dist` depends on Scarf's install-time analytics; it is turned off (`SCARF_ANALYTICS=false` in the node stage, `scarfSettings` in package.json).
- **No new privileges.** Same web application, unauthenticated, `HolidayRushReader`. Reading the JSON file needs no IRIS resource, and the route list is compiled in, so nothing reads the class dictionary at run time.
- **IPM.** `Docs.cls` is in `HolidayRush.API.PKG`. A `zpm "load"` from a checkout with `web/dist` built has both pages; a package install has no `web/dist`, so `/openapi.json` is generated from the UrlMap alone and `/docs` has no Swagger UI files (as `/sam` is skipped there, D16).
- **Checked.** `Tests.ApiDocs` (route list vs. `ParseUrlMap`, spec file vs. routes, a second class `Tests.DocsSample` with no spec file, the page has no absolute URL, the files are in the image); `web/scripts/apidocs.test.mjs`; `smoke.sh` (both URLs 200, the JSON parses with every route, Swagger UI files 200, POST 405); `scripts/screenshots.sh` runs "Try it out" on next-lot for PART002 in headless Chromium with no request leaving localhost and requires a 200 with a lot (`docs/screenshots/api-docs.png`).
