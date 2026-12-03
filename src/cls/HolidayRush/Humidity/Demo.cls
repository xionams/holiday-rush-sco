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
                set ep = ##class(HolidayRush.Humidity.Episode).%OpenId(rs.%GetData(1))
                do ##class(HolidayRush.Issues).ResolveHumidity(ep)
            }
        }
        if exists, 'pForce quit
        if pForce {
            &sql(DELETE FROM HolidayRush_Humidity.Episode WHERE IsDemo = 1)
            &sql(DELETE FROM HolidayRush_Humidity.Reading WHERE Source = 'demo')
        }
        set stream = ##class(%Stream.FileCharacter).%New()
        set sc = stream.LinkToFile(..#FILE)
        if $$$ISERR(sc) quit
        set readings = {}.%FromJSON(stream), wh = ##class(HolidayRush.Humidity.OpenMeteo).Sites().%Get(0).warehouseId
        set now = ##class(HolidayRush.Humidity.Reading).NowUtc(), it = readings.%GetIterator()
        while it.%GetNext(, .r) {
            set at = ##class(HolidayRush.Humidity.Reading).Shift(now, -r.hoursAgo * 3600)
            do ##class(HolidayRush.Humidity.Rule).Evaluate(wh, r.rh, at, 1)
        }
        set sc = ##class(HolidayRush.BI.HumidityKPI).Refresh()
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

}
