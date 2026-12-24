# Holiday Rush: Sam's Morning on InterSystems Supply Chain Orchestrator

Entry for the InterSystems "Holiday Rush Supply Chain" programming contest, built on the SCO Community image (`2026.1-1.7.3`) and the CrunchCo dataset (snapshot dated 2026-12-11).

## TL;DR

Sam runs the CrunchCo distribution center. Holiday Rush answers the four contest tasks with SCO's own building blocks (cubes, Business KPIs, a dashboard, the interoperability production and SCO Issue Management) and adds **Sam's Morning** at `/sam/`: one page with today's open issues, expiring lots, late suppliers and orders, and warehouse humidity with an Embedded Python forecast. Its REST API documents itself: interactive Swagger UI docs at `/api/holidayrush/v1/docs` (Community Idea DPI-I-767). Install with `docker compose up -d --build` or IPM.

![Sam's Morning](docs/screenshots/sam-morning-1366x768.png)

## Install

```bash
git clone https://github.com/xionams/holiday-rush-sco.git
cd holiday-rush-sco
docker compose up -d --build
```

The image build fetches the CrunchCo dataset from the organizers' template repository (pinned commit) and loads it; nothing else needs to be downloaded or configured. Requirements: Docker with Compose, access to `containers.intersystems.com` (the SCO and Web Gateway images), and internet access at build time (the dataset fetch). At run time the internet is optional: without it the demo works as shipped (the seeded demo humidity episode and its SCO issue are there from the start), and the screen says "Weather source unavailable" until Open-Meteo answers (`scripts/smoke-offline.sh` checks this).

First start: a run of `scripts/smoke.sh` on this machine (fresh clone, image build with the base images already pulled and warm Docker layer cache, start, then the whole %UnitTest suite and all API checks) took 8 min 30 s. The portal answers once the containers are healthy; a completely cold build (pulling the base images and fetching the dataset) adds download time. Cold-pull time has not been measured.

Stop and remove with `docker compose down -v`.

### Install with IPM (into an existing SCO container)

`module.xml` installs the same thing with the InterSystems Package Manager into the `SC` namespace of a running SCO instance, for example the organizers' `sco-community-setup-example` container. The SCO Community image does not ship IPM; install it once (needs internet, it pip-installs a dependency):

```bash
git clone https://github.com/xionams/holiday-rush-sco.git
cd holiday-rush-sco
cp -r /path/to/sc-developer-contest-setup/dataset ./dataset   # the CrunchCo CSVs (not committed here)
(cd web && npm ci && npm run build)                            # optional: Sam's screen (/sam) needs web/dist
curl -fsSLO https://github.com/intersystems/ipm/releases/download/v0.10.11/zpm-0.10.11.xml
docker cp . <sco-container>:/home/irisowner/holiday-rush-sco
docker exec -u root <sco-container> chown -R irisowner:irisowner /home/irisowner/holiday-rush-sco
docker exec -it <sco-container> iris session IRIS -U %SYS
```

```objectscript
%SYS> do $system.OBJ.Load("/home/irisowner/holiday-rush-sco/zpm-0.10.11.xml", "ck")
%SYS> zpm "enable -map -globally"
%SYS> zn "SC"
SC> zpm "load /home/irisowner/holiday-rush-sco"
```

The Activate phase copies `data/` and `src/dfi/` to `<mgr>/holidayrush/` (module.xml `FileCopy`) and calls `HolidayRush.Setup:InstallModule`, which runs the same `Setup.Run` as the image build. The CrunchCo CSVs come from `dataset/` in the module folder, or from `-DDataset=/path`; if there are none but SC_Data already holds the CrunchCo data (for example loaded with SCO Workbench), the load is skipped, and with neither the install fails. Without `web/dist`, everything but Sam's screen `/sam` is installed (the API, cubes, KPIs, dashboard, humidity alerts). Unlike the image build, the humidity poll starts at once.

From a package instead of a checkout: `zpm "holiday-rush-sco package"` (after the load above) writes a `.tgz` holding the application classes, `data/` and `src/dfi/` (not the test classes, which are `Scope="test"`, and not `dataset/` or `web/dist`). Extract it into a folder of a filesystem repository and install it in another SCO instance:

```objectscript
SC> zpm "repo -fs -name hrlocal -path /home/irisowner/repo/ -depth 1"   // repo/holiday-rush-sco/ holds the extracted .tgz
SC> zpm "install holiday-rush-sco -DDataset=/home/irisowner/dataset"
```

An install from a package has no `web/dist`, so `/sam` is skipped there; everything else works. Both ways were run for real in fresh SCO Community containers ([docs/decisions.md](docs/decisions.md), D16).

## URLs

Host ports are 52773 (web) and 1972 (superserver); override with `HR_WEB_PORT` and `HR_SUPERSERVER_PORT`. Both are published on 127.0.0.1 only, so the stack is reachable from this machine and not from the network. For a hosted demo, publish the web port on every interface with `HR_BIND=0.0.0.0 docker compose up -d` (the superserver stays on 127.0.0.1). The Web Gateway's management page answers only inside its own container.

| What | URL |
|---|---|
| Sam's Morning | http://localhost:52773/sam/ |
| API health | http://localhost:52773/api/holidayrush/v1/health |
| Next-expiring lot, example | http://localhost:52773/api/holidayrush/v1/items/PART002/next-lot?asOf=2026-12-11 |
| Morning summary (JSON behind the screen) | http://localhost:52773/api/holidayrush/v1/morning |
| Interactive API docs (Swagger UI, try every route) | http://localhost:52773/api/holidayrush/v1/docs |
| OpenAPI document (JSON) | http://localhost:52773/api/holidayrush/v1/openapi.json |
| One SCO issue (take the id from `actions[0].link` in `/morning`; the id is assigned at install) | `/api/holidayrush/v1/issues/{issueId}` |
| SCO Management Portal, namespace `SC` | http://localhost:52773/csp/sys/%25CSP.Portal.Home.zen?$NAMESPACE=SC |
| Warehouse dashboard | http://localhost:52773/csp/SC/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=HolidayRush/Warehouse.dashboard |

The API and `/sam/` are read-only and need no login. API reference: [docs/openapi.yaml](docs/openapi.yaml), also served live at `/docs` ([below](#interactive-api-docs-community-idea-dpi-i-767)).

The warehouse dashboard after logging in:

![Warehouse dashboard](docs/screenshots/warehouse-dashboard.png)

## Interactive API docs (Community Idea DPI-I-767)

The InterSystems Ideas Portal idea [DPI-I-767 "Automatically Expose Interactive API Documentation"](https://ideas.intersystems.com/ideas/DPI-I-767) (status Community Opportunity) asks for a default `/docs` endpoint on `%CSP.REST` dispatch classes. Holiday Rush implements it:

- `GET /api/holidayrush/v1/docs` is a Swagger UI page where each route can be tried against the live API ("Try it out", GET only). Swagger UI (`swagger-ui-dist` 5.36.0, pinned) is bundled in the image and served from `/sam/apidocs/`: no CDN, so the page works offline.
- `GET /api/holidayrush/v1/openapi.json` is the OpenAPI document. Its one source is [docs/openapi.yaml](docs/openapi.yaml), converted to JSON at image build (`web/scripts/apidocs.mjs`). Its routes are generated at compile time from the class's `UrlMap`, so a route can never be missing from it; `HolidayRush.Tests.ApiDocs` fails if `openapi.yaml` does not document a route, or documents one that does not exist. `servers` is the path the request came in on, so "Try it out" calls the host and port you opened.
- Read-only, like the rest of the API: the same unauthenticated web application with the `HolidayRushReader` role. Nothing new is granted.

**How it helps Sam.** Sam does not read JSON, but the people who connect to his warehouse do. His IT person, or a supplier wiring the next-lot rule into their picking system, opens `/docs`, enters an item in `next-lot` or runs `morning`, and sees the answer the API gives today, with no Postman and no account. The numbers are the ones on Sam's screen: `/sam/` is built on the same `/morning` call.

![Try it out on next-lot](docs/screenshots/api-docs.png)

**Reuse in another app.** The feature is a superclass, `HolidayRush.API.Docs`. Any `%CSP.REST` dispatch class gets both URLs by extending it in place of `%CSP.REST`, with no change to its `UrlMap`:

```objectscript
Class My.API Extends HolidayRush.API.Docs
{
/// Optional: an OpenAPI 3 document (JSON) whose operations describe the routes. Without it, every route
/// is listed with a generated operation (path parameters included).
Parameter OPENAPIFILE = "/opt/myapp/openapi.json";
/// Where swagger-ui-bundle.js and swagger-ui.css are served (copy them from swagger-ui-dist).
Parameter SWAGGERUIPATH = "/myapp/swagger/";
XData UrlMap [ XMLNamespace = "http://www.intersystems.com/urlmap" ] { <Routes> ... </Routes> }
}
```

The two URLs are answered in `OnPreDispatch`; a class that overrides it calls `##super()`. `UrlMap` `Map` (forward) entries are not listed. In an IPM package install (no `web/dist`) the document is generated from the `UrlMap` and the Swagger UI files are absent. Details: [docs/decisions.md](docs/decisions.md) (D17).

## Credentials

`superuser` / `SYS` for the portal and the dashboard. The image asks for a new superuser password at the first portal login.

## How each contest task is met

| # | Task | Classes | SCO technologies |
|---|---|---|---|
| 1 | Supplier Performance KPI | `HolidayRush.BI.SupplierCube`, `HolidayRush.BI.SupplierOnTimeKPI`, `HolidayRush.Facts.POLine`, `HolidayRush.Timeliness` | Analytics Cube, Business KPI |
| 2 | Next-Expiring Lot API | `HolidayRush.API.v1`, `HolidayRush.Lots.Rule`, `HolidayRush.Lots.Service` | SCO inventory data (`SC_Data.ProductInventory`), IRIS REST API |
| 3 | Humidity Alerts | `HolidayRush.Humidity.PollService`, `HolidayRush.Humidity.OpenMeteo`, `HolidayRush.Humidity.Rule`, `HolidayRush.Humidity.Demo`, `HolidayRush.Humidity.Trend`, `HolidayRush.Issues`, `HolidayRush.BI.HumidityCube`, `HolidayRush.BI.HumidityKPI` | Data Integration (production with a Business Service polling Open-Meteo), Business KPI, SCO Issue Management (`SC_Data.Issue`), Embedded Python |
| 4 | Warehouse Dashboard | `HolidayRush.BI.InventoryCube`, `HolidayRush.BI.SalesCube`, `HolidayRush.BI.WarehouseKPIs`, dashboard `HolidayRush/Warehouse` (`src/dfi`) | Analytics Cube, Business KPI, Dashboard |

Extras: `HolidayRush.API.Morning` (the summary endpoint), the React screen in `web/`, and `HolidayRush.Data.Access`, the data-access layer for SCO inventory and sales tables.

## Our own dataset

`data/humid-week.csv` (committed; the CrunchCo CSVs are not) is a week of hourly relative humidity at the warehouse's coordinates, 2025-12-01 08:00 to 2025-12-08 07:00 UTC (168 rows), curated by us from Open-Meteo for this scenario: we chose the week and the variable from the Open-Meteo Historical Weather API (CC BY 4.0, see NOTICE) and left the values as returned. Columns: `time` (UTC hour) and `relative_humidity_2m` (%). CrunchCo has no humidity data, and a live poll only starts with the container, so without it the humidity task shows nothing on a fresh or offline install.

At image build `HolidayRush.Humidity.Demo:SeedEpisode` checks every row (Embedded Python, below; any bad row fails the build, like the CrunchCo load) and replays the week through the alert rule as the `demo` stream, ending 1 hour ago: four episodes open and close (four resolved SCO issues) and a fifth is still open (the open demo issue on Sam's screen). It touches only the humidity tables and humidity issues; the supplier, expiring-stock and late-order figures are unchanged. Details: [docs/data-model.md](docs/data-model.md#our-own-dataset-datahumid-weekcsv-the-demo-humidity-stream).

## Embedded Python

IRIS Embedded Python (standard library only, works offline) runs two parts of the humidity task:

- `HolidayRush.Humidity.Demo:ParseWeek` (`[ Language = python ]`): reads and checks our own dataset `data/humid-week.csv` at install with the `csv` module (header, UTC hours exactly one apart, RH a number from 0 to 100) and raises an error naming the file and line; `Demo:ReadWeek` turns that into a failed install.
- `HolidayRush.Humidity.Trend:Fit` (`[ Language = python ]`): a least-squares line through the last 3 hours of readings; returns the rate in %/h and, when RH is rising toward 70% (or falling toward 65% with an episode open), the hours until it crosses. Called through `Trend:ForStream`, used by `HolidayRush.API.Morning` (`humidity.warehouses[].trend` in `/morning`) and printed as "Trend (3 h): ..." under the reading. The card shows the live Open-Meteo stream once it has enough readings for a forecast (two readings 30 minutes apart, so about 30 to 45 minutes after start); until then it shows the demo week, marked `demo`.

Why and how: [docs/decisions.md](docs/decisions.md) (D14). Tests: `HolidayRush.Tests.Trend`, `HolidayRush.Tests.HumidWeek`.

## Business definitions

- **Business date:** 2026-12-11 (the dataset snapshot date). Every date-dependent figure takes it by default and accepts `asOf=YYYY-MM-DD`.
- **Supplier on time:** a purchase-order line is on time if the full ordered quantity was delivered on or before the purchase order's `RequestedDeliveryDate`. A line is received on the latest delivery date among the shipments that carry it. Open lines past their date count as late. Status colours: green at 90% or more, amber 75 to 90, red below 75. See [docs/decisions.md](docs/decisions.md) (D2).
- **Next-expiring lot:** among lots of the item with quantity above zero, drop expired lots (expiry on or before `asOf`) and lots **within 3 weeks** (expiry <= `asOf` + 21 days); return the earliest remaining expiry, ties by larger quantity, then lot id.
- **Humidity episode:** two consecutive readings above 70% relative humidity open an episode and raise one SCO issue per warehouse per episode; a single reading below 65% closes it and resolves the issue. A real humid week at the warehouse (our own dataset, below) is replayed at install as the demo stream, so an issue exists from the first minute, even offline.
- **Late sales order line:** a sales order line is late if it was shipped (arrived) after its promised date, or is still not fully shipped and the promised date is before `asOf`. Promised date = the order's committed delivery date, else its requested delivery date. Late % = late lines / decided lines (lines shipped, or open past their date). Only deliveries that arrived on or before `asOf` count.
- **Expiring %:** quantity in lots with stock that expire within 21 days after `asOf` (not yet expired), as a percent of the quantity of all lots with stock. By quantity: the dataset has no inventory value.
- **Revenue:** the sum of sales order line amounts (`SalesOrderLine.value`), excluding cancelled lines (none in this dataset).
- **Warehouse:** one warehouse, `LOC-WARE-001`, Harrisburg PA; humidity is polled for its coordinates on real time, independent of the business date.

More detail: [docs/data-model.md](docs/data-model.md), [docs/decisions.md](docs/decisions.md).

## Tests

```bash
scripts/test.sh HolidayRush.Tests   # %UnitTest inside the running container
scripts/smoke.sh                    # fresh clone, separate compose project and ports, always torn down
cd web && npm ci && npm test        # Sam's Morning unit tests
```

CI (`.github/workflows/ci.yml`) builds the image, starts it and runs the same three.

## Bonus Table

| Bonus Title | Proof | Added |
|---|---|---|
| Docker Container Usage | `Dockerfile` and `docker-compose.yml`: `docker compose up -d --build` builds SCO with our code and the dataset and starts it ([Install](#install)) | + |
| Embedded Python | `HolidayRush.Humidity.Trend:Fit` (humidity forecast in `/morning` and on the screen) and `HolidayRush.Humidity.Demo:ParseWeek` (dataset check at install), both `[ Language = python ]` ([Embedded Python](#embedded-python)) | + |
| Build Your Own Dataset | `data/humid-week.csv`, a real humid week at the warehouse, replayed at install ([Our own dataset](#our-own-dataset)) | + |
| IPM Package Deployment | `module.xml`. Verified in fresh SCO Community containers with IPM 0.10.11: `zpm "load"` from a checkout (whole app including `/sam`), and `zpm "package"` then `zpm "install"` of that package from a filesystem repo with `-DDataset` (everything but `/sam`) ([Install with IPM](#install-with-ipm-into-an-existing-sco-container)) | + |
| Implement a Community Idea | [DPI-I-767](https://ideas.intersystems.com/ideas/DPI-I-767) "Automatically Expose Interactive API Documentation": `HolidayRush.API.Docs` gives any `%CSP.REST` class `/docs` (Swagger UI, offline) and `/openapi.json` (routes from the `UrlMap`); used by the API at `/api/holidayrush/v1/docs` ([Interactive API docs](#interactive-api-docs-community-idea-dpi-i-767)) | + |
| Video | pending | |
| Article | [Building on InterSystems Supply Chain Orchestrator (SCO): three lessons from the Holiday Rush contest](https://community.intersystems.com/post/building-intersystems-supply-chain-orchestrator-sco-three-lessons-holiday-rush-contest) on InterSystems Developer Community | + |
| Survey | pending | |
| Online Demo | pending | |
| Find a Bug in SCO | [sco-bug-reports #103](https://github.com/intersystems-community/sco-bug-reports/issues/103) (AI Assistant credentials API refuses its documented body) and [#104](https://github.com/intersystems-community/sco-bug-reports/issues/104) (AI Assistant reverse index reads a missing column, `SalesOrder.orderType`) | + |

## License

See [LICENSE](LICENSE) and [NOTICE](NOTICE).
