/// The humidity alert rule. No network: it works on the readings it is given. Demo and live readings are separate
/// streams; a reading only looks at readings and episodes of its own stream.
Class HolidayRush.Humidity.Rule
{

/// An episode opens when the two most recent readings are above this.
Parameter OPENABOVE = 70;

/// An open episode closes when a reading is below this.
Parameter CLOSEBELOW = 65;

/// Stores the reading, then returns "open" (an episode and its SCO issue were created), "close" (the open
/// episode was closed and its issue resolved) or "none". A reading already stored (same warehouse, time and
/// source) is a no-op, and so is a reading older than the newest one stored. Never throws.
ClassMethod Evaluate(pWarehouseId As %String, pRH As %Numeric, pAt As %TimeStamp, pIsDemo As %Boolean = 0) As %String
{
    set result = "none"
    try {
        set src = $select(pIsDemo: "demo", 1: "live")
        if ##class(HolidayRush.Humidity.Reading).ReadingIdxExists(pWarehouseId, pAt, src) quit
        set rd = ##class(HolidayRush.Humidity.Reading).%New()
        set rd.WarehouseId = pWarehouseId, rd.WarehouseName = ##class(HolidayRush.Humidity.OpenMeteo).WarehouseName(pWarehouseId)
        set rd.ReadAt = pAt, rd.RH = pRH, rd.Source = src, rd.Hours = $select(pIsDemo: 1, 1: 0.25)
        if $$$ISERR(rd.%Save()) quit

        // The two most recent readings of this stream, this one included.
        set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 2 RH, ReadAt FROM HolidayRush_Humidity.Reading WHERE WarehouseId = ? AND Source = ? ORDER BY ReadAt DESC", pWarehouseId, src)
        set n = 0
        while rs.%Next() { set n = n + 1, rh(n) = rs.%Get("RH"), at(n) = rs.%Get("ReadAt") }
        if (n = 0) || (at(1) '= pAt) quit   // an older reading arrived late: stored, but it decides nothing

        set ep = ##class(HolidayRush.Humidity.Episode).OpenFor(pWarehouseId, pIsDemo)
        if '$isobject(ep) {
            if (n = 2) && (rh(1) > ..#OPENABOVE) && (rh(2) > ..#OPENABOVE) {
                set ep = ##class(HolidayRush.Humidity.Episode).%New()
                set ep.WarehouseId = pWarehouseId, ep.OpenedAt = pAt, ep.IsDemo = pIsDemo
                set ep.PeakRH = $select(rh(1) > rh(2): rh(1), 1: rh(2))
                if $$$ISERR(ep.%Save()) quit
                do ##class(HolidayRush.Issues).RaiseHumidity(ep)
                set result = "open"
            }
        } elseif pRH < ..#CLOSEBELOW {
            set ep.ClosedAt = pAt
            if $$$ISERR(ep.%Save()) quit
            do ##class(HolidayRush.Issues).ResolveHumidity(ep, pRH)
            set result = "close"
        } else {
            // Still open: keep the peak, and retry the issue if raising it failed earlier.
            set peakRose = (pRH > ep.PeakRH)
            if peakRose set ep.PeakRH = pRH
            if peakRose, $$$ISERR(ep.%Save()) quit
            if peakRose || (ep.IssueId = "") do ##class(HolidayRush.Issues).RaiseHumidity(ep)
        }
    } catch ex {
        set result = "none"
    }
    quit result
}

}
