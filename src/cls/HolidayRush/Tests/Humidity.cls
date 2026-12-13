/// Humidity alerts: rule, episodes, SCO issues, demo episode, KPI, poll failure. No test touches the internet.
Class HolidayRush.Tests.Humidity Extends %UnitTest.TestCase
{

Parameter WH = "HR-TEST-WH";

/// A second test warehouse, for ClearLive with a warehouse.
Parameter WH2 = "HR-TEST-WH2";

Method OnBeforeOneTest(testname As %String) As %Status
{
    kill ^||hrSaved
    merge ^||hrSaved = ^HolidayRush.Config
    do ..Clean()
    quit $$$OK
}

Method OnAfterOneTest(testname As %String) As %Status
{
    do ..Clean()
    kill ^HolidayRush.Config
    merge ^HolidayRush.Config = ^||hrSaved
    kill ^||hrSaved
    quit $$$OK
}

/// Removes the test warehouses' readings, episodes and issues (the demo episode is left alone).
ClassMethod Clean()
{
    for wh = ..#WH, ..#WH2 {
        set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT IssueId FROM HolidayRush_Humidity.Episode WHERE WarehouseId = ?", wh)
        while rs.%Next() { do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM SC_Data.Issue WHERE uid = ?", rs.%GetData(1)) }
        do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM HolidayRush_Humidity.Episode WHERE WarehouseId = ?", wh)
        do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM HolidayRush_Humidity.Reading WHERE WarehouseId = ?", wh)
    }
}

ClassMethod At(pHour As %Integer) As %TimeStamp
{
    quit "2026-12-01 " _ $translate($justify(pHour, 2), " ", "0") _ ":00:00"
}

ClassMethod Feed(pHour As %Integer, pRH As %Numeric) As %String
{
    quit ##class(HolidayRush.Humidity.Rule).Evaluate(..#WH, pRH, ..At(pHour), 0)
}

/// One column of an SC issue, read by SQL (an issue object opened earlier in the process is cached).
ClassMethod Issue(pUid As %String, pColumn As %String) As %String
{
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT " _ pColumn _ " FROM SC_Data.Issue WHERE uid = ?", pUid)
    quit $select(rs.%Next(): rs.%GetData(1), 1: "")
}

ClassMethod Count(pSql As %String, pArgs...) As %Integer
{
    set rs = ##class(%SQL.Statement).%ExecDirect(, pSql, pArgs...)
    do rs.%Next()
    quit rs.%GetData(1)
}

/// 75 none; 75 open; 78 none (no duplicate); 66 none; 64 close.
Method TestEpisodeLifecycle()
{
    do $$$AssertEquals(..Feed(1, 75), "none", "first reading above 70 does nothing")
    do $$$AssertEquals(..Feed(2, 75), "open", "second consecutive reading above 70 opens")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Episode WHERE WarehouseId = ? AND ClosedAt IS NULL", ..#WH), 1, "one open episode")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE impactedObjectId = ? AND status = 'open'", ..#WH), 1, "one open issue")
    do $$$AssertEquals(..Feed(3, 78), "none", "third reading does not open a second episode")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE impactedObjectId = ?", ..#WH), 1, "still one issue")
    do $$$AssertEquals(..Feed(4, 66), "none", "66 is not below 65")
    do $$$AssertEquals(..Feed(5, 64), "close", "64 closes")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Episode WHERE WarehouseId = ? AND ClosedAt IS NULL", ..#WH), 0, "no open episode")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE impactedObjectId = ? AND status = 'closed'", ..#WH), 1, "issue closed")
    do $$$AssertEquals(..Feed(6, 50), "none", "nothing to close")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Reading WHERE WarehouseId = ?", ..#WH), 6, "every reading stored")
}

Method TestIssueFields()
{
    do ..Feed(1, 72), ..Feed(2, 83)
    set ep = ##class(HolidayRush.Humidity.Episode).OpenFor(..#WH, 0)
    do $$$AssertEquals(ep.PeakRH, 83, "peak")
    set id = ep.IssueId
    do $$$AssertEquals(..Issue(id, "description"), "High humidity at " _ ..#WH, "description (unknown warehouse falls back to its id)")
    do $$$AssertEquals(..Issue(id, "triggerType"), "externalEvent", "trigger type")
    do $$$AssertEquals(..Issue(id, "impactedObjectType"), "Location", "impacted type")
    do $$$AssertEquals(..Issue(id, "impactedObjectId"), ..#WH, "impacted id")
    do $$$AssertEquals(..Issue(id, "severity"), 3, "peak 80 or more is high")
    do $$$AssertEquals(..Issue(id, "source"), "open-meteo", "live source")
    do $$$AssertTrue(..Issue(id, "issueData") [ "Peak RH 83%", "issue data has the peak")
    do $$$AssertTrue(..Issue(id, "issueData") [ "Move humidity-sensitive items (chocolate, cookies, paper packaging) to a dry zone and check them", "issue data has the action")
    do ..Feed(3, 40)
    do $$$AssertEquals(..Issue(id, "status"), "closed", "closed")
    do $$$AssertEquals(..Issue(id, "resolutionNote"), "Humidity back to 40% (below 65%)", "closing comment")
}

Method TestMediumSeverityAndPeakUpgrade()
{
    do ..Feed(1, 71), ..Feed(2, 74)
    set ep = ##class(HolidayRush.Humidity.Episode).OpenFor(..#WH, 0)
    do $$$AssertEquals(..Issue(ep.IssueId, "severity"), 2, "peak below 80 is medium")
    do ..Feed(3, 85)
    do $$$AssertEquals(..Issue(ep.IssueId, "severity"), 3, "issue follows the peak")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE impactedObjectId = ?", ..#WH), 1, "still one issue")
}

/// A repeated poll within the same Open-Meteo interval is a no-op; a late older reading decides nothing.
Method TestRepeatedAndOutOfOrderReadings()
{
    do ..Feed(1, 75), ..Feed(2, 75)
    do $$$AssertEquals(..Feed(2, 75), "none", "same reading again")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Reading WHERE WarehouseId = ?", ..#WH), 2, "stored once")
    do $$$AssertEquals(..Feed(0, 10), "none", "an older low reading does not close")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Episode WHERE WarehouseId = ? AND ClosedAt IS NULL", ..#WH), 1, "episode still open")
}

/// Demo and live are separate streams.
Method TestDemoAndLiveAreSeparate()
{
    do ##class(HolidayRush.Humidity.Rule).Evaluate(..#WH, 90, ..At(1), 1)
    do $$$AssertEquals(##class(HolidayRush.Humidity.Rule).Evaluate(..#WH, 90, ..At(2), 1), "open", "demo episode opens")
    do $$$AssertEquals(..Feed(3, 10), "none", "a live low reading does not close the demo episode")
    do $$$AssertTrue($isobject(##class(HolidayRush.Humidity.Episode).OpenFor(..#WH, 1)), "demo episode still open")
    do $$$AssertEquals(..Feed(4, 80), "none", "one live reading above 70 does not open (the demo readings are not live)")
    do $$$AssertEquals(..Issue(##class(HolidayRush.Humidity.Episode).OpenFor(..#WH, 1).IssueId, "source"), "demo", "demo issue is marked demo")
}

Method TestSeedEpisodeIsIdempotent()
{
    do $$$AssertStatusOK(##class(HolidayRush.Humidity.Demo).SeedEpisode(), "seed")
    do $$$AssertStatusOK(##class(HolidayRush.Humidity.Demo).SeedEpisode(), "seed again")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Episode WHERE IsDemo = 1 AND ClosedAt IS NULL"), 1, "exactly one open demo episode")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Reading WHERE Source = 'demo'"), 168, "a week of demo readings (data/humid-week.csv)")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE source = 'demo' AND status = 'open'"), 1, "exactly one open demo issue")
    set ep = ##class(HolidayRush.Humidity.Episode).OpenFor("LOC-WARE-001", 1)
    do $$$AssertEquals(ep.PeakRH, 86, "peak of the open demo episode")
    do $$$AssertEquals(..Issue(ep.IssueId, "severity"), 3, "demo issue is high")
}

/// Force replays: the old demo issue is closed, the old episodes and readings are replaced by one new set.
Method TestSeedEpisodeForceReplays()
{
    do $$$AssertStatusOK(##class(HolidayRush.Humidity.Demo).SeedEpisode(), "seed")
    set old = ##class(HolidayRush.Humidity.Episode).OpenFor("LOC-WARE-001", 1).IssueId
    do $$$AssertStatusOK(##class(HolidayRush.Humidity.Demo).SeedEpisode(1), "force")
    do $$$AssertEquals(..Issue(old, "status"), "closed", "old demo issue closed")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Episode WHERE IsDemo = 1 AND ClosedAt IS NULL"), 1, "one open demo episode")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Reading WHERE Source = 'demo'"), 168, "a week of demo readings")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE source = 'demo' AND status = 'open'"), 1, "one open demo issue")
}

/// A failing issue close must never orphan the issue: the episode stays open and a later low reading closes both.
Method TestFailedCloseKeepsEpisodeRetryable()
{
    do ..Feed(1, 75), ..Feed(2, 77)
    set id = ##class(HolidayRush.Humidity.Episode).OpenFor(..#WH, 0).IssueId
    do ##class(HolidayRush.Config).Set("humidity.test.failClose", 1)
    set res = ##class(HolidayRush.Humidity.Rule).Evaluate(..#WH, 50, ..At(3), 0, .sc)
    do $$$AssertEquals(res, "none", "no close reported")
    do $$$AssertStatusNotOK(sc, "the failure is reported")
    do $$$AssertTrue($isobject(##class(HolidayRush.Humidity.Episode).OpenFor(..#WH, 0)), "episode still open")
    do $$$AssertEquals(..Issue(id, "status"), "open", "issue still open")
    do ##class(HolidayRush.Config).Set("humidity.test.failClose", 0)
    set res = ##class(HolidayRush.Humidity.Rule).Evaluate(..#WH, 50, ..At(4), 0, .sc)
    do $$$AssertEquals(res, "close", "the next low reading closes")
    do $$$AssertStatusOK(sc, "no error")
    do $$$AssertEquals(..Issue(id, "status"), "closed", "issue closed")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Episode WHERE WarehouseId = ? AND ClosedAt IS NULL", ..#WH), 0, "episode closed")
}

/// A force replay whose old issue cannot be closed returns an error, deletes nothing, and leaves one open demo issue.
Method TestForceReplayWithFailingCloseKeepsOneOpenDemoIssue()
{
    do $$$AssertStatusOK(##class(HolidayRush.Humidity.Demo).SeedEpisode(), "seed")
    set old = ##class(HolidayRush.Humidity.Episode).OpenFor("LOC-WARE-001", 1).IssueId
    do ##class(HolidayRush.Config).Set("humidity.test.failClose", 1)
    do $$$AssertStatusNotOK(##class(HolidayRush.Humidity.Demo).SeedEpisode(1), "force fails")
    do ##class(HolidayRush.Config).Set("humidity.test.failClose", 0)
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE source = 'demo' AND status = 'open'"), 1, "exactly one open demo issue")
    do $$$AssertEquals(..Issue(old, "status"), "open", "the old issue is still the open one")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Episode WHERE IsDemo = 1 AND ClosedAt IS NULL"), 1, "its episode is kept")
    do $$$AssertStatusOK(##class(HolidayRush.Humidity.Demo).SeedEpisode(1), "force works once closing works")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE source = 'demo' AND status = 'open'"), 1, "one open demo issue after replay")
}

/// An unreachable host: error status, no exception, sourceStatus unavailable, no readings added.
Method TestUnreachableSource()
{
    do ##class(HolidayRush.Config).Set("humidity.baseUrl", "https://127.0.0.1:9")
    set before = ..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Reading")
    set sc = ##class(HolidayRush.Humidity.OpenMeteo).Current(40.26, -76.79, .rh, .at)
    do $$$AssertStatusNotOK(sc, "Current fails")
    do $$$AssertEquals(rh, "", "no RH")
    set sc = ##class(HolidayRush.Humidity.PollService).PollOnce()
    do $$$AssertStatusNotOK(sc, "poll reports the failure")
    do $$$AssertEquals(##class(HolidayRush.Config).Get("humidity.sourceStatus"), "unavailable", "sourceStatus")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Reading"), before, "nothing stored")
}

/// A reachable host that answers with garbage is also just an error status.
Method TestMalformedAnswer()
{
    do ##class(HolidayRush.Config).Set("humidity.baseUrl", "http://127.0.0.1:52773/csp/sys/nope")
    do $$$AssertStatusNotOK(##class(HolidayRush.Humidity.OpenMeteo).Current(40.26, -76.79, .rh, .at), "non-JSON/404 answer")
}

/// Timestamp arithmetic crosses day boundaries both ways.
Method TestShift()
{
    set r = "HolidayRush.Humidity.Reading"
    do $$$AssertEquals($classmethod(r, "Shift", "2026-12-03 20:06:02", -86400), "2026-12-02 20:06:02", "minus a day")
    do $$$AssertEquals($classmethod(r, "Shift", "2026-12-03 01:00:00", -7200), "2026-12-02 23:00:00", "minus two hours over midnight")
    do $$$AssertEquals($classmethod(r, "Shift", "2026-12-31 23:00:00", 7200), "2027-01-01 01:00:00", "plus two hours over year end")
}

/// The KPI: registered once, current RH per warehouse through SCO's KPI API, hours above 70 in the cube.
Method TestKpi()
{
    do $$$AssertStatusOK(##class(HolidayRush.BI.HumidityKPI).Register(), "register")
    do $$$AssertStatusOK(##class(HolidayRush.BI.HumidityKPI).Register(), "register again")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Core_Analytics_KPI.KpiDefinition WHERE name = 'HolidayRushHumidity'"), 1, "exactly one KPI")
    do ..Feed(1, 75), ..Feed(2, 77), ..Feed(3, 60)
    do $$$AssertStatusOK(##class(HolidayRush.BI.HumidityKPI).Refresh(), "refresh")
    if '$isobject($get(%response)) set %response = ##class(%CSP.Response).%New()
    if '$isobject($get(%request)) set %request = ##class(%CSP.Request).%New()
    do %request.Set("expandDimension", "warehouse")
    set val = ##class(SC.Core.API.KPI.KpiApiImpl).GetKpiValue("HolidayRushHumidity")
    set it = val.values.%GetIterator(), found = 0
    while it.%GetNext(.k, .v) { if v.label = ..#WH set found = 1, cur = v.value }
    kill %request
    do $$$AssertTrue(found, "test warehouse in the KPI values")
    do $$$AssertEquals(+$get(cur), 60, "KPI value is the newest reading")
    // 2 readings above 70 at 0.25 h each
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT SUM(RecentHoursAbove70) FROM HolidayRush_Humidity.Reading WHERE WarehouseId = ?", ..#WH)
    do rs.%Next()
    do $$$AssertEquals(rs.%GetData(1), 0.5, "hours above 70")
}

/// The end of the image build leaves no live data: no live reading, episode or issue, and no source status.
/// The demo stream stays.
/// ClearLive with a warehouse removes that warehouse's live readings, episodes and Open-Meteo issues and nothing else:
/// the second test warehouse, every other warehouse (LOC-WARE-001 included), the demo stream and the source status stay.
/// It never runs unscoped here, so the test suite leaves the instance's live data alone.
Method TestClearLiveForOneWarehouse()
{
    do ..Feed(1, 75), ..Feed(2, 76)
    do ##class(HolidayRush.Humidity.Rule).Evaluate(..#WH2, 75, ..At(1), 0), ##class(HolidayRush.Humidity.Rule).Evaluate(..#WH2, 77, ..At(2), 0)
    for wh = ..#WH, ..#WH2 {
        do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Episode WHERE IsDemo = 0 AND WarehouseId = ?", wh), 1, wh _ ": a live episode")
        do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE source = 'open-meteo' AND impactedObjectId = ?", wh), 1, wh _ ": a live issue")
        do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Reading WHERE Source = 'live' AND WarehouseId = ?", wh), 2, wh _ ": two live readings")
    }
    do ##class(HolidayRush.Config).Set("humidity.sourceStatus", "ok")
    do ##class(HolidayRush.Config).Set("humidity.lastPoll", "2026-12-01 02:00:00")
    set others = ..OtherLive()
    set demoReadings = ..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Reading WHERE Source = 'demo'")
    set demoIssues = ..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE source = 'demo' AND status = 'open'")
    do $$$AssertStatusOK(##class(HolidayRush.Setup).ClearLive(0, ..#WH), "ClearLive for " _ ..#WH)
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Reading WHERE WarehouseId = ?", ..#WH), 0, "no reading left for " _ ..#WH)
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Episode WHERE WarehouseId = ?", ..#WH), 0, "no episode left for " _ ..#WH)
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE impactedObjectId = ?", ..#WH), 0, "no issue left for " _ ..#WH)
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Reading WHERE WarehouseId = ?", ..#WH2), 2, ..#WH2 _ " readings kept")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Episode WHERE WarehouseId = ?", ..#WH2), 1, ..#WH2 _ " episode kept")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE impactedObjectId = ?", ..#WH2), 1, ..#WH2 _ " issue kept")
    do $$$AssertEquals(..OtherLive(), others, "live data of every other warehouse unchanged: " _ others)
    do $$$AssertEquals(##class(HolidayRush.Config).Get("humidity.sourceStatus"), "ok", "sourceStatus kept")
    do $$$AssertEquals(##class(HolidayRush.Config).Get("humidity.lastPoll"), "2026-12-01 02:00:00", "lastPoll kept")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Reading WHERE Source = 'demo'"), demoReadings, "demo readings kept")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE source = 'demo' AND status = 'open'"), demoIssues, "demo issue kept")
}

/// Live readings, live episodes and Open-Meteo issues outside the two test warehouses, as "readings/episodes/issues".
ClassMethod OtherLive() As %String
{
    set r = ..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Reading WHERE Source = 'live' AND WarehouseId NOT IN (?, ?)", ..#WH, ..#WH2)
    set e = ..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Episode WHERE IsDemo = 0 AND WarehouseId NOT IN (?, ?)", ..#WH, ..#WH2)
    set i = ..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE source = 'open-meteo' AND impactedObjectId NOT IN (?, ?)", ..#WH, ..#WH2)
    quit r _ "/" _ e _ "/" _ i
}

/// The poll host is in SCO's production, once, enabled, interval 600.
Method TestProductionItem()
{
    do $$$AssertStatusOK(##class(HolidayRush.Humidity.ProductionItem).Add(), "add")
    do $$$AssertStatusOK(##class(HolidayRush.Humidity.ProductionItem).Add(), "add again")
    set prod = ##class(Ens.Config.Production).%OpenId("SC.Core.BP.SCDefaultProduction"), n = 0
    for i = 1:1:prod.Items.Count() {
        set item = prod.Items.GetAt(i)
        if item.ClassName = "HolidayRush.Humidity.PollService" {
            set n = n + 1
            do $$$AssertEquals(item.Name, "HolidayRush Humidity Poll", "item name")
            do $$$AssertEquals(item.Enabled, 1, "enabled")
            for j = 1:1:item.Settings.Count() { if item.Settings.GetAt(j).Name = "CallInterval" set ci = item.Settings.GetAt(j).Value }
            do $$$AssertEquals($get(ci), 600, "CallInterval")
        }
    }
    do $$$AssertEquals(n, 1, "exactly one item")
}

}
