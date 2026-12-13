# SCO data model facts (Task 1)

- Namespace: `SC` (recorded as `NS` in `scripts/*.sh`). Login `superuser` / `SYS`; SQL schema `SC_Data` (33 base tables, PK `uid`).
- Web: http://localhost:52773/csp/sys/%25CSP.Portal.Home.zen?$NAMESPACE=SC (override host ports with `HR_WEB_PORT`, `HR_SUPERSERVER_PORT`).
- The image has no durable volume: code and the dataset are baked in at build time by `iris.script` -> `HolidayRush.Setup:Run()`.

## CSV load (`HolidayRush.Dataset`)

A header becomes a column by an entry in the `Map` XData of `src/cls/HolidayRush/Dataset.cls` (the single source of truth), or
by having the same name as a column (case and separators ignored). `ID`/`uid` is the primary key `uid`. A CSV that matches no
single table (checked before anything loads), a header that is neither, a row SCO rejects, or a blank/duplicate uid makes
`Setup.Run()` return an error: no silent partial dataset. Idempotent on `uid`.

All 17 CSVs load completely; table rows = CSV lines minus header: Carrier 3, Location 17, Customer 10, Product 24, BOM 39,
DemandPlan 38, InventoryThreshold 24, ProductInventory 120, SalesOrder 3620, SalesOrderLine 7161, SalesShipment 4204,
SalesShipmentLine 6625, Supplier 6, PurchaseOrder 1510, PurchaseOrderLine 2974, SupplyShipment 1777, SupplyShipmentLine 2786.

Header to column, where the names differ (every other header equals its column):

- BOM: bomid -> uid. customers, suppliers: PrimaryLocation -> primaryLocationId.
- demandPlan: Product -> productId, Location -> locationId, PeriodLength -> timeFrameDays.
- inventoryThresholds: LocationId -> siteLocationId, UpperThreshold -> quantityUpperThreshold, LowerThreshold -> quantityLowerThreshold.
- locations: State -> stateProvince, Zip -> postalCode. Also derived: Coordinates "lat, lon" fills latitude and longitude (coordinates kept as given).
- productInventory: LocationId -> siteLocationId, UoM -> quantityUom.
- products: Brand -> productBrand, Category -> productCategory, Family -> productFamily.
- purchaseOrders: Status -> orderStatus, PlacedDate -> orderPlacedDate, ShipTo -> shipToLocationId, ValueCurrency -> orderCurrency, RequestShipDate -> requestedShipDate.
- salesOrders: the same five as purchaseOrders.
- purchaseOrderLines: OrderId -> purchaseOrderId, UoM -> unitOfMeasure, Currency -> valueCurrency. salesOrderLines: OrderId -> salesOrderId, UoM, Currency likewise.
- supplyShipments and salesShipments: OriginId -> originLocationId, DestinationId -> destinationLocationId, ShipDate -> actualShipDate, ETA -> estimatedTimeOfArrival, DeliveryDate -> actualTimeOfArrival, RequestedDeliveryDate -> requestedTimeOfArrival, CommittedDeliveryDate -> committedTimeOfArrival.
- supplyShipmentLines: ShipmentId -> supplyShipmentId, OrderLineId -> purchaseOrderLineId, OrderId -> purchaseOrderId, OrderLineNumber -> purchaseOrderLineNumber, Quantity -> quantityShipped, UoM -> unitOfMeasure.
- salesShipmentLines: ShipmentId -> salesShipmentId, OrderLineId -> salesOrderLineId, OrderId -> salesOrderId, OrderLineNumber -> salesOrderLineNumber, Quantity -> quantityShipped, UoM -> unitOfMeasure.

Dropped on purpose (2): products.ImageUrl (SC_Data.Product has no image column; the CSV values are currency codes) and salesOrders.Type (SC_Data.SalesOrder has no type column).
Note: SupplyShipment.DeliveryDate is `actualTimeOfArrival` (per ruling), 1667 of 1777 rows are filled; `deliveredDateTime` stays empty.

## Our own dataset: `data/humid-week.csv` (the demo humidity stream)

The CrunchCo data has no humidity at all, and a live poll shows humidity only from the moment the container starts, so
the humidity task had nothing to show on a fresh, offline or dry-weather install. `data/humid-week.csv` is a dataset of our
own, committed to this repository (the CrunchCo CSVs still are not):

- **Origin.** Hourly `relative_humidity_2m` for 2025-12-01 08:00 to 2025-12-08 07:00 UTC (168 rows) at the warehouse's
  coordinates (`LOC-WARE-001`, 40.264070, -76.795410; Open-Meteo answers for its grid cell at 40.246, -76.854), from the
  Open-Meteo Historical Weather API (`archive-api.open-meteo.com/v1/archive`, reanalysis data, CC BY 4.0; attribution in NOTICE).
  We picked it as a humid week: RH is above 70% in 99 of its 168 hours.
  Values are as Open-Meteo returned them, not edited.
- **Columns.** `time` (UTC hour, `YYYY-MM-DDTHH:MM`) and `relative_humidity_2m` (percent, 0 to 100): Open-Meteo's own names.
- **Load.** `HolidayRush.Humidity.Demo:SeedEpisode` (called by `Setup.Run` at image build) reads it with
  `Demo:ReadWeek` -> `Demo:ParseWeek`, an Embedded Python method (standard library `csv`), and replays it through the
  ordinary alert rule (`Humidity.Rule:Evaluate`) as the `demo` stream, shifted so the last reading is 1 hour ago. Same
  fail-loud rule as the CrunchCo load: a wrong header, a blank line, a row without 2 fields, a time that is not a UTC hour,
  an RH that is not a number from 0 to 100, or a row that is not exactly one hour after the previous one makes `Setup.Run`
  return an error naming the file and line, and the image build fails. The file is checked before the old demo stream is
  deleted. After the replay there must be one open demo episode with an open SCO issue, or it is an error too.
- **What it shows.** The rule opens and closes four episodes during the week (peaks 97, 88, 92 and 89; each raises a SCO
  issue that is resolved when RH drops below 65) and ends inside a fifth (peak 86, still open: the open demo issue on the
  screen). The last four hours (86, 86, 83, 80) give the Embedded Python forecast "falling 2.1%/h, below 65% in about 7.1 h".
  The humidity cube and KPI see the last 24 hours of the stream.
- **Business figures unchanged.** The file touches only our humidity tables (`HolidayRush_Humidity.*`) and the humidity
  issues; the supplier table, expiring %, late sales orders and every other CrunchCo figure are as before.
- The replaced demo was 6 hand-written readings (`demo-episode.json`, one episode, peak 84).

# SCO data model recon (Task 2)

Verified on the running instance (SCO Community 1.7.3, namespace `SC`). Only `HolidayRush.Data.Access` names SCO tables; all other code goes through it.

## Tables behind `HolidayRush.Data.Access`

All columns are in schema `SC_Data`; dates are `%TimeStamp` (`YYYY-MM-DD HH:MM:SS`) and are returned to callers as ODBC dates (`YYYY-MM-DD`) or `""`.

- `LotsForItem` / `AllLots`: one lot = one `SC_Data.ProductInventory` row. `lotId`=`uid`, `itemId`=`productId`, `locationId`=`siteLocationId`, `quantity`=`quantity`, `expiry`=date part of `expirationDate` (all 120 rows have one). `unitValue`: `inventoryValue / quantity`, but `inventoryValue` is empty in all 120 rows of this dataset (and one row has quantity 0), so `unitValue` is `""` throughout.
- `ItemExists`: `SC_Data.Product.uid` (24 rows: PARTxxx and PRODxxx).
- `PurchaseOrderLines`: `SC_Data.PurchaseOrderLine` (`uid`=lineId, `purchaseOrderId`=poId, `productId`, `quantity`=orderedQty) joined to `PurchaseOrder` (`supplierId`, `expectedDate`=`requestedDeliveryDate`) and `Supplier` (`name`). `receivedQty` = sum of `SupplyShipmentLine.quantityShipped` where `purchaseOrderLineId`=line uid and the parent `SupplyShipment.actualTimeOfArrival` is not null; `lastReceiptDate` = max of those `actualTimeOfArrival` dates (`""` if none). Shipments without an arrival date are in transit and do not count as received. With the optional `pAsOf` (a `$HOROLOG` day) only shipments whose `actualTimeOfArrival` is before the start of the next day count, so a line delivered after `asOf` is `open` or `openLate` as of that date. `Facts.Builder` and `API.Morning` always pass their asOf; the default (no `pAsOf`) counts every arrival. In this dataset the latest arrival is 2026-12-11 09:00, so the business-date figures are the same either way.
- `SalesOrderLines`: `SC_Data.SalesOrderLine` (`uid`=lineId, `salesOrderId`=soId, `productId`, `quantity`=qty, `value`=amount) joined to `SalesOrder` (`customerId`; `promisedDate`=`committedDeliveryDate`, falling back to `requestedDeliveryDate`; both filled for all 3620 orders) and `Product` (`name`=productName). `shippedQty` = sum of `SalesShipmentLine.quantityShipped` where `salesOrderLineId`=line uid (the column mapped from OrderLineId) and the parent `SalesShipment.actualTimeOfArrival` is not null; `shippedDate` = max of those arrival dates (`""` if none). The same optional `pAsOf` cut-off applies. The `shippedQty` key is an addition to the brief (controller ruling).
- `Warehouses`: `SC_Data.Location` where `type`='Warehouse': `uid`=warehouseId, `name`, `latitude`, `longitude` (varchar, filled from the CSV `Coordinates` by Task 1). Exactly one row: LOC-WARE-001 "CrunchCo Distribution Center", 40.264070, -76.795410. Customer and supplier locations (type `Customer`/`Supplier`) carry coordinates too.

## Issue Management (`SC_Data.Issue`, class `SC.Data.Issue`)

The table is empty after install. Properties: `uid` (primary key), `description` (max 128), `issueCategory`, `issueRegion`, `triggerType` (one of `KPI,externalEvent,BPL,API`), `triggerObjectId`, `impactedObjectType`, `impactedObjectId`, `issueData` (max 512), `processName`, `source`, `severity` (int, higher is more severe), `urgency` (int), `status` (`open,workflow,workflow action triggered,workflow action success,workflow action error,closed`, default `open`), `closeTime`, `resolutionUser`, `resolutionType` (`manual,bpl,noLongerValid`), `resolutionNote` (max 512).

Two ways in, both verified (in-process, namespace SC):

1. Object API (simplest for our code; no HTTP auth): `set o=##class(SC.Data.Issue).%New(), o.uid=..., o.description=..., o.triggerType="API", o.severity=3  set sc=o.%Save()`. Only the fields set are stored (a save with uid, description, triggerType, severity worked; status defaults to `open`). The Issue Management UI/REST read it back with no further steps.
2. The REST impl `SC.Core.API.Data.IssueApiImpl` (HTTP `POST /api/SC/scdata/v1/issues`, body = JSON of the properties). This path refuses an issue without `impactedObjectType` and `impactedObjectId` (a body without them failed; with `uid, description, triggerType, severity, status, impactedObjectType, impactedObjectId, issueCategory, source` it created the issue). Its methods read `%request`/`%response`, so calling them in-process needs `set %response=##class(%CSP.Response).%New()` first.

Closing: `SC.Core.API.KPI.IssueApiImpl:CloseIssue(uid, {"comment":"..."}, .status)` (HTTP `POST /api/SC/scbi/v1/closeissue/{uid}` with body `{"comment":"..."}`) returned `{"Status":"Success",...}` and set `status=closed`, `resolutionType=manual`, `resolutionNote=<comment>`. Read back through `IssueApiImpl:GetIssueById` (HTTP `GET /api/SC/scdata/v1/issues/{uid}`). Deleting: `IssueApiImpl:DeleteIssue(uid)` (HTTP `DELETE /api/SC/scdata/v1/issues/{uid}`) worked, or `DELETE FROM SC_Data.Issue`.

Steps run for the test: create issue `HR-RECON-1` (object API) -> `GetIssueById` showed it `open` -> `CloseIssue` -> `GetIssueById` showed `status closed, resolutionType manual, resolutionNote` -> `DeleteIssue`. A second issue with all impacted fields was created through `CreateIssue`, read back, and deleted. `SC_Data.Issue` is back to 0 rows.

HTTP note: calling the web endpoints from the host with `superuser`/`SYS` returned 401 in this instance (the `superuser` account has `ChangePassword=1`); the web apps `/api/SC/scdata/v1` and `/api/SC/scbi/v1` exist and use password auth. I did not change any security settings, so the HTTP routes above are taken from the dispatch class and the Workbench client, and the behaviour was verified by calling the same implementation classes in-process.

## Business KPI

A KPI is a row of `SC.Core.Analytics.KPI.KpiDefinition` (`name` unique; `label`, `description`, `type` `DeepSee`, `baseObject`, `status` `Active`, `watchingThreshold`, `warningThreshold`, `issueKpi`, `defaultIssueSeverity`, `analysisService`, `deepseeKpiSpec`), where `deepseeKpiSpec` (`SC.Core.Analytics.KPI.DeepseeKpiSpec`) holds `namespace`, `cube` (required), `kpiMeasure` (e.g. `%COUNT`), `valueType` (`raw|percentage`, required), `kpiConditions` (list of MDX members `[dim].[H1].[level].&[key]`, a single member or the `&[<null>]` key only on this release), `baseConditions`, `kpiDimensions` (`name,label,cubeDimension,parent`). It is registered by `SC.Core.API.KPI.KpiApiImpl:CreateKpiDefinition(body)` (HTTP `POST /api/SC/scbi/v1/kpi/definitions`; also `GET/PUT/DELETE .../kpi/definitions/{name}`, values `GET .../kpi/values/{name}`, listing `GET .../kpi/listings/{name}`). `KpiDefinition` is `%JSON.Adaptor`, so the JSON body maps 1:1.

Verified: creating `HRReconKpi` (cube `SupplyShipmentCube`, `%COUNT`, condition `[actualTimeOfArrival].[H1].[value].&[<null>]`, `issueKpi` true, severity 3) succeeded and `GetKpiDefinition` returned it; it was deleted afterwards (`KpiDefinition` is empty on a fresh install). The 8 cubes (ConsolidatedInventory, Issue, PredictedInventory, ProductInventory, SalesOrder, SalesOrderLine, SalesShipment, SupplyShipment) are built and their fact tables populated (ProductInventory 120, SupplyShipment 1777).

How a KPI raises issues: `SC.Core.Util.KpiIssueUtil:updateIssuesForKpi(kpiDef, .total, .new, .exist, .closed)` creates one issue per record matching the KPI conditions (`triggerType=KPI`, `triggerObjectId`=KPI name, `impactedObjectType`=`baseObject`, `impactedObjectId`=record uid, `severity`=`defaultIssueSeverity`, status `open`, uid a GUID, empty description) and closes issues whose record no longer matches (`processDatedKpiIssues`). It is triggered by a method call or by `POST /api/SC/scbi/v1/kpiissues` (`KpiApiImpl`-sibling `IssueApiImpl:UpdateKpiIssues`), and there is a scheduled task class `SC.Core.Tasks.UpdateKPIIssue` (the installed tasks are SC_SCDailyTask, SC_MasterTask, SC_LogPurgeTask; I could not read their bodies, so whether they call it is not confirmed). Verified: calling `updateIssuesForKpi` on `HRReconKpi` returned total=110 new=110 (1777 supply shipments, 1667 with arrival, so 110 undelivered), then the 110 test issues and the KPI were deleted. Issue-to-KPI link: `triggerType='KPI' AND triggerObjectId=<KPI name>`.

Class bodies of SCO are deployed (no source), only signatures; the facts above come from signatures, XData URL maps and the runs described.

## REST API access (web application `/api/holidayrush/v1`)

Created idempotently by `HolidayRush.Setup:SetupApi` (called from `Run()`), dispatch class `HolidayRush.API.v1`, namespace `SC`.

- Authentication: **unauthenticated only** (`AutheEnabled`=64). No password login is enabled, so no credentials are involved and no existing user was touched (the `superuser`/`SYS` HTTP login still answers 401 because of `ChangePassword=1`; that is unchanged).
- Requests therefore run as `UnknownUser`, which has no roles of its own. The web application's `MatchRoles` is `:HolidayRushReader`, so that role applies to this application's requests only.
- Role `HolidayRushReader`: resource `%DB_SC:R` (read-only on the `SC` database, which holds our code and `SC_Data`) and SQL `SELECT` (and nothing else) on `SC_Data.Product`, `ProductInventory`, `PurchaseOrderLine`, `PurchaseOrder`, `Supplier`, `SupplyShipmentLine`, `SupplyShipment`, `SalesOrderLine`, `SalesOrder`, `SalesShipmentLine`, `SalesShipment` and `Location`: the tables `HolidayRush.Data.Access` reads. No `%All`, no write access, no other resources.
- `CSPZENEnabled`=1 is required: without it IRIS answers every request with 404 ("Service 'REST' not enabled for application"). It is a service switch, not a privilege.
- The Web Gateway already passes every path to IRIS (`<Location /> CSP On`), so no gateway change is needed. One caveat: an item id containing an encoded slash (`%2F`) is rejected by Apache itself with its own HTML 404 before IRIS sees it; the status is still 404.

## Supplier on-time cube and KPI (Task 5)

- `HolidayRush.Facts.POLine` (one row per PO line, rebuilt by `Facts.Builder.BuildPOLines(asOf)` from `Data.Access.PurchaseOrderLines()` and `HolidayRush.Timeliness`). Status is `onTime | late | openLate | open`; counted = status is not `open`. `Setup.Run` calls `SetupBI`: facts as of the business date, `%BuildCube`, then KPI registration, all idempotent.
- Cube `HolidayRushSupplierDelivery` (class `HolidayRush.BI.SupplierCube`): measures LinesCounted, LinesOnTime, OnTimePct, LatePct, AvgDaysLate (days late per decided line); dimensions Supplier, Item, ExpectedWeek, Status.
- Observed per supplier (asOf 2026-12-11): the Task 5 table matches the independent CSV check exactly (D2 table above). On-time %: SUP-0001 North Pole 92.8, SUP-0002 Golden Oven 62.4, SUP-0003 Cocoa Ridge 86.6, SUP-0004 Harvest Hollow 90.0, SUP-0005 Prairie Crunch 60.2, SUP-0006 Ribbon & Box 97.2. Three green (one on the 90.0 edge), one amber, two red; thresholds are not tuned.
- KPI `HolidayRushSupplierOnTime`, registered in-process by `HolidayRush.BI.SupplierOnTimeKPI.Register` (create, or update if the name exists). Finding on thresholds: `KpiDefinition` has one `watchingThreshold` ("yellow") and one `warningThreshold` ("red"), described without a direction, and no class source is available (deployed). The only reading consistent with two single thresholds is that a higher value is worse, so the KPI is the late % (100 - on-time %): watching 10, warning 25 (on-time 90 / 75). We could not render the SCO UI from here, so the colour direction is by that reading, not observed in the UI. The on-time % stays in the cube.
- `valueType` is `raw`, not `percentage`: in SCO `percentage` is the measure under kpiConditions divided by the same measure under baseConditions (verified: with LatePct and no conditions it returns 100, with a base that has no rows it divides by zero). LatePct is already a percentage of decided lines, so `raw` returns it as is (`GetKpiValue` gives 18.6 overall). `kpiConditions`/`baseConditions` are JSON arrays of MDX members. `issueKpi` is false (supplier issues are a later tier-2 item).
- Per supplier: `SC.Core.API.KPI.KpiApiImpl:GetKpiValue(name)` reads `%request.Get("expandDimension")` (HTTP `GET /api/SC/scbi/v1/kpi/values/{name}?expandDimension=supplier`; in-process `do %request.Set("expandDimension","supplier")` with `%request`/`%response` created first). It returns `{kpiName, expandDimension, values:[{label: supplier name, value: late %}]}`, six values (Task 5 tests assert them against the expected table). Without it the value is the overall late % (18.6).
- **Status edge between the KPI and the screen.** The screen (`/morning`, `Timeliness.Status`) colours a supplier from the unrounded on-time %: green at 90 or more, amber at 75 or more. The SCO KPI compares the cube's `LatePct`, which is rounded to 1 decimal, with watching 10 and warning 25 ("from", so a value equal to the threshold is in the worse band, by our reading of SCO). The two disagree in two thin bands: on-time from 90 up to 90.05 (screen green; late % rounds to 10.0, KPI yellow) and on-time from 75 up to 75.05 (screen amber; late % rounds to 25.0, KPI red). This dataset hits the first: SUP-0004 Harvest Hollow is 343/381 = 90.03 % on time, green on the screen and 10.0 late % (yellow) in SCO. We keep the rounded measure because SCO displays the KPI value as is, and an unrounded one would still disagree when the on-time % is exactly 90 or 75. The dashboard meter `worstSupplier` shows on-time % with thresholdLower 75 / thresholdUpper 90 and the low range red, the high range green (higher is better, the reverse of the other meters); checked in a browser (docs/screenshots/warehouse-dashboard.png).
- "Broken promises" (committed vs requested arrival) is skipped: SupplyShipment.committedTimeOfArrival is not exposed by Data.Access.

## Warehouse cubes, KPIs and dashboard (Task 7)

- Facts, rebuilt by `Setup.SetupWarehouse` (called from `Run`) as of the business date: `HolidayRush.Facts.LotSnapshot` (one row per lot, from `Access.AllLots`; `Bucket` = `expired` (expiry on or before asOf), `within3Weeks` (1 to 21 days after asOf, the same window as `Lots.Rule`), `ok`, `noExpiry`; `StockQty` = quantity of lots with stock; `ExpiringQty` = `StockQty` of the `within3Weeks` lots) and `HolidayRush.Facts.SOLine` (one row per sales order line; `Status` = `Timeliness.Classify(qty, shippedQty, promisedDate, shippedDate, asOf)`; `IsLate` = `late` or `openLate`; `IsCounted` = not `open`; `RevenueAmount`).
- Cube `HolidayRushInventory` (`BI.InventoryCube`): measures StockQty, ExpiringQty, ExpiringPct; dimensions Item, Location, Bucket, Lot. Cube `HolidayRushSales` (`BI.SalesCube`): measures LinesCounted, LateLines, LatePct, DaysLate, Revenue; dimensions Product, Order, PromisedWeek, Status.
- **By quantity only.** `ExpiringPct` = quantity in `within3Weeks` / quantity of lots with stock. `unitValue` is empty for all 120 lots (`inventoryValue` is empty in the dataset), so a by-value figure is not available; `LotSnapshot.Value` stays empty.
- **Revenue rule.** Revenue = sum of `SalesOrderLine.value` for lines whose own `status` is not `CANCELLED` (`Access.SalesOrderLines` now returns `lineStatus`). In this dataset every one of the 7161 lines is `ACTIVE` (order statuses are CLOSED, OPEN, FULLSHIP, PARTIALSHIP; none is cancelled), so the rule excludes nothing today. Product names compare case-insensitively in SQL (SQLUPPER) but keep their case in the cube.
- KPIs, registered in-process by `BI.WarehouseKPIs.Register` (create or update by name, read back; `issueKpi` false for all). SCO has one watching and one warning threshold per KPI, higher is worse; the numbers are the author's call. `HolidayRushExpiringPct`: watching 10, warning 20. `HolidayRushLateSalesOrders` (late % of decided lines; the count is the cube measure LateLines): watching 5, warning 15. `HolidayRushRevenueByProduct`: no thresholds, expand with `expandDimension=product`.
- Dashboard `HolidayRush/Warehouse.dashboard` (IRIS BI user library in SC) and the seven pivots it reads are exported together to `src/dfi/HolidayRush-Warehouse.dashboard.DFI` (`%DeepSee.UserLibrary.Utils:%ExportContainer`) and loaded by `Setup.SetupDashboard` (`%ImportContainer` with replace, so a second run leaves one dashboard). Widgets: four speedometers (Expiring %, Late SO %, Worst supplier on-time %, Humidity now), a bar chart (Revenue by product, top 10), a table of at-risk lots and a table of the 15 late sales orders with most days late. Each widget reads one saved pivot on the cubes above.
- **How the viewer reads the file** (checked in IRIS's own classes and in a browser, fix wave 2):
  - A widget's `type` is the class `%DeepSee.Component.Widget.<type>`. A chart is `type="pivot"` with a chart `subtype` (`barChart`, `columnChart`, ...; the list is `%DeepSee.Component.Widget.pivot:%GetCatalogInfo`). A meter is `type="meter"`, and its subtype is the class `%ZEN.SVGComponent.<subtype>` (`speedometer`).
  - A saved pivot in manual mode runs its `userMDX`, not its `mdx`; both hold the same query. `pageSize` must be positive (0 is a `<DIVIDE>` in the table).
  - A meter reads the pivot column whose caption equals its `dataValue` (the measure's display name, e.g. `Expiring %`).
  - Speedometer bands: below `thresholdLower` is `lowRangeColor`, above `thresholdUpper` is `highRangeColor`. Expiring, late SO and humidity (higher is worse) are green low and red high. Worst supplier on-time is higher-is-better: band 75..90 (`Timeliness.AMBERFROM`..`GREENFROM`), red low and green high.
  - `Tests.Warehouse:TestDashboardWidgetsResolve` checks all of this for every widget.
- **Background queries and "Query cancelled".** The viewer's pivot table runs a query it does not find complete in the BI result cache in the background (`%ExecuteAsynch`), and the browser polls it. This works in this container, from an empty cache and after every cube build; no warm-up is needed. If `pivotTable.%DrawHTML` hits any error while it draws (a `pageSize` of 0 is a `<DIVIDE>` in `%DrawTable`), it cancels that query (`%CancelQuery`): the widget then shows "ERROR #5001: Query cancelled (5)", which hides the first error, and the BI agent log shows `<EXTERNAL INTERRUPT>Setup+1^%SYSTEM.AbstractWorkMgr` from the interrupted workers. An `<EXTERNAL INTERRUPT>%OnClose+2^%SYSTEM.AbstractWorkMgr` logged right after "Task group complete" is normal: it follows every finished background query. `Tests.Warehouse:TestDashboardPivotsRenderInTheViewer` draws every dashboard pivot with the viewer's own component, from an empty cache and after each build.
- **DeepSee on `/csp/sc`.** SCO installs its CSP application with DeepSee off, and the viewer then answers Forbidden. `Setup.SetupDeepSee` turns on that one flag (`DeepSeeEnabled`); nothing else of the application changes.
- Viewer URL `http://localhost:52773/csp/SC/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=HolidayRush/Warehouse.dashboard`: not logged in, it answers 200 with the login page. Logged in, it shows the dashboard (`docs/screenshots/warehouse-dashboard.png`, from `HR_SU_PASSWORD=... scripts/screenshots.sh`).
