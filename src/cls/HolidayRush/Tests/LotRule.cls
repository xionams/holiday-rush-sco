/// FEFO rule: earliest expiry among lots with stock that expire more than 21 days after asOf.
Class HolidayRush.Tests.LotRule Extends %UnitTest.TestCase
{

/// 2026-12-11 in $H form.
ClassMethod AsOf() As %Date
{
    quit $zdateh("2026-12-11", 3)
}

ClassMethod Lot(pId As %String, pExpiry As %String, pQty As %Numeric) As %DynamicObject
{
    quit {"lotId": (pId), "itemId": "ITEM", "locationId": "LOC", "quantity": (pQty), "expiry": (pExpiry)}
}

ClassMethod Pick(pLots As %DynamicArray) As %DynamicObject
{
    quit ##class(HolidayRush.Lots.Rule).Pick(pLots, ..AsOf())
}

Method TestPicksEarliestEligible()
{
    set r = ..Pick([(..Lot("A", "2027-01-10", 5)), (..Lot("B", "2027-01-05", 5))])
    do $$$AssertEquals(r.lot.lotId, "B", "earliest expiry wins")
    do $$$AssertEquals(r.lot.daysToExpiry, 25, "daysToExpiry")
    do $$$AssertEquals(r.lot.quantity, 5, "input keys kept")
    do $$$AssertEquals(r.excluded.noStock + r.excluded.noExpiry + r.excluded.expired + r.excluded.within3Weeks, 0, "nothing excluded")
}

Method TestDay21Excluded()
{
    set r = ..Pick([(..Lot("A", "2027-01-01", 5))])
    do $$$AssertEquals(r.lot, "", "no lot")
    do $$$AssertTrue(r.%GetTypeOf("lot") = "null", "lot is JSON null")
    do $$$AssertEquals(r.excluded.within3Weeks, 1, "within3Weeks")
}

Method TestDay22Included()
{
    set r = ..Pick([(..Lot("A", "2027-01-02", 5))])
    do $$$AssertEquals(r.lot.lotId, "A", "returned")
    do $$$AssertEquals(r.lot.daysToExpiry, 22, "daysToExpiry")
}

Method TestExpiredToday()
{
    set r = ..Pick([(..Lot("A", "2026-12-11", 5)), (..Lot("B", "2026-12-01", 5))])
    do $$$AssertEquals(r.excluded.expired, 2, "expiry <= asOf is expired")
    do $$$AssertEquals(r.excluded.within3Weeks, 0, "not counted twice")
}

Method TestDay1WithinWindow()
{
    set r = ..Pick([(..Lot("A", "2026-12-12", 5))])
    do $$$AssertEquals(r.excluded.within3Weeks, 1, "asOf+1 is within 3 weeks, not expired")
    do $$$AssertEquals(r.excluded.expired, 0, "not expired")
}

Method TestZeroAndNegativeQty()
{
    set r = ..Pick([(..Lot("A", "2027-02-01", 0)), (..Lot("B", "2027-02-01", -3))])
    do $$$AssertEquals(r.excluded.noStock, 2, "noStock")
    do $$$AssertTrue(r.%GetTypeOf("lot") = "null", "no lot")
}

Method TestNoExpiry()
{
    set r = ..Pick([(..Lot("A", "", 5))])
    do $$$AssertEquals(r.excluded.noExpiry, 1, "noExpiry")
    do $$$AssertTrue(r.%GetTypeOf("lot") = "null", "no lot")
}

Method TestFirstFailingCheckCountsOnce()
{
    set r = ..Pick([(..Lot("A", "", 0)), (..Lot("B", "2026-01-01", 0)), (..Lot("C", "2026-01-01", 5))])
    do $$$AssertEquals(r.excluded.noStock, 2, "noStock wins over noExpiry and expired")
    do $$$AssertEquals(r.excluded.noExpiry, 0, "noExpiry")
    do $$$AssertEquals(r.excluded.expired, 1, "expired")
}

Method TestEmptyInput()
{
    set r = ..Pick([])
    do $$$AssertTrue(r.%GetTypeOf("lot") = "null", "no lot")
    do $$$AssertEquals(r.excluded.noStock, 0, "zeros")
}

Method TestTieBreak()
{
    set r = ..Pick([(..Lot("A", "2027-02-01", 3)), (..Lot("B", "2027-02-01", 9))])
    do $$$AssertEquals(r.lot.lotId, "B", "larger quantity wins")
    set r = ..Pick([(..Lot("Z", "2027-02-01", 4)), (..Lot("M", "2027-02-01", 4)), (..Lot("Q", "2027-02-01", 4))])
    do $$$AssertEquals(r.lot.lotId, "M", "lower lotId wins")
}

Method TestInputNotMutated()
{
    set lots = [(..Lot("A", "2027-02-01", 3))]
    set before = lots.%ToJSON()
    do ..Pick(lots)
    do ##class(HolidayRush.Lots.Rule).AtRisk(lots, ..AsOf())
    do $$$AssertEquals(lots.%ToJSON(), before, "input unchanged")
}

Method TestAtRisk()
{
    set lots = [(..Lot("late", "2027-01-01", 5)), (..Lot("B", "2026-12-20", 5)), (..Lot("exp", "2026-12-11", 5)), (..Lot("none", "", 5)), (..Lot("zero", "2026-12-15", 0)), (..Lot("A", "2026-12-12", 2)), (..Lot("far", "2027-01-02", 5))]
    set r = ##class(HolidayRush.Lots.Rule).AtRisk(lots, ..AsOf())
    set ids = ""
    set it = r.%GetIterator()
    while it.%GetNext(.k, .v) { set ids = ids _ $select(ids = "": "", 1: ",") _ v.lotId }
    do $$$AssertEquals(ids, "A,B,late", "only asOf<expiry<=asOf+21 with stock, sorted")
    do $$$AssertEquals(r.%Get(2).daysToExpiry, 21, "daysToExpiry on at-risk lots")
}

Method TestServiceUnknownItem()
{
    set r = ##class(HolidayRush.Lots.Service).NextLot("NO-SUCH-ITEM", ..AsOf(), .found)
    do $$$AssertEquals(found, 0, "found=0")
}

Method TestServiceRealItems()
{
    set asOf = ..AsOf(), seen = 0, it = ##class(HolidayRush.Data.Access).AllLots().%GetIterator()
    while it.%GetNext(.k, .v) {
        continue:$data(seen(v.itemId))
        set seen(v.itemId) = 1, seen = seen + 1
        set r = ##class(HolidayRush.Lots.Service).NextLot(v.itemId, asOf, .found)
        do $$$AssertEquals(found, 1, "found " _ v.itemId)
        if r.%GetTypeOf("lot") '= "null" {
            do $$$AssertTrue($zdateh(r.lot.expiry, 3) > (asOf + 21), "expiry beyond window for " _ v.itemId)
        }
    }
    do $$$AssertTrue(seen > 0, "checked items")
}

}
