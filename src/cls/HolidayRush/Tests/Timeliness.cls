/// Timeliness classification of an order line against its due date (asOf 2026-12-11).
Class HolidayRush.Tests.Timeliness Extends %UnitTest.TestCase
{

ClassMethod D(pOdbc As %String) As %Date
{
    quit $zdateh(pOdbc, 3)
}

ClassMethod Classify(pQty, pDone, pDue, pDoneDate) As %String
{
    quit ##class(HolidayRush.Timeliness).Classify(pQty, pDone, ..D(pDue), $select(pDoneDate = "": "", 1: ..D(pDoneDate)), ..D("2026-12-11"))
}

Method TestCompleteOnDueDateIsOnTime()
{
    do $$$AssertEquals(..Classify(10, 10, "2026-12-05", "2026-12-05"), "onTime", "due day counts as on time")
    do $$$AssertEquals(..Classify(10, 10, "2026-12-05", "2026-12-01"), "onTime", "early is on time")
}

Method TestCompleteAfterDueIsLate()
{
    do $$$AssertEquals(..Classify(10, 10, "2026-12-05", "2026-12-06"), "late", "one day after due")
    set days = ##class(HolidayRush.Timeliness).DaysLate(10, 10, ..D("2026-12-05"), ..D("2026-12-06"), ..D("2026-12-11"))
    do $$$AssertEquals(days, 1, "DaysLate is 1")
}

Method TestPartialPastDueIsOpenLate()
{
    do $$$AssertEquals(..Classify(10, 4, "2026-12-05", "2026-12-04"), "openLate", "partial and past due")
    do $$$AssertEquals(..Classify(10, 0, "2026-12-05", ""), "openLate", "nothing received and past due")
    set days = ##class(HolidayRush.Timeliness).DaysLate(10, 4, ..D("2026-12-05"), ..D("2026-12-04"), ..D("2026-12-11"))
    do $$$AssertEquals(days, 6, "openLate counts to asOf")
}

Method TestPartialNotYetDueIsOpen()
{
    do $$$AssertEquals(..Classify(10, 4, "2026-12-20", "2026-12-04"), "open", "partial, due later")
    do $$$AssertEquals(..Classify(10, 0, "2026-12-11", ""), "open", "due today, not complete is still open")
    set days = ##class(HolidayRush.Timeliness).DaysLate(10, 4, ..D("2026-12-20"), ..D("2026-12-04"), ..D("2026-12-11"))
    do $$$AssertEquals(days, 0, "open has no lateness")
}

Method TestOverReceivedCountsAsComplete()
{
    do $$$AssertEquals(..Classify(10, 12, "2026-12-05", "2026-12-05"), "onTime", "doneQty above qty is complete")
}

Method TestOnTimeHasZeroDaysLate()
{
    set days = ##class(HolidayRush.Timeliness).DaysLate(10, 10, ..D("2026-12-05"), ..D("2026-12-05"), ..D("2026-12-11"))
    do $$$AssertEquals(days, 0, "on time is 0 days late")
}

Method TestSupplierStatusBoundaries()
{
    set t = "HolidayRush.Timeliness"
    do $$$AssertEquals($classmethod(t, "Status", 100), "green", "100")
    do $$$AssertEquals($classmethod(t, "Status", 90), "green", "90 is green")
    do $$$AssertEquals($classmethod(t, "Status", 89.99), "amber", "89.99 is amber")
    do $$$AssertEquals($classmethod(t, "Status", 75), "amber", "75 is amber")
    do $$$AssertEquals($classmethod(t, "Status", 74.99), "red", "74.99 is red")
    do $$$AssertEquals($classmethod(t, "Status", 0), "red", "0 is red")
    do $$$AssertEquals($classmethod(t, "Status", ""), "unknown", "no percentage is unknown")
}

/// The KPI's late-% thresholds are the status thresholds seen from the other side.
Method TestKpiThresholdsDeriveFromStatusThresholds()
{
    do $$$AssertEquals(##class(HolidayRush.BI.SupplierOnTimeKPI).Watching(), 100 - ##class(HolidayRush.Timeliness).#GREENFROM, "watching")
    do $$$AssertEquals(##class(HolidayRush.BI.SupplierOnTimeKPI).Warning(), 100 - ##class(HolidayRush.Timeliness).#AMBERFROM, "warning")
}

Method TestClassifyLineUsesOdbcDatesAndNeverLatesAMissingDueDate()
{
    set asOf = ..D("2026-12-11"), t = "HolidayRush.Timeliness"
    set l = $classmethod(t, "ClassifyLine", 10, 10, "2026-12-05", "2026-12-06", asOf)
    do $$$AssertEquals(l.status _ " " _ l.daysLate, "late 1", "complete a day late")
    set l = $classmethod(t, "ClassifyLine", 10, 0, "2026-12-05", "", asOf)
    do $$$AssertEquals(l.status _ " " _ l.daysLate, "openLate 6", "open past due")
    set l = $classmethod(t, "ClassifyLine", 10, 0, "", "", asOf)
    do $$$AssertEquals(l.status _ " " _ l.daysLate, "open 0", "no due date and not complete is open, not late")
    set l = $classmethod(t, "ClassifyLine", 10, 10, "", "2026-12-10", asOf)
    do $$$AssertEquals(l.status _ " " _ l.daysLate, "onTime 0", "no due date and complete is on time")
}

}
