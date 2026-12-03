/// The demo episode: hourly readings that rise past 80 and stay high, so one episode and one SCO issue are
/// open for the morning screen. Timestamps are UTC, now-6h ... now-1h, from demo-episode.json.
Class HolidayRush.Humidity.Demo
{

Parameter FILE = "/opt/holidayrush/src/cls/HolidayRush/Humidity/demo-episode.json";

/// Does nothing if a demo episode exists. pForce replays it: the old demo issue is closed and the old demo
/// episode and readings are deleted first.
ClassMethod SeedEpisode(pForce As %Boolean = 0) As %Status
{
    set sc = $$$OK
    try {
        set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID FROM HolidayRush_Humidity.Episode WHERE IsDemo = 1")
        set exists = 0
        while rs.%Next() {
            set exists = 1
            if pForce {
                // Close the old issue first; an episode whose issue did not close is kept, never orphaned.
                set ep = ##class(HolidayRush.Humidity.Episode).%OpenId(rs.%GetData(1))
                set closeSc = ##class(HolidayRush.Issues).ResolveHumidity(ep)
                if $$$ISERR(closeSc) set sc = closeSc
            }
        }
        if exists, 'pForce quit
        if $$$ISERR(sc) quit
        if pForce {
            &sql(DELETE FROM HolidayRush_Humidity.Episode WHERE IsDemo = 1)
            if SQLCODE < 0 set sc = $$$ERROR($$$GeneralError, "Deleting the demo episode: SQLCODE " _ SQLCODE) quit
            &sql(DELETE FROM HolidayRush_Humidity.Reading WHERE Source = 'demo')
            if SQLCODE < 0 set sc = $$$ERROR($$$GeneralError, "Deleting the demo readings: SQLCODE " _ SQLCODE) quit
        }
        set stream = ##class(%Stream.FileCharacter).%New()
        set sc = stream.LinkToFile(..#FILE)
        if $$$ISERR(sc) quit
        set readings = {}.%FromJSON(stream), wh = ##class(HolidayRush.Humidity.OpenMeteo).Sites().%Get(0).warehouseId
        set now = ##class(HolidayRush.Humidity.Reading).NowUtc(), it = readings.%GetIterator()
        while it.%GetNext(, .r) {
            set at = ##class(HolidayRush.Humidity.Reading).Shift(now, -r.hoursAgo * 3600)
            do ##class(HolidayRush.Humidity.Rule).Evaluate(wh, r.rh, at, 1, .evalSc)
            if $$$ISERR(evalSc), $$$ISOK(sc) set sc = evalSc
        }
        // The result must be one open demo episode with an open issue.
        set ep = ##class(HolidayRush.Humidity.Episode).OpenFor(wh, 1)
        if '$isobject(ep) || (##class(HolidayRush.Issues).Status(ep.IssueId) '= "open") {
            if $$$ISOK(sc) set sc = $$$ERROR($$$GeneralError, "Demo episode was seeded without an open episode and issue")
        }
        set refreshSc = ##class(HolidayRush.BI.HumidityKPI).Refresh()
        if $$$ISERR(refreshSc), $$$ISOK(sc) set sc = refreshSc
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

}
