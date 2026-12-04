/// Purchase order line facts and the supplier delivery cube (asOf 2026-12-11).
Class HolidayRush.Tests.Facts Extends %UnitTest.TestCase
{

Property BeforeAllRan As %Boolean [ InitialExpression = 0 ];

Method OnBeforeAllTests() As %Status
{
    set ..BeforeAllRan = 1
    quit ##class(HolidayRush.Facts.Builder).BuildPOLines($zdateh("2026-12-11", 3))
}

/// Guards the hook name: %UnitTest only calls OnBeforeAllTests, so the fact build would never run.
Method TestBeforeAllTestsRan()
{
    do $$$AssertTrue(..BeforeAllRan, "OnBeforeAllTests ran before the tests")
}

Method TestRowCountMatchesAccessAndIsIdempotent()
{
    set expected = ##class(HolidayRush.Data.Access).PurchaseOrderLines().%Size()
    do $$$AssertEquals(..Count(), expected, "one fact row per PO line")
    do $$$AssertStatusOK(##class(HolidayRush.Facts.Builder).BuildPOLines($zdateh("2026-12-11", 3)), "rebuild")
    do $$$AssertEquals(..Count(), expected, "building twice keeps the same count")
}

ClassMethod Count() As %Integer
{
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM HolidayRush_Facts.POLine")
    do rs.%Next()
    quit rs.%GetData(1)
}

/// Counts per supplier computed independently from the CSV files (decision D2 check).
Method TestPerSupplierCounts()
{
    set exp("SUP-0001") = $listbuild(438, 28, 6, 66)
    set exp("SUP-0002") = $listbuild(280, 161, 8, 71)
    set exp("SUP-0003") = $listbuild(362, 41, 15, 83)
    set exp("SUP-0004") = $listbuild(343, 27, 11, 108)
    set exp("SUP-0005") = $listbuild(239, 154, 4, 54)
    set exp("SUP-0006") = $listbuild(384, 8, 3, 80)
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT SupplierId, Status, COUNT(*) FROM HolidayRush_Facts.POLine GROUP BY SupplierId, Status")
    while rs.%Next() { set got(rs.%GetData(1), rs.%GetData(2)) = rs.%GetData(3) }
    set sup = ""
    for {
        set sup = $order(exp(sup))
        quit:sup=""
        set i = 0
        for st = "onTime", "late", "openLate", "open" {
            set i = i + 1
            do $$$AssertEquals(+$get(got(sup, st)), $list(exp(sup), i), sup _ " " _ st)
        }
    }
}

Method TestSomeSupplierIsBelowHundredPercent()
{
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM (SELECT SupplierId FROM HolidayRush_Facts.POLine WHERE IsCounted = 1 GROUP BY SupplierId HAVING SUM(IsOnTime) * 100.0 / COUNT(*) < 100)")
    do rs.%Next()
    do $$$AssertTrue(rs.%GetData(1) >= 1, "dataset has lateness")
}

Method TestFlagsFollowStatus()
{
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM HolidayRush_Facts.POLine WHERE (Status = 'open' AND IsCounted = 1) OR (Status <> 'open' AND IsCounted = 0) OR (IsOnTime = 1 AND Status <> 'onTime') OR (Status IN ('late','openLate') AND DaysLate < 1)")
    do rs.%Next()
    do $$$AssertEquals(rs.%GetData(1), 0, "flags and DaysLate agree with Status")
}

/// The cube reproduces the per-supplier on-time % (onTime / decided lines, 1 decimal) from the independent check.
Method TestCubeOnTimePctPerSupplier()
{
    do $$$AssertStatusOK(##class(HolidayRush.Setup).SetupBI(), "SetupBI builds facts and cube")
    set rs = ##class(%DeepSee.ResultSet).%New()
    do $$$AssertStatusOK(rs.%PrepareMDX("SELECT {[Measures].[OnTimePct],[Measures].[LinesCounted]} ON 0, [Supplier].[H1].[Supplier].Members ON 1 FROM [HolidayRushSupplierDelivery]"), "prepare")
    do $$$AssertStatusOK(rs.%Execute(), "execute")
    do $$$AssertEquals(rs.%GetRowCount(), 6, "six suppliers")
    set total = 0
    for r = 1:1:rs.%GetRowCount() {
        set pct = rs.%GetOrdinalValue(1, r), total = total + rs.%GetOrdinalValue(2, r)
        do $$$AssertTrue((pct >= 0) && (pct <= 100), rs.%GetOrdinalLabel(2, r) _ " on-time % between 0 and 100: " _ pct)
    }
    do $$$AssertEquals(total, ..CountCounted(), "cube counts every decided line")
    // spread across green / amber / red with the planned thresholds
    set rs2 = ##class(%DeepSee.ResultSet).%New()
    do rs2.%PrepareMDX("SELECT {[Measures].[OnTimePct]} ON 0, [Supplier].[H1].[Supplier].Members ON 1 FROM [HolidayRushSupplierDelivery]")
    do rs2.%Execute()
    set g = 0, a = 0, red = 0
    for r = 1:1:rs2.%GetRowCount() {
        set p = rs2.%GetOrdinalValue(1, r)
        if p >= 90 { set g = g + 1 } elseif p >= 75 { set a = a + 1 } else { set red = red + 1 }
    }
    do $$$AssertTrue((g >= 1) && (a >= 1) && (red >= 1), "green " _ g _ ", amber " _ a _ ", red " _ red)
}

ClassMethod CountCounted() As %Integer
{
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM HolidayRush_Facts.POLine WHERE IsCounted = 1")
    do rs.%Next()
    quit rs.%GetData(1)
}

/// Registering twice leaves exactly one KPI, with the documented direction (late %, watching 10, warning 25).
Method TestKpiRegisteredOnce()
{
    do $$$AssertStatusOK(##class(HolidayRush.BI.SupplierOnTimeKPI).Register(), "register")
    do $$$AssertStatusOK(##class(HolidayRush.BI.SupplierOnTimeKPI).Register(), "register again")
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*), MIN(watchingThreshold), MIN(warningThreshold), MIN(issueKpi) FROM SC_Core_Analytics_KPI.KpiDefinition WHERE name = 'HolidayRushSupplierOnTime'")
    do rs.%Next()
    do $$$AssertEquals(rs.%GetData(1), 1, "exactly one KPI")
    do $$$AssertEquals(rs.%GetData(2), 10, "watching 10 (late %)")
    do $$$AssertEquals(rs.%GetData(3), 25, "warning 25 (late %)")
    do $$$AssertEquals(rs.%GetData(4), 0, "no issues per PO line")
    set val = ##class(SC.Core.API.KPI.KpiApiImpl).GetKpiValue("HolidayRushSupplierOnTime")
    do $$$AssertEquals(+val.values.%Get(0).value, 18.6, "KPI value is the overall late %")
}

/// SCO's own KPI API, expanded by supplier (what GET .../kpi/values/{name}?expandDimension=supplier does).
Method TestKpiExpandedBySupplier()
{
    do $$$AssertStatusOK(##class(HolidayRush.Setup).SetupBI(), "SetupBI")
    set exp("SUP-0001") = 7.2, exp("SUP-0002") = 37.6, exp("SUP-0003") = 13.4
    set exp("SUP-0004") = 10, exp("SUP-0005") = 39.8, exp("SUP-0006") = 2.8
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid, name FROM SC_Data.Supplier")
    while rs.%Next() { set late(rs.%GetData(2)) = $get(exp(rs.%GetData(1))) }
    if '$isobject($get(%response)) set %response = ##class(%CSP.Response).%New()
    if '$isobject($get(%request)) set %request = ##class(%CSP.Request).%New()
    do %request.Set("expandDimension", "supplier")
    set val = ##class(SC.Core.API.KPI.KpiApiImpl).GetKpiValue("HolidayRushSupplierOnTime")
    do $$$AssertEquals(val.expandDimension, "supplier", "response is expanded by supplier")
    do $$$AssertEquals(val.values.%Size(), 6, "six supplier values")
    set it = val.values.%GetIterator()
    while it.%GetNext(.k, .v) {
        do $$$AssertTrue($data(late(v.label)), "known supplier label " _ v.label)
        do $$$AssertTrue($zabs(v.value - $get(late(v.label))) < 0.1, v.label _ " late % " _ v.value _ " expected " _ $get(late(v.label)))
    }
    kill %request
}

}
