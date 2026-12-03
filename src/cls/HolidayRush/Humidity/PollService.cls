/// Data Integration business service: every 10 minutes it reads the current humidity at each warehouse from
/// Open-Meteo and feeds the rule (which raises/closes SCO issues). It never throws: a failure is logged as a
/// warning and sets humidity.sourceStatus to "unavailable"; the next success sets it back to "ok".
Class HolidayRush.Humidity.PollService Extends Ens.BusinessService
{

Parameter ADAPTER = "Ens.InboundAdapter";

Property Adapter As Ens.InboundAdapter;

Method OnProcessInput(pInput As %RegisteredObject, Output pOutput As %RegisteredObject) As %Status
{
    set sc = ..PollOnce()
    if $$$ISERR(sc) $$$LOGWARNING("Humidity poll: " _ $system.Status.GetErrorText(sc))
    quit $$$OK
}

/// One poll of every site. Returns the first error (source or rule/issue failure), if any; never throws.
/// humidity.sourceStatus is "unavailable" only when the source could not be read.
ClassMethod PollOnce() As %Status
{
    set result = $$$OK
    try {
        set sites = ##class(HolidayRush.Humidity.OpenMeteo).Sites(), it = sites.%GetIterator()
        set sourceOk = 1
        while it.%GetNext(, .site) {
            set sc = ##class(HolidayRush.Humidity.OpenMeteo).Current(site.latitude, site.longitude, .rh, .at)
            if $$$ISERR(sc) {
                set sourceOk = 0
            } else {
                do ##class(HolidayRush.Humidity.Rule).Evaluate(site.warehouseId, rh, at, 0, .sc)
            }
            if $$$ISERR(sc), $$$ISOK(result) set result = sc
        }
        do ##class(HolidayRush.Config).Set("humidity.sourceStatus", $select(sourceOk: "ok", 1: "unavailable"))
        do ##class(HolidayRush.Config).Set("humidity.lastPoll", ##class(HolidayRush.Humidity.Reading).NowUtc())
        do ##class(HolidayRush.BI.HumidityKPI).Refresh()
    } catch ex {
        set result = ex.AsStatus()
        do ##class(HolidayRush.Config).Set("humidity.sourceStatus", "unavailable")
    }
    quit result
}

}
