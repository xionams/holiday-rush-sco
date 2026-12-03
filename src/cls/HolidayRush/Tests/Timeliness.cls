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

}
