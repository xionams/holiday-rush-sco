# Building on Supply Chain Orchestrator: three things I learned in the Holiday Rush contest

[ZION: optional one-line personal opening, e.g. who you are and why you joined this contest.]

For the Holiday Rush Supply Chain contest I built **Holiday Rush: Sam's Morning** on the SCO Community image (`2026.1-1.7.3`) and the CrunchCo dataset. It answers the four contest tasks (supplier on-time KPI, next-expiring lot API, humidity alerts, warehouse dashboard) and adds one page for Sam, the warehouse manager: open SCO issues, lots about to expire, the next lot to pick, supplier on-time rate, late sales orders and warehouse humidity.

The judges' question is "Would Sam use this on a Monday morning in December?". So I kept everything inside SCO and put the result on one screen. This article is about the SCO part: what it gave me, and three things that cost me time.

## What SCO gave me

**A data model and a loader convention.** SCO has 33 base tables in `SC_Data`, each with the primary key `uid`. The 17 CrunchCo CSVs load into them with `LOAD DATA` at image build time: file name = table, header = column, with a short map for the headers that differ (for example `ETA` -> `estimatedTimeOfArrival`). Every row loads. No silent partial dataset.

**Analytics cubes.** SCO ships eight built cubes (ProductInventory, SalesOrder, SupplyShipment and others). I added four of my own over small fact tables: supplier deliveries, inventory, sales and humidity. One fact row per purchase-order line, lot or sales-order line keeps the business rules in ObjectScript and the cubes simple.

**Business KPIs.** A KPI is a row of `SC.Core.Analytics.KPI.KpiDefinition`: a cube, a measure, a `valueType`, KPI dimensions, and a watching and a warning threshold. I registered five: supplier on-time (as late %), expiring stock %, late sales orders %, revenue by product, and humidity. Because they are ordinary SCO definitions, any SCO tool sees them, Workbench included. `GET .../kpi/values/{name}?expandDimension=supplier` returns one value per supplier for free.

**Issue Management.** Humidity alerts are rows in `SC_Data.Issue`: `triggerType` `externalEvent`, `impactedObjectType` `Location`, one issue per warehouse per episode. They are closed through SCO's own `CloseIssue`, which records `resolutionType` `manual` and the comment ("Humidity back to 60% (below 65%)").

**The production.** I did not create a new production. A Business Service, `HolidayRush.Humidity.PollService`, is added to `SC.Core.BP.SCDefaultProduction` and polls Open-Meteo every 600 seconds for the warehouse coordinates from the `Location` table.

**Embedded Python.** Two methods are `[ Language = python ]` and use only the standard library, so they work offline. `HolidayRush.Humidity.Trend:Fit` fits a least-squares line through the last three hours of humidity readings and returns the rate and, when humidity is rising toward 70% (or falling toward 65% with an episode open), the hours until it crosses. `/morning` returns it per warehouse and Sam's screen prints "Trend (3 h): falling 2.1%/h, below 65% in about 7.1 h". `HolidayRush.Humidity.Demo:ParseWeek` reads our own dataset with the `csv` module at install and raises an error naming the file and line for any bad row; the image build then fails.

**Our own dataset.** CrunchCo has no humidity data, and a live poll starts only with the container. `data/humid-week.csv` is a week of hourly relative humidity at the warehouse coordinates (2025-12-01 to 2025-12-08, 168 rows), curated by us from the Open-Meteo Historical Weather API (CC BY 4.0). At install it is replayed through the same alert rule as live readings, ending one hour ago: four episodes open and close, with their SCO issues raised and resolved, and a fifth is still open. So the humidity task has history and an open issue from the first minute, even offline. It touches no CrunchCo figure.

**IPM.** `module.xml` installs the same thing into the `SC` namespace of an SCO instance. The Activate phase calls `HolidayRush.Setup:InstallModule`, which runs the same setup as the Docker build. From a checkout: `zpm "load /path/to/holiday-rush-sco"` (with the CrunchCo CSVs in `dataset/`). From a package: `zpm "holiday-rush-sco package"`, then `zpm "install holiday-rush-sco -DDataset=/path"` from a repository; a package has no built screen, so `/sam` is skipped there. The SCO Community image does not ship IPM, so it has to be installed first.

## Lesson 1: a KPI threshold has no direction, so choose the measure to fit

`KpiDefinition` has exactly one `watchingThreshold` ("yellow") and one `warningThreshold` ("red"). Neither is described with a direction, and the class ships without source. The only reading that works with two single numbers is "higher is worse".

My contest KPI is supplier *on-time* %, where higher is better. So the registered KPI is the **late %** (100 - on-time %), with watching 10 and warning 25. That is on-time 90 and 75, the same green, amber and red as the screen. The on-time % stays in the cube for people.

Two details followed from this.

- **`valueType` `raw`, not `percentage`.** In SCO, `percentage` means: the measure under `kpiConditions` divided by the same measure under `baseConditions`. My `LatePct` measure is already a percentage of decided lines, so `raw` returns it as is (18.6% overall). With `percentage`, a base that matches no rows divides by zero. Another participant had already reported that as [sco-bug-reports #4](https://github.com/intersystems-community/sco-bug-reports/issues/4).
- **Rounding at the edge.** The cube's `LatePct` is rounded to one decimal. The screen colours from the unrounded on-time %. Harvest Hollow Nut Co. is 343 of 381 lines on time = 90.03%: green on the screen, but the late % rounds to 10.0, which is yellow in SCO. I kept the rounded value because SCO displays it as is, and documented the two thin bands where the two can disagree.

I could not open the SCO KPI UI from my setup, so the colour direction is my reading of the model, not something I saw in the UI. [ZION: if you check the colours in Workbench before publishing, replace this sentence with what you saw.]

## Lesson 2: "Query cancelled" on the dashboard was the dashboard's own error

My DeepSee dashboard is generated in code and exported as one DFI file, because I built it without clicking through the BI UI. In the browser every widget said `ERROR #5001: Query cancelled (5)`, and the BI log showed `<EXTERNAL INTERRUPT>Setup+1^%SYSTEM.AbstractWorkMgr`. It looked like a license, gateway or work-queue problem. My first fix was a workaround: warm the result cache after each cube build.

The real cause was in `%DeepSee.Component.pivotTable:%DrawHTML`. When it hits *any* error while it draws, it calls `%DeepSee.ResultSet:%CancelQuery` on its query. My DFI had three such errors:

- `pageSize` 0 on the tables (a `<DIVIDE>` in `%DrawTable`),
- an empty `userMDX` (a saved pivot in manual mode runs `userMDX`, not `mdx`),
- `type="barChart"`, which is not a widget class. A chart is `type="pivot"` with `subtype="barChart"`.

So the viewer cancelled its own background query a few milliseconds after it queued it. Then "Query cancelled" replaced the first error message. With `pageSize` 0 an Analyzer query is cancelled; with `pageSize` 100 the same query completes. After fixing the DFI I removed the warm-up. A unit test now draws every pivot with `pivotTable:%DrawHTML` from an empty cache, and it fails if one pivot has `pageSize` 0.

A related point: SCO installs `/csp/sc` with `DeepSeeEnabled` off, so the dashboard viewer answers Forbidden. Setup turns on that one flag and nothing else.

## Lesson 3: call SCO's API classes in-process

On the Community image, HTTP calls to `/api/SC/scbi/v1` as `superuser` answered 401, because the account starts with `ChangePassword=1`. I did not want setup to touch users or passwords. So all registration runs in-process, through the same implementation classes the REST API uses:

- KPIs: `SC.Core.API.KPI.KpiApiImpl:CreateKpiDefinition(body)` or `UpdateKpiDefinition(name, body)`, then `GetKpiDefinitionByName` to read it back. The body is the same JSON as the REST call, because `KpiDefinition` is `%JSON.Adaptor`.
- Issue close: `SC.Core.API.KPI.IssueApiImpl:CloseIssue(uid, {"comment": ...}, .status)`.
- Issue create: the object API (`SC.Data.Issue.%New()` and `%Save()`) is simplest. The REST implementation refuses an issue without `impactedObjectType` and `impactedObjectId`.

The catch: these methods read `%request` and `%response`. Outside a CSP request you must create them first:

```objectscript
if '$isobject($get(%response)) set %response = ##class(%CSP.Response).%New()
if '$isobject($get(%request)) set %request = ##class(%CSP.Request).%New()
do ##class(SC.Core.API.KPI.KpiApiImpl).CreateKpiDefinition(body)
```

For per-supplier values in-process, `GetKpiValue` reads `%request.Get("expandDimension")`, so `do %request.Set("expandDimension","supplier")` comes before the call.

## Try it

```bash
git clone https://github.com/xionams/holiday-rush-sco.git
cd holiday-rush-sco
docker compose up -d --build
```

Then open http://localhost:52773/sam/. The API and the screen need no login. The portal and the dashboard use `superuser` / `SYS`, and the image asks for a new password at the first login. A demo humidity episode is seeded at install, so an SCO issue is there from the first minute, even offline.

## Links

- Repository: https://github.com/xionams/holiday-rush-sco
- Open Exchange: [ZION: Open Exchange app link]
- Demo video: [ZION: YouTube link]
- Contest: https://community.intersystems.com/post/intersystems-programming-contest-holiday-rush-supply-chain
- SCO Community setup example: https://github.com/intersystems-community/sco-community-setup-example
- SCO bug reports: https://github.com/intersystems-community/sco-bug-reports

[ZION: closing line, e.g. a vote request or a question to readers.]
