/// Business date and settings (^HolidayRush.Config).
Class HolidayRush.Tests.Config Extends %UnitTest.TestCase
{

Method OnBeforeOneTest(testname As %String) As %Status
{
    kill ^||hrSaved
    merge ^||hrSaved = ^HolidayRush.Config
    kill ^HolidayRush.Config
    quit $$$OK
}

Method OnAfterOneTest(testname As %String) As %Status
{
    kill ^HolidayRush.Config
    merge ^HolidayRush.Config = ^||hrSaved
    kill ^||hrSaved
    quit $$$OK
}

Method TestDefaultBusinessDate()
{
    do $$$AssertEquals(##class(HolidayRush.Config).BusinessDate(), $zdateh("2026-12-11", 3), "default business date")
}

Method TestOverride()
{
    do $$$AssertStatusOK(##class(HolidayRush.Config).SetBusinessDate("2026-12-15"), "SetBusinessDate")
    do $$$AssertEquals(##class(HolidayRush.Config).BusinessDate(), $zdateh("2026-12-15", 3), "overridden business date")
}

Method TestSetBusinessDateRejectsGarbage()
{
    do $$$AssertStatusNotOK(##class(HolidayRush.Config).SetBusinessDate("garbage"), "garbage rejected")
    do $$$AssertStatusNotOK(##class(HolidayRush.Config).SetBusinessDate("2026-02-30"), "impossible date rejected")
    do $$$AssertEquals(##class(HolidayRush.Config).BusinessDate(), $zdateh("2026-12-11", 3), "date unchanged")
}

Method TestInvalidSettingFallsBack()
{
    do $$$AssertStatusOK(##class(HolidayRush.Config).Set("businessDate", "garbage"), "Set")
    do $$$AssertEquals(##class(HolidayRush.Config).BusinessDate(), $zdateh("2026-12-11", 3), "falls back to default")
}

Method TestGetSetDefault()
{
    do $$$AssertEquals(##class(HolidayRush.Config).Get("nope", "dflt"), "dflt", "default returned")
    do $$$AssertStatusOK(##class(HolidayRush.Config).Set("k", "v"), "Set")
    do $$$AssertEquals(##class(HolidayRush.Config).Get("k", "dflt"), "v", "stored value")
}

Method TestParseAsOf()
{
    set bd = ##class(HolidayRush.Config).BusinessDate()
    do $$$AssertEquals(##class(HolidayRush.Config).ParseAsOf("", .d), 1, "empty ok")
    do $$$AssertEquals(d, bd, "empty is business date")
    do $$$AssertEquals(##class(HolidayRush.Config).ParseAsOf("2026-12-20", .d), 1, "valid ok")
    do $$$AssertEquals(d, $zdateh("2026-12-20", 3), "valid parsed")
    do $$$AssertEquals(##class(HolidayRush.Config).ParseAsOf("20/12/2026", .d), 0, "wrong format")
    do $$$AssertEquals(##class(HolidayRush.Config).ParseAsOf("2026-02-30", .d), 0, "impossible date")
}

}
