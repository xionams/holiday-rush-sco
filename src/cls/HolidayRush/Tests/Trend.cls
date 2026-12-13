/// The humidity trend forecast (HolidayRush.Humidity.Trend), which runs in IRIS Embedded Python.
Class HolidayRush.Tests.Trend Extends %UnitTest.TestCase
{

/// Hourly points [[hoursBeforeTheLast, rh], ...] -> the JSON array of {at, rh} that Fit takes, the last at 12:00.
ClassMethod Points(pSpec As %List) As %String
{
    set out = [], ptr = 0
    while $listnext(pSpec, ptr, p) {
        do out.%Push({"at": (##class(HolidayRush.Humidity.Reading).Shift("2026-12-01 12:00:00", -$list(p, 1) * 3600)), "rh": ($list(p, 2))})
    }
    quit out.%ToJSON()
}

ClassMethod Forecast(pSpec As %List, pEpisodeOpen As %Boolean = 0) As %DynamicObject
{
    quit ##class(HolidayRush.Humidity.Trend).Forecast(..Points(pSpec), pEpisodeOpen)
}

/// The fit is a real Embedded Python method, not ObjectScript.
Method TestFitIsEmbeddedPython()
{
    set m = ##class(%Dictionary.CompiledMethod).%OpenId("HolidayRush.Humidity.Trend||Fit")
    do $$$AssertTrue($isobject(m), "Trend.Fit exists")
    do $$$AssertEquals($zconvert(m.Language, "L"), "python", "Trend.Fit language")
}

/// Rising below the threshold, no episode: hours until RH goes above 70 at the fitted rate.
Method TestRisingCrossesTheOpenThreshold()
{
    set t = ..Forecast($lb($lb(3, 60), $lb(2, 62), $lb(1, 64), $lb(0, 66)))
    do $$$AssertEquals(t.ratePerHour, 2, "rate")
    do $$$AssertEquals(t.points, 4, "points")
    do $$$AssertEquals(t.windowHours, 3, "window")
    do $$$AssertEquals(t.crossing.threshold, 70, "crosses 70")
    do $$$AssertEquals(t.crossing.direction, "above", "upwards")
    do $$$AssertEquals(t.crossing.inHours, 2, "in 2 h")
}

/// Falling with an episode open: hours until RH is below 65, where the episode closes.
/// These are the last four hours of data/humid-week.csv (86, 86, 83, 80): least squares gives -2.1 %/h.
Method TestFallingWithOpenEpisodeCrossesTheCloseThreshold()
{
    set t = ..Forecast($lb($lb(3, 86), $lb(2, 86), $lb(1, 83), $lb(0, 80)), 1)
    do $$$AssertEquals(t.ratePerHour, -2.1, "rate")
    do $$$AssertEquals(t.crossing.threshold, 65, "crosses 65")
    do $$$AssertEquals(t.crossing.direction, "below", "downwards")
    do $$$AssertEquals(t.crossing.inHours, 7.1, "(80 - 65) / 2.1")
}

/// Only the readings within 3 hours of the newest count.
Method TestOnlyTheLastThreeHoursCount()
{
    set t = ..Forecast($lb($lb(10, 10), $lb(4, 99), $lb(3, 60), $lb(2, 62), $lb(1, 64), $lb(0, 66)))
    do $$$AssertEquals(t.ratePerHour, 2, "older points ignored")
    do $$$AssertEquals(t.points, 4, "points in the window")
}

/// The order of the input does not matter.
Method TestUnorderedInput()
{
    set t = ..Forecast($lb($lb(0, 66), $lb(2, 62), $lb(3, 60), $lb(1, 64)))
    do $$$AssertEquals(t.crossing.inHours, 2, "same as ordered")
}

/// No crossing: rising while an episode is open, falling with none, flat, or further than 24 h ahead.
Method TestNoCrossing()
{
    set t = ..Forecast($lb($lb(3, 72), $lb(2, 74), $lb(1, 76), $lb(0, 78)), 1)
    do $$$AssertEquals(t.crossing, "", "rising with an episode open")
    do $$$AssertEquals(t.ratePerHour, 2, "rate still given")
    set t = ..Forecast($lb($lb(3, 66), $lb(2, 64), $lb(1, 62), $lb(0, 60)), 0)
    do $$$AssertEquals(t.crossing, "", "falling without an episode")
    set t = ..Forecast($lb($lb(2, 68), $lb(1, 68), $lb(0, 68)))
    do $$$AssertEquals(t.ratePerHour, 0, "flat")
    do $$$AssertEquals(t.crossing, "", "flat: no crossing")
    // 0.3 %/h from 60: 33 h to 70, beyond the 24 h horizon.
    set t = ..Forecast($lb($lb(3, 59.1), $lb(2, 59.4), $lb(1, 59.7), $lb(0, 60)))
    do $$$AssertEquals(t.ratePerHour, 0.3, "slow rise")
    do $$$AssertEquals(t.crossing, "", "beyond the horizon")
}

/// Too little data, or bad input: no forecast, and no error escapes.
Method TestNotEnoughData()
{
    do $$$AssertEquals(..Forecast($lb($lb(0, 66))), "", "one reading")
    do $$$AssertEquals(..Forecast($lb($lb(0.25, 66), $lb(0, 67))), "", "a span under 30 minutes")
    do $$$AssertEquals(##class(HolidayRush.Humidity.Trend).Forecast("not json", 0), "", "bad JSON")
    do $$$AssertEquals(##class(HolidayRush.Humidity.Trend).Forecast("[{""at"": ""yesterday"", ""rh"": 5}, {""at"": ""today"", ""rh"": 6}]", 0), "", "bad timestamps")
}

/// ForStream reads a stream's readings from the table: the test warehouse's live readings.
Method TestForStreamReadsTheTable()
{
    set wh = ##class(HolidayRush.Tests.Humidity).#WH
    do ##class(HolidayRush.Tests.Humidity).Clean()
    for h = 8, 9, 10, 11 { do ##class(HolidayRush.Humidity.Rule).Evaluate(wh, 52 + (2 * h), ##class(HolidayRush.Tests.Humidity).At(h), 0) }
    // 68, 70, 72, 74: no episode yet? 72 and 74 are two readings above 70, so one opened at hour 11.
    set t = ##class(HolidayRush.Humidity.Trend).ForStream(wh, "live", ##class(HolidayRush.Tests.Humidity).At(11), 1)
    do $$$AssertEquals(t.ratePerHour, 2, "rate from the table")
    do $$$AssertEquals(t.points, 4, "four readings")
    do $$$AssertEquals(t.crossing, "", "rising with the episode open")
    do $$$AssertEquals(##class(HolidayRush.Humidity.Trend).ForStream("HR-NO-SUCH-WH", "live", ##class(HolidayRush.Tests.Humidity).At(11), 0), "", "no readings")
    do ##class(HolidayRush.Tests.Humidity).Clean()
}

}
