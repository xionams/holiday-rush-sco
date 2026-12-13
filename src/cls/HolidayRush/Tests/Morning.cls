/// The morning summary payload (API.Morning.Build). The HTTP side and the read-only role are checked in scripts/smoke.sh.
Class HolidayRush.Tests.Morning Extends %UnitTest.TestCase
{

Method OnBeforeAllTests() As %Status
{
    do ..DeleteTestIssues()
    // The stored facts are the independent reference for the supplier and late-sales figures.
    set sc = ##class(HolidayRush.Setup).SetupBI()
    if $$$ISOK(sc) set sc = ##class(HolidayRush.Setup).SetupWarehouse()
    if $$$ISOK(sc) set sc = ##class(HolidayRush.Humidity.Demo).SeedEpisode()
    quit sc
}

Method OnAfterAllTests() As %Status
{
    do ..DeleteTestIssues()
    quit $$$OK
}

ClassMethod DeleteTestIssues()
{
    set rs = ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM SC_Data.Issue WHERE uid %STARTSWITH 'HR-MORNTEST-'")
    if rs.%SQLCODE < 0 throw ##class(%Exception.General).%New("Tests.Morning", rs.%SQLCODE, , rs.%Message)
}

ClassMethod AsOf() As %Date
{
    quit ##class(HolidayRush.Config).BusinessDate()
}

ClassMethod Scalar(pSql As %String, pArgs...) As %String
{
    set rs = ##class(%SQL.Statement).%ExecDirect(, pSql, pArgs...)
    do rs.%Next()
    quit rs.%GetData(1)
}

Method TestEveryTopLevelKeyIsPresent()
{
    set m = ##class(HolidayRush.API.Morning).Build(..AsOf())
    for k = "businessDate", "actions", "atRisk", "useNext", "suppliers", "lateSales", "humidity", "links" {
        do $$$AssertTrue(m.%IsDefined(k), "key " _ k)
    }
    do $$$AssertEquals(m.businessDate, $zdate(..AsOf(), 3), "businessDate")
    do $$$AssertEquals(m.links.dashboard, "/csp/SC/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=HolidayRush/Warehouse.dashboard", "dashboard link")
    do $$$AssertEquals(m.links.%GetTypeOf("issues"), "null", "issues link is null (SCO has no issue page)")
    do $$$AssertEquals(m.lateSales.%IsDefined("oldest"), 1, "lateSales.oldest")
    do $$$AssertEquals(m.humidity.%IsDefined("sourceStatus"), 1, "humidity.sourceStatus")
}

Method TestAtRiskWindowLimitAndNames()
{
    set list = ##class(HolidayRush.API.Morning).Build(..AsOf()).atRisk
    do $$$AssertTrue((list.%Size() > 0) && (list.%Size() '> 10), "1..10 lots: " _ list.%Size())
    set it = list.%GetIterator(), prev = ""
    while it.%GetNext(, .r) {
        do $$$AssertTrue((r.daysToExpiry > 0) && (r.daysToExpiry '> 21), r.lotId _ " daysToExpiry " _ r.daysToExpiry)
        do $$$AssertTrue(r.itemName '= "", r.lotId _ " has an item name")
        do $$$AssertTrue(r.daysToExpiry '< prev, "ordered by expiry")
        do $$$AssertEquals(r.daysToExpiry, $zdateh(r.expiry, 3) - ..AsOf(), "days match expiry")
        set prev = r.daysToExpiry
    }
}

/// The at-risk totals cover every lot in the window, not only the 10 listed; checked against SQL.
Method TestAtRiskTotalsMatchSql()
{
    for asOf = ..AsOf(), ..AsOf() - 10 {
        set m = ##class(HolidayRush.API.Morning).Build(asOf), t = m.atRiskTotal
        set from = $zdate(asOf + 1, 3) _ " 00:00:00", to = $zdate(asOf + 22, 3) _ " 00:00:00", soon = $zdate(asOf + 4, 3) _ " 00:00:00"
        set sql = "SELECT COUNT(*), SUM(quantity), MAX(expirationDate) FROM SC_Data.ProductInventory WHERE quantity > 0 AND expirationDate >= ? AND expirationDate < ?"
        set rs = ##class(%SQL.Statement).%ExecDirect(, sql, from, to)
        do rs.%Next()
        do $$$AssertEquals(t.lots, rs.%GetData(1), $zdate(asOf, 3) _ " lots in the 3-week window")
        do $$$AssertEquals(t.units, +rs.%GetData(2), $zdate(asOf, 3) _ " units in the 3-week window")
        set rs = ##class(%SQL.Statement).%ExecDirect(, sql, from, soon)
        do rs.%Next()
        do $$$AssertEquals(t.within3Days.lots, rs.%GetData(1), $zdate(asOf, 3) _ " lots within 3 days")
        do $$$AssertEquals(t.within3Days.units, +rs.%GetData(2), $zdate(asOf, 3) _ " units within 3 days")
        do $$$AssertEquals(t.within3Days.lastExpiry, $select(rs.%GetData(1): $extract(rs.%GetData(3), 1, 10), 1: ""), $zdate(asOf, 3) _ " last expiry within 3 days")
        do $$$AssertTrue(t.lots '< m.atRisk.%Size(), "total is at least the listed lots")
        // useNext: one item per item with a pickable lot
        set items = 0, names = ##class(HolidayRush.Data.Access).ItemNames(), it = names.%GetIterator()
        while it.%GetNext(.item) {
            if ##class(HolidayRush.Lots.Rule).Pick(##class(HolidayRush.Data.Access).LotsForItem(item), asOf).lot '= "" set items = items + 1
        }
        do $$$AssertEquals(m.useNextTotal, items, $zdate(asOf, 3) _ " items with a lot to use next")
    }
    do $$$AssertTrue(##class(HolidayRush.API.Morning).Build(..AsOf()).atRiskTotal.lots > 10, "more lots at risk than the list shows")
}

Method TestUseNextIsOneSafeLotPerItemEarliestFirst()
{
    set list = ##class(HolidayRush.API.Morning).Build(..AsOf()).useNext
    do $$$AssertTrue((list.%Size() > 0) && (list.%Size() '> 10), "1..10 items: " _ list.%Size())
    set it = list.%GetIterator(), prev = ""
    while it.%GetNext(, .r) {
        do $$$AssertEquals($data(seen(r.itemId)), 0, r.itemId _ " appears once")
        set seen(r.itemId) = ""
        do $$$AssertTrue(r.daysToExpiry > 21, r.itemId _ " lot is beyond the window: " _ r.daysToExpiry)
        do $$$AssertTrue(r.daysToExpiry '< prev, "ordered by expiry")
        set prev = r.daysToExpiry
        set pick = ##class(HolidayRush.Lots.Rule).Pick(##class(HolidayRush.Data.Access).LotsForItem(r.itemId), ..AsOf())
        do $$$AssertEquals(r.lotId, pick.lot.lotId, r.itemId _ " lot is the rule's pick")
    }
}

Method TestSuppliersSortedAndMatchTheFacts()
{
    set list = ##class(HolidayRush.API.Morning).Build(..AsOf()).suppliers
    do $$$AssertEquals(list.%Size(), ..Scalar("SELECT COUNT(DISTINCT SupplierId) FROM HolidayRush_Facts.POLine"), "all suppliers")
    set it = list.%GetIterator(), prev = -1
    while it.%GetNext(, .s) {
        do $$$AssertTrue(s.onTimePct '< prev, "ascending: " _ s.onTimePct)
        set prev = s.onTimePct
        set onTime = ..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.POLine WHERE SupplierId = ? AND IsOnTime = 1", s.supplierId)
        set counted = ..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.POLine WHERE SupplierId = ? AND IsCounted = 1", s.supplierId)
        do $$$AssertTrue($zabs(s.onTimePct - (100 * onTime / counted)) < 0.06, s.supplierId _ " on-time " _ s.onTimePct)
        do $$$AssertEquals(s.overduePoLines, ..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.POLine WHERE SupplierId = ? AND Status = 'openLate'", s.supplierId), s.supplierId _ " overdue lines")
        do $$$AssertEquals(s.status, $select(s.onTimePct >= 90: "green", s.onTimePct >= 75: "amber", 1: "red"), s.supplierId _ " status")
        do $$$AssertTrue(s.name '= "", s.supplierId _ " has a name")
    }
}

Method TestLateSalesMatchTheFacts()
{
    set ls = ##class(HolidayRush.API.Morning).Build(..AsOf()).lateSales
    set late = ..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.SOLine WHERE IsLate = 1")
    set counted = ..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.SOLine WHERE IsCounted = 1")
    do $$$AssertEquals(ls.count, late, "late count")
    do $$$AssertTrue($zabs(ls.pct - (100 * late / counted)) < 0.06, "pct " _ ls.pct)
    do $$$AssertEquals(ls.oldest.%Size(), 5, "five oldest")
    // Lines still open past their date come first (most days late first), then lines shipped late.
    set it = ls.oldest.%GetIterator(), prev = "", prevStatus = "openLate"
    while it.%GetNext(, .r) {
        do $$$AssertTrue(r.daysLate > 0, "late " _ r.daysLate)
        do $$$AssertTrue((r.status = "openLate") || (r.status = "late"), "status " _ r.status)
        do $$$AssertTrue('((prevStatus = "late") && (r.status = "openLate")), "openLate before late")
        if (prev '= "") && (r.status = prevStatus) do $$$AssertTrue(r.daysLate '> prev, "most days late first")
        set prev = r.daysLate, prevStatus = r.status
    }
    set openLate = ..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.SOLine WHERE Status = 'openLate'")
    do $$$AssertTrue(openLate > 0, "the business date has open late lines: " _ openLate)
    do $$$AssertEquals(ls.oldest.%Get(0).status, "openLate", "first is still open")
    do $$$AssertEquals(ls.oldest.%Get(0).daysLate, ..Scalar("SELECT MAX(DaysLate) FROM HolidayRush_Facts.SOLine WHERE Status = 'openLate'"), "worst open line")
}

/// Any asOf is computed in memory: the stored facts are neither read nor changed.
Method TestOtherAsOfDoesNotTouchTheFacts()
{
    set po = ..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.POLine WHERE Status = 'openLate'")
    set so = ..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.SOLine WHERE IsLate = 1")
    set later = ##class(HolidayRush.API.Morning).Build(..AsOf() + 30)
    do $$$AssertEquals(later.businessDate, $zdate(..AsOf() + 30, 3), "echoes asOf")
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.POLine WHERE Status = 'openLate'"), po, "PO facts unchanged")
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM HolidayRush_Facts.SOLine WHERE IsLate = 1"), so, "SO facts unchanged")
    do $$$AssertTrue(later.lateSales.count > ##class(HolidayRush.API.Morning).Build(..AsOf()).lateSales.count, "30 days later more lines are late")
    do $$$AssertEquals(##class(HolidayRush.API.Morning).Build(..AsOf() - 3000).suppliers.%Size() > 0, 1, "far past still answers")
}

Method TestHumidityHasTheDemoWarehouse()
{
    set h = ##class(HolidayRush.API.Morning).Build(..AsOf()).humidity
    do $$$AssertTrue(h.warehouses.%Size() > 0, "warehouses present after the demo seed")
    do $$$AssertTrue(h.sourceStatus '= "", "sourceStatus never empty")
    set it = h.warehouses.%GetIterator()
    while it.%GetNext(, .w) {
        do $$$AssertTrue((w.source = "live") || (w.source = "demo"), "source " _ w.source)
        do $$$AssertEquals(w.threshold, 70, "threshold")
        do $$$AssertTrue($match(w.readAt, "^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$"), "readAt ISO UTC: " _ w.readAt)
        do $$$AssertTrue((w.trend24h.%Size() > 0) && (w.trend24h.%Size() '> 25), "hourly trend: " _ w.trend24h.%Size())
        do $$$AssertEquals(w.trend24h.%Get(w.trend24h.%Size() - 1).at, w.readAt, "trend ends at the latest reading")
        do $$$AssertEquals(w.%GetTypeOf("openEpisode"), "boolean", "openEpisode is boolean")
        // The Embedded Python forecast over the same stream; null only when there is too little data.
        do $$$AssertTrue($lf($lb("object", "null"), w.%GetTypeOf("trend")), "trend is an object or null: " _ w.%GetTypeOf("trend"))
        set expect = ##class(HolidayRush.Humidity.Trend).ForStream(w.warehouseId, w.source, $translate($extract(w.readAt, 1, 19), "T", " "), w.openEpisode)
        do $$$AssertEquals($select($isobject(w.trend): w.trend.%ToJSON(), 1: ""), $select($isobject(expect): expect.%ToJSON(), 1: ""), "trend = Trend.ForStream of the stream shown")
    }
}

/// The live stream takes over only once it can give a forecast (2 readings spanning 30 minutes within 3 hours, the
/// rule of Humidity.Trend); before that the demo stream shows, with its forecast. Uses its own test warehouse.
Method TestLiveTakesOverOnceItHasATrend()
{
    set wh = ##class(HolidayRush.Tests.Humidity).#WH, r = "HolidayRush.Humidity.Rule"
    do ##class(HolidayRush.Tests.Humidity).Clean()
    try {
        for h = 1, 2, 3 { do $classmethod(r, "Evaluate", wh, 60 + h, ##class(HolidayRush.Tests.Humidity).At(h), 1) }
        do $classmethod(r, "Evaluate", wh, 55, "2026-12-01 10:00:00", 0)
        set w = ..WarehouseRow(wh)
        do $$$AssertEquals(w.source, "demo", "one live reading: the demo stream still shows")
        do $$$AssertTrue($isobject(w.trend), "with the demo forecast")
        do $$$AssertTrue(##class(HolidayRush.Humidity.Trend).HasEnoughData(wh, "demo", ##class(HolidayRush.Tests.Humidity).At(3)), "demo has enough data")
        do $$$AssertTrue('##class(HolidayRush.Humidity.Trend).HasEnoughData(wh, "live", "2026-12-01 10:00:00"), "one live reading is not enough")
        do $classmethod(r, "Evaluate", wh, 56, "2026-12-01 10:15:00", 0)
        do $$$AssertEquals(..WarehouseRow(wh).source, "demo", "live readings 15 minutes apart: still demo")
        do $classmethod(r, "Evaluate", wh, 57, "2026-12-01 10:30:00", 0)
        set w = ..WarehouseRow(wh)
        do $$$AssertEquals(w.source, "live", "live readings spanning 30 minutes: live shows")
        do $$$AssertEquals(w.rh, 57, "latest live reading")
        do $$$AssertEquals(w.trend.ratePerHour, 4, "live forecast: 55, 56, 57 over 30 minutes")
    } catch ex {
        do $$$AssertStatusOK(ex.AsStatus(), "no exception")
    }
    do ##class(HolidayRush.Tests.Humidity).Clean()
}

/// The /morning humidity row of one warehouse, or "".
ClassMethod WarehouseRow(pWarehouseId As %String) As %DynamicObject
{
    set it = ##class(HolidayRush.API.Morning).Humidity().warehouses.%GetIterator()
    while it.%GetNext(, .w) { if w.warehouseId = pWarehouseId return w }
    quit ""
}

/// With no live reading the demo stream shows: the seeded demo episode is open.
Method TestDemoEpisodeIsOpenWhenNoLiveReading()
{
    if ..Scalar("SELECT COUNT(*) FROM HolidayRush_Humidity.Reading WHERE Source = 'live'") > 0 {
        do $$$LogMessage("live readings exist; demo fallback not exercised")
        quit
    }
    set w = ##class(HolidayRush.API.Morning).Build(..AsOf()).humidity.warehouses.%Get(0)
    do $$$AssertEquals(w.source, "demo", "demo stream")
    do $$$AssertEquals(w.openEpisode, 1, "open episode")
}

Method TestActionsAreOpenIssuesBySeverityThenNewest()
{
    for i = 1:1:3 {
        set o = ##class(SC.Data.Issue).%New()
        set o.uid = "HR-MORNTEST-" _ i, o.description = "Morning test " _ i, o.triggerType = "API"
        set o.severity = $case(i, 1: 3, 2: 2, : 1)
        do $$$AssertStatusOK(o.%Save(), "issue " _ i)
    }
    set closed = ##class(SC.Data.Issue).%New()
    set closed.uid = "HR-MORNTEST-4", closed.description = "closed one", closed.triggerType = "API", closed.severity = 3, closed.status = "closed"
    do $$$AssertStatusOK(closed.%Save(), "closed issue")
    set list = ##class(HolidayRush.API.Morning).Build(..AsOf()).actions
    do $$$AssertEquals(list.%Size(), ..Scalar("SELECT COUNT(*) FROM SC_Data.Issue WHERE status = 'open'"), "every open issue, no closed one")
    set it = list.%GetIterator(), rank = $listbuild("high", "medium", "low"), prev = 0
    while it.%GetNext(, .a) {
        set r = $listfind(rank, a.severity)
        do $$$AssertTrue(r '< prev, "severity descending at " _ a.issueId)
        if r > prev set prev = r, prevAt = ""
        if prevAt '= "" do $$$AssertTrue(a.createdAt '> prevAt, "newest first within " _ a.severity)
        set prevAt = a.createdAt
        do $$$AssertTrue($match(a.createdAt, "^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$"), "createdAt ISO UTC: " _ a.createdAt)
        do $$$AssertEquals(a.link, "/api/holidayrush/v1/issues/" _ a.issueId, "link")
        set seen(a.issueId) = a.severity
    }
    do $$$AssertEquals(seen("HR-MORNTEST-1"), "high", "severity 3")
    do $$$AssertEquals(seen("HR-MORNTEST-2"), "medium", "severity 2")
    do $$$AssertEquals(seen("HR-MORNTEST-3"), "low", "severity 1")
    do $$$AssertEquals($data(seen("HR-MORNTEST-4")), 0, "closed issue is not an action")
    set one = ##class(HolidayRush.Data.Access).Issue("HR-MORNTEST-2")
    do $$$AssertEquals(one.title, "Morning test 2", "issue route reads it")
    do $$$AssertEquals(##class(HolidayRush.Data.Access).Issue("hr-morntest-2"), "", "uids are case-sensitive")
}

}
