/// Lot snapshot and sales order line facts, the two cubes, the warehouse KPIs and the dashboard (asOf = business date).
/// Expected numbers are recomputed here straight from the SC_Data tables, not through Facts.Builder or Data.Access.
Class HolidayRush.Tests.Warehouse Extends %UnitTest.TestCase
{

Property BeforeAllRan As %Boolean [ InitialExpression = 0 ];

Method OnBeforeAllTests() As %Status
{
    set ..BeforeAllRan = 1
    // Builds the facts, both cubes, the KPIs and the dashboard here, so no test depends on the image build.
    quit ##class(HolidayRush.Setup).SetupWarehouse()
}

/// Guards the hook name: %UnitTest only calls OnBeforeAllTests, so the warehouse setup would never run.
Method TestBeforeAllTestsRan()
{
    do $$$AssertTrue(..BeforeAllRan, "OnBeforeAllTests ran before the tests")
}

ClassMethod AsOf() As %Date
{
    quit ##class(HolidayRush.Config).BusinessDate()
}

/// Single value of a SELECT.
ClassMethod Scalar(pSql As %String, pArgs...) As %String
{
    set rs = ##class(%SQL.Statement).%ExecDirect(, pSql, pArgs...)
    do rs.%Next()
    quit rs.%GetData(1)
}

Method TestBucketCountsSumToAllLots()
{
    set total = ##class(HolidayRush.Data.Access).AllLots().%Size()
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.LotSnapshot"), total, "one snapshot row per lot")
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.LotSnapshot WHERE Bucket IN ('expired','within3Weeks','ok','noExpiry')"), total, "every row has a known bucket")
}

/// Per-bucket counts against a plain SQL recomputation over SC_Data.ProductInventory.
Method TestBucketCountsMatchSql()
{
    set asOf = $zdate(..AsOf(), 3), limit = $zdate(..AsOf() + 21, 3)
    set sql = "SELECT COUNT(*) FROM SC_Data.ProductInventory WHERE "
    set expExpired = ..Scalar(sql _ "expirationDate IS NOT NULL AND SUBSTR(expirationDate, 1, 10) <= ?", asOf)
    set expSoon = ..Scalar(sql _ "expirationDate IS NOT NULL AND SUBSTR(expirationDate, 1, 10) > ? AND SUBSTR(expirationDate, 1, 10) <= ?", asOf, limit)
    set expOk = ..Scalar(sql _ "expirationDate IS NOT NULL AND SUBSTR(expirationDate, 1, 10) > ?", limit)
    set expNone = ..Scalar(sql _ "expirationDate IS NULL")
    set f = "SELECT COUNT(*) FROM HolidayRush_Facts.LotSnapshot WHERE Bucket = ?"
    do $$$AssertEquals(..Scalar(f, "expired"), expExpired, "expired")
    do $$$AssertEquals(..Scalar(f, "within3Weeks"), expSoon, "within3Weeks")
    do $$$AssertEquals(..Scalar(f, "ok"), expOk, "ok")
    do $$$AssertEquals(..Scalar(f, "noExpiry"), expNone, "noExpiry")
    do $$$AssertTrue(expSoon > 0, "dataset has lots in the 3-week window: " _ expSoon)
}

/// ExpiringPct from the cube equals 100 * quantity of Rule.AtRisk lots / quantity of lots with stock.
Method TestExpiringPctEqualsRuleRecomputation()
{
    set lots = ##class(HolidayRush.Data.Access).AllLots()
    set risk = ##class(HolidayRush.Lots.Rule).AtRisk(lots, ..AsOf()), it = risk.%GetIterator(), atRisk = 0
    while it.%GetNext(.k, .l) { set atRisk = atRisk + l.quantity }
    set it = lots.%GetIterator(), stock = 0
    while it.%GetNext(.k, .l) { if l.quantity > 0 set stock = stock + l.quantity }
    set expected = $justify(100 * atRisk / stock, 0, 1)
    set got = ..MdxValue("SELECT {[Measures].[ExpiringPct]} ON 0 FROM [HolidayRushInventory]")
    do $$$AssertTrue((got >= 0) && (got <= 100), "ExpiringPct between 0 and 100: " _ got)
    do $$$AssertTrue($zabs(got - expected) < 0.06, "cube " _ got _ " = recomputation " _ expected)
    do $$$AssertTrue(atRisk > 0, "some stock is at risk")
    // by quantity only: the dataset has no inventory value
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.LotSnapshot WHERE Value IS NOT NULL AND Value <> ''"), 0, "no lot has a value in this dataset")
}

ClassMethod MdxValue(pMdx As %String) As %String
{
    set rs = ##class(%DeepSee.ResultSet).%New()
    set sc = rs.%PrepareMDX(pMdx)
    if $$$ISOK(sc) set sc = rs.%Execute()
    if $$$ISERR(sc) quit "ERR:" _ $system.Status.GetErrorText(sc)
    quit rs.%GetOrdinalValue(1, 1)
}

Method TestSOLineFactsMatchAccessAndAreIdempotent()
{
    set expected = ##class(HolidayRush.Data.Access).SalesOrderLines().%Size()
    set expected2 = ##class(HolidayRush.Data.Access).AllLots().%Size()
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.SOLine"), expected, "one row per sales order line")
    do $$$AssertStatusOK(##class(HolidayRush.Setup).SetupWarehouse(), "SetupWarehouse again (facts, cubes, KPIs, dashboard)")
    do $$$AssertEquals(..MdxValue("SELECT {[Measures].[LinesCounted]} ON 0 FROM [HolidayRushSales]"), ..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.SOLine WHERE IsCounted = 1"), "sales cube is rebuilt over the same facts")
    do $$$AssertEquals(..MdxValue("SELECT {[Measures].[LotCount]} ON 0 FROM [HolidayRushInventory]"), expected2, "inventory cube is rebuilt over the same facts")
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.SOLine"), expected, "building twice keeps the SO line count")
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.LotSnapshot"), ##class(HolidayRush.Data.Access).AllLots().%Size(), "building twice keeps the lot count")
}

/// Late sales order lines recomputed from the raw tables: complete and arrived after the promise, or incomplete and past it.
Method TestLateSalesOrderCountMatchesSql()
{
    set asOf = $zdate(..AsOf(), 3)
    set base = "FROM SC_Data.SalesOrderLine l JOIN SC_Data.SalesOrder o ON o.uid = l.salesOrderId WHERE "
    set shipped = "(SELECT COALESCE(SUM(sl.quantityShipped),0) FROM SC_Data.SalesShipmentLine sl JOIN SC_Data.SalesShipment sh ON sh.uid = sl.salesShipmentId WHERE sl.salesOrderLineId = l.uid AND sh.actualTimeOfArrival IS NOT NULL)"
    set last = "(SELECT MAX(SUBSTR(sh.actualTimeOfArrival, 1, 10)) FROM SC_Data.SalesShipmentLine sl JOIN SC_Data.SalesShipment sh ON sh.uid = sl.salesShipmentId WHERE sl.salesOrderLineId = l.uid AND sh.actualTimeOfArrival IS NOT NULL)"
    set promised = "SUBSTR(COALESCE(o.committedDeliveryDate, o.requestedDeliveryDate), 1, 10)"
    set late = ..Scalar("SELECT COUNT(*) " _ base _ shipped _ " >= l.quantity AND " _ last _ " > " _ promised)
    set openLate = ..Scalar("SELECT COUNT(*) " _ base _ shipped _ " < l.quantity AND ? > " _ promised, asOf)
    set onTime = ..Scalar("SELECT COUNT(*) " _ base _ shipped _ " >= l.quantity AND " _ last _ " <= " _ promised)
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.SOLine WHERE IsLate = 1"), late + openLate, "late sales order lines")
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.SOLine WHERE Status = 'late'"), late, "late")
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.SOLine WHERE Status = 'openLate'"), openLate, "openLate")
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.SOLine WHERE Status = 'onTime'"), onTime, "onTime")
    do $$$AssertTrue(late + openLate > 0, "dataset has late sales lines: " _ (late + openLate))
    // cube measures and the KPI value agree with it
    set counted = ..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.SOLine WHERE IsCounted = 1")
    do $$$AssertEquals(..MdxValue("SELECT {[Measures].[LateLines]} ON 0 FROM [HolidayRushSales]"), late + openLate, "cube LateLines")
    set pct = $justify(100 * (late + openLate) / counted, 0, 1)
    do $$$AssertEquals(..MdxValue("SELECT {[Measures].[LatePct]} ON 0 FROM [HolidayRushSales]"), pct + 0, "cube LatePct")
}

/// Revenue by product: sum of line value over lines that are not cancelled, straight from SC_Data.
Method TestRevenueByProductMatchesSql()
{
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT pr.name, SUM(l.""value"") FROM SC_Data.SalesOrderLine l JOIN SC_Data.Product pr ON pr.uid = l.productId WHERE UPPER(COALESCE(l.status,'')) <> 'CANCELLED' GROUP BY pr.name")
    while rs.%Next() { set exp($zconvert(rs.%GetData(1), "U")) = rs.%GetData(2), n = $get(n) + 1 }
    set mdx = ##class(%DeepSee.ResultSet).%New()
    do $$$AssertStatusOK(mdx.%PrepareMDX("SELECT {[Measures].[Revenue]} ON 0, [Product].[H1].[Product].Members ON 1 FROM [HolidayRushSales]"), "prepare")
    do $$$AssertStatusOK(mdx.%Execute(), "execute")
    do $$$AssertEquals(mdx.%GetRowCount(), n, "one row per product")
    set bad = 0
    for r = 1:1:mdx.%GetRowCount() {
        do mdx.%GetOrdinalLabel(.lbl, 2, r) set name = $zconvert(lbl(1), "U")
        if '$data(exp(name)) || ($zabs(mdx.%GetOrdinalValue(1, r) - exp(name)) > 0.01) set bad = bad + 1
    }
    do $$$AssertEquals(bad, 0, "every product's revenue equals the SQL sum")
}

/// Each KPI exists exactly once, after registering twice, with the documented thresholds and no issues.
Method TestKpisRegisteredOnce()
{
    do $$$AssertStatusOK(##class(HolidayRush.BI.WarehouseKPIs).Register(), "register")
    do $$$AssertStatusOK(##class(HolidayRush.BI.WarehouseKPIs).Register(), "register again")
    set exp("HolidayRushExpiringPct") = $listbuild(10, 20)
    set exp("HolidayRushLateSalesOrders") = $listbuild(5, 15)
    set exp("HolidayRushRevenueByProduct") = $listbuild("", "")
    set name = ""
    for {
        set name = $order(exp(name))
        quit:name=""
        set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*), MIN(watchingThreshold), MIN(warningThreshold), MIN(issueKpi) FROM SC_Core_Analytics_KPI.KpiDefinition WHERE name = ?", name)
        do rs.%Next()
        do $$$AssertEquals(rs.%GetData(1), 1, name _ ": exactly one")
        do $$$AssertEquals(rs.%GetData(2), $list(exp(name), 1), name _ ": watching")
        do $$$AssertEquals(rs.%GetData(3), $list(exp(name), 2), name _ ": warning")
        do $$$AssertEquals(rs.%GetData(4), 0, name _ ": issueKpi false")
    }
    set val = ##class(SC.Core.API.KPI.KpiApiImpl).GetKpiValue("HolidayRushExpiringPct")
    do $$$AssertEquals(+val.values.%Get(0).value, +..MdxValue("SELECT {[Measures].[ExpiringPct]} ON 0 FROM [HolidayRushInventory]"), "KPI value = cube ExpiringPct")
    set val = ##class(SC.Core.API.KPI.KpiApiImpl).GetKpiValue("HolidayRushLateSalesOrders")
    do $$$AssertEquals(+val.values.%Get(0).value, +..MdxValue("SELECT {[Measures].[LatePct]} ON 0 FROM [HolidayRushSales]"), "KPI value = cube LatePct")
}

/// The id of a BI user library item from its full name.
ClassMethod LibraryId(pFullName As %String) As %String
{
    quit ..Scalar("SELECT ID FROM %DeepSee_UserLibrary.FolderItem WHERE fullName = ?", pFullName)
}

/// The dashboard and the pivots it uses exist, and each pivot's MDX executes and returns rows.
Method TestDashboardAndPivots()
{
    do $$$AssertStatusOK(##class(HolidayRush.Setup).SetupDashboard(), "SetupDashboard")
    do $$$AssertStatusOK(##class(HolidayRush.Setup).SetupDashboard(), "SetupDashboard again")
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM %DeepSee_UserLibrary.FolderItem WHERE fullName = 'HolidayRush/Warehouse.dashboard'"), 1, "dashboard exists once")
    set dash = ##class(%DeepSee.Dashboard.Definition).%OpenId(..LibraryId("HolidayRush/Warehouse.dashboard"))
    do $$$AssertTrue($isobject(dash), "dashboard opens")
    if '$isobject(dash) quit
    do $$$AssertEquals(dash.widgets.Count(), 7, "seven widgets")
    for i = 1:1:dash.widgets.Count() {
        set w = dash.widgets.GetAt(i), ds = w.dataSource
        do $$$AssertTrue(ds '= "", w.name _ " has a data source")
        set pivot = ##class(%DeepSee.Dashboard.Pivot).%OpenId(..LibraryId(ds))
        do $$$AssertTrue($isobject(pivot), w.name _ " pivot " _ ds _ " exists")
        if '$isobject(pivot) continue
        set rs = ##class(%DeepSee.ResultSet).%New()
        set sc = rs.%PrepareMDX(pivot.mdx)
        if $$$ISOK(sc) set sc = rs.%Execute()
        do $$$AssertStatusOK(sc, w.name _ " MDX runs")
        do $$$AssertTrue($$$ISOK(sc) && (rs.%GetRowCount() >= 1), w.name _ " returns rows")
    }
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM %DeepSee_UserLibrary.FolderItem WHERE fullName LIKE 'HolidayRush/%' AND fullName LIKE '%.dashboard'"), 1, "one dashboard in the folder")
}

/// The dashboard file's meter thresholds are copies of the class constants; this keeps them in step.
/// A speedometer colours below thresholdLower with lowRangeColor and above thresholdUpper with highRangeColor.
/// Higher is worse for expiring, late SO and humidity (green low, red high); worstSupplier is on-time %, higher is
/// better, so its band is AMBERFROM..GREENFROM with red low and green high.
Method TestDashboardMeterThresholdsMatchTheConstants()
{
    do $$$AssertStatusOK(##class(HolidayRush.Setup).SetupDashboard(), "SetupDashboard (imports the DFI file)")
    set w = "HolidayRush.BI.WarehouseKPIs", t = "HolidayRush.Timeliness", h = "HolidayRush.BI.HumidityKPI"
    set green = ..#GREEN, red = ..#RED
    set expect("expiring") = $listbuild($parameter(w, "EXPIRINGWATCH"), $parameter(w, "EXPIRINGWARN"), green, red)
    set expect("lateSO") = $listbuild($parameter(w, "LATESOWATCH"), $parameter(w, "LATESOWARN"), green, red)
    set expect("worstSupplier") = $listbuild($parameter(t, "AMBERFROM"), $parameter(t, "GREENFROM"), red, green)
    set expect("humidity") = $listbuild($parameter(h, "WATCHING"), $parameter(h, "WARNING"), green, red)
    do $$$AssertEquals($parameter(h, "WATCHING"), ##class(HolidayRush.Humidity.Rule).#OPENABOVE, "humidity KPI watching = alert level")
    do $$$AssertTrue($parameter(t, "AMBERFROM") < $parameter(t, "GREENFROM"), "on-time band: amber starts below green")
    set dash = ##class(%DeepSee.Dashboard.Definition).%OpenId(..LibraryId("HolidayRush/Warehouse.dashboard"))
    do $$$AssertTrue($isobject(dash), "dashboard opens")
    if '$isobject(dash) quit
    for i = 1:1:dash.widgets.Count() {
        set wd = dash.widgets.GetAt(i)
        if wd.type '= "meter" continue
        set dp = wd.dataProperties.GetAt(1), seen(wd.name) = ""
        do $$$AssertTrue($data(expect(wd.name)), "meter " _ wd.name _ " is known")
        set e = $get(expect(wd.name))
        do $$$AssertEquals(dp.thresholdLower _ "/" _ dp.thresholdUpper, $listget(e, 1) _ "/" _ $listget(e, 2), "meter " _ wd.name _ " thresholds")
        do $$$AssertTrue(+dp.thresholdLower < +dp.thresholdUpper, "meter " _ wd.name _ ": lower threshold below upper")
        do $$$AssertEquals(wd.properties.GetAt("lowRangeColor") _ "/" _ wd.properties.GetAt("highRangeColor"), $listget(e, 3) _ "/" _ $listget(e, 4), "meter " _ wd.name _ " low/high colours")
    }
    for name = "expiring", "lateSO", "worstSupplier", "humidity" { do $$$AssertTrue($data(seen(name)), "meter " _ name _ " present") }
    // The KPI descriptions state the thresholds they are registered with.
    set defs = ##class(HolidayRush.BI.WarehouseKPIs).Definitions()
    do defs.%Push(##class(HolidayRush.BI.SupplierOnTimeKPI).Definition()), defs.%Push(##class(HolidayRush.BI.HumidityKPI).Definition())
    set it = defs.%GetIterator()
    while it.%GetNext(, .d) {
        if d.watchingThreshold = "" continue
        do $$$AssertTrue(d.description [ ("Yellow from " _ d.watchingThreshold), d.name _ " description says yellow from " _ d.watchingThreshold)
        do $$$AssertTrue(d.description [ ("red from " _ d.warningThreshold), d.name _ " description says red from " _ d.warningThreshold)
    }
}

/// Every pivot of the dashboard shows data when the viewer's own component renders it, with no warm-up: after each
/// cube build (SetupWarehouse, SetupBI, HumidityKPI.Refresh) and from an empty result cache. The viewer's
/// pivotTable runs a query it does not find in the cache in the background (%ExecuteAsynch) and the browser polls
/// it; any error while it draws (a pageSize of 0 is a <DIVIDE> in %DrawTable) makes %DrawHTML cancel that query
/// (%CancelQuery), so the widget shows "Query cancelled (5)" and the BI agent log an <EXTERNAL INTERRUPT>.
Method TestDashboardPivotsRenderInTheViewer()
{
    do $$$AssertStatusOK(##class(HolidayRush.Setup).SetupWarehouse(), "SetupWarehouse")
    do ..AssertDashboardRenders("after SetupWarehouse", 0)
    do $$$AssertStatusOK(##class(HolidayRush.Setup).SetupBI(), "SetupBI")
    do ..AssertDashboardRenders("after SetupBI", 0)
    do $$$AssertStatusOK(##class(HolidayRush.BI.HumidityKPI).Refresh(), "HumidityKPI.Refresh")
    do ..AssertDashboardRenders("after HumidityKPI.Refresh", 0)
    do ..AssertDashboardRenders("from an empty result cache", 1)
}

Method AssertDashboardRenders(pWhen As %String, pClearCache As %Boolean)
{
    set dash = ##class(%DeepSee.Dashboard.Definition).%OpenId(..LibraryId("HolidayRush/Warehouse.dashboard"))
    do $$$AssertTrue($isobject(dash), "dashboard opens")
    if '$isobject(dash) quit
    for i = 1:1:dash.widgets.Count() {
        set ds = dash.widgets.GetAt(i).dataSource
        if $piece(ds, ".", $length(ds, ".")) '= "pivot" continue
        set n = pWhen _ ": " _ ds
        set sc = ..RenderInViewer(ds, pClearCache, .status, .error, .cells)
        do $$$AssertStatusOK(sc, n _ " renders")
        if $$$ISERR(sc) continue
        do $$$AssertEquals(status, 100, n _ " query completes")
        do $$$AssertEquals(error, "", n _ " shows no error: " _ error)
        do $$$AssertTrue(cells > 0, n _ " shows data cells: " _ cells)
    }
}

/// Draws saved pivot pPivot with %DeepSee.Component.pivotTable as the dashboard viewer does, and draws it again
/// every 0.1 s (as the browser polls) until its query is complete, for at most 20 s.
/// Returns the query status, the error the widget shows ("" if none) and the number of data cells drawn.
ClassMethod RenderInViewer(pPivot As %String, pClearCache As %Boolean, Output pStatus As %Integer, Output pError As %String, Output pCells As %Integer) As %Status
{
    set (pStatus, pCells) = 0, pError = ""
    set sc = $$$OK, io = $io, file = ##class(%File).TempFilename("html")
    try {
        set pivot = ##class(%DeepSee.UserLibrary.Utils).%OpenFolderItem(pPivot, .sc)
        if $$$ISERR(sc) quit
        if pClearCache set sc = ##class(%DeepSee.Query.Engine).%ClearCache(pivot.cubeName, 1) if $$$ISERR(sc) quit
        new %page
        set %page = ##class(%ZEN.Component.page).%New()
        set table = ##class(%DeepSee.Component.pivotTable).%New()
        do %page.%AddChild(table)
        set sc = pivot.%CopyToComponent(table)
        if $$$ISERR(sc) quit
        for poll = 1:1:200 {
            open file:("WNS"):5
            use file
            do table.%DrawHTML()
            use io
            close file
            set pStatus = table.queryStatus
            quit:pStatus>=100
            hang 0.1
        }
        set html = ""
        open file:("RS"):5
        use file
        try { for { read line  set html = html _ line } } catch {}
        use io
        close file
        if html [ "class=""pivotError""" set pError = $piece($piece($piece(html, "class=""pivotError""", 2), ">", 2), "<")
        set pCells = $length(html, "id=""cell_") - 1
    } catch ex {
        use io
        close file
        set sc = ex.AsStatus()
    }
    do ##class(%File).Delete(file)
    quit sc
}

/// Meter band colours in the dashboard file.
Parameter GREEN = "#2E9E44";

Parameter RED = "#D9381E";

/// Every widget renders in the viewer: its type is a widget class, its subtype is one that class offers, and its data
/// source exists and returns data. The viewer builds "%DeepSee.Component.Widget." _ type, so a chart is type "pivot"
/// with a chart subtype (type "barChart" was a CLASS DOES NOT EXIST). A saved pivot in manual mode runs its userMDX,
/// so that must be its query. A meter reads the pivot column whose caption is its dataValue.
Method TestDashboardWidgetsResolve()
{
    do $$$AssertStatusOK(##class(HolidayRush.Setup).SetupDashboard(), "SetupDashboard")
    set dash = ##class(%DeepSee.Dashboard.Definition).%OpenId(..LibraryId("HolidayRush/Warehouse.dashboard"))
    do $$$AssertTrue($isobject(dash), "dashboard opens")
    if '$isobject(dash) quit
    for i = 1:1:dash.widgets.Count() {
        set wd = dash.widgets.GetAt(i), n = "widget " _ wd.name
        set cls = "%DeepSee.Component.Widget." _ wd.type
        do $$$AssertTrue(##class(%Dictionary.CompiledClass).%ExistsId(cls), n _ ": type " _ wd.type _ " is the class " _ cls)
        if '##class(%Dictionary.CompiledClass).%ExistsId(cls) continue
        if wd.subtype '= "" {
            kill info, subtypes
            do $classmethod(cls, "%GetCatalogInfo", .info, .subtypes)
            set found = 0, k = ""
            for { set k = $order(subtypes(k)) quit:k=""  if $listget(subtypes(k), 1) = wd.subtype set found = 1 }
            do $$$AssertTrue(found, n _ ": subtype " _ wd.subtype _ " is offered by " _ cls)
            if wd.type = "meter" {
                // as meter.%SubTypeToClass (an instance method) maps it
                set mcls = "%ZEN.SVGComponent." _ wd.subtype
                do $$$AssertTrue(##class(%Dictionary.CompiledClass).%ExistsId(mcls), n _ ": meter class " _ mcls _ " exists")
            }
        }
        set ds = wd.dataSource, ext = $piece(ds, ".", $length(ds, "."))
        if ext = "kpi" {
            do $$$AssertTrue(##class(%DeepSee.Utils).%GetKPIClass($piece(ds, ".", 1, $length(ds, ".") - 1)) '= "", n _ ": KPI " _ ds _ " exists")
            continue
        }
        do $$$AssertEquals(ext, "pivot", n _ ": data source " _ ds _ " is a saved pivot or a KPI")
        if ext '= "pivot" continue
        do $$$AssertTrue(##class(%DeepSee.UserLibrary.Utils).%FolderItemExists(ds), n _ ": pivot " _ ds _ " exists")
        set pivot = ##class(%DeepSee.Dashboard.Pivot).%OpenId(..LibraryId(ds))
        if '$isobject(pivot) continue
        do $$$AssertTrue(pivot.pageSize > 0, n _ ": pivot pageSize is positive (0 is a <DIVIDE> in pivotTable %DrawTable): " _ pivot.pageSize)
        set mdx = $select(+pivot.manualMode: pivot.userMDX, 1: pivot.mdx)
        do $$$AssertTrue(mdx '= "", n _ ": the query the viewer runs is not empty (manualMode " _ pivot.manualMode _ ")")
        set rs = ##class(%DeepSee.ResultSet).%New()
        set sc = rs.%PrepareMDX(mdx)
        if $$$ISOK(sc) set sc = rs.%Execute()
        do $$$AssertStatusOK(sc, n _ ": query runs")
        if $$$ISERR(sc) continue
        do $$$AssertTrue(rs.%GetRowCount() >= 1, n _ ": query returns rows")
        do $$$AssertTrue(rs.%GetOrdinalValue(1, 1) '= "", n _ ": first cell has a value: " _ rs.%GetOrdinalValue(1, 1))
        if wd.type = "meter" {
            set caption = "", cols = rs.%GetColumnCount()
            for c = 1:1:cols {
                kill names
                do rs.%GetOrdinalLabel(.names, 1, c)
                set caption(c) = $get(names(1))
            }
            for m = 1:1:wd.dataProperties.Count() {
                set dv = wd.dataProperties.GetAt(m).dataValue, col = 0
                for c = 1:1:cols { if caption(c) = dv set col = c }
                do $$$AssertTrue(col > 0, n _ ": meter value """ _ dv _ """ is a column of " _ ds)
                if col do $$$AssertTrue($isvalidnum(rs.%GetOrdinalValue(1, col)), n _ ": meter value is a number: " _ rs.%GetOrdinalValue(1, col))
            }
        }
    }
}

}
