/// The API's non-HTTP parts: the null-lot reason sentence and the 500 guard. HTTP behaviour is in scripts/smoke.sh.
Class HolidayRush.Tests.Api Extends %UnitTest.TestCase
{

Method TestReasonListsOnlyNonzeroCounts()
{
    set svc = "HolidayRush.Lots.Service"
    do $$$AssertEquals($classmethod(svc, "Reason", {"within3Weeks": 2, "expired": 1, "noStock": 0, "noExpiry": 0}), "No lot qualifies: 2 expire within 3 weeks, 1 expired.", "two reasons")
    do $$$AssertEquals($classmethod(svc, "Reason", {"within3Weeks": 0, "expired": 0, "noStock": 3, "noExpiry": 0}), "No lot qualifies: 3 without stock.", "one reason")
    do $$$AssertEquals($classmethod(svc, "Reason", {"within3Weeks": 0, "expired": 0, "noStock": 0, "noExpiry": 1}), "No lot qualifies: 1 without an expiry date.", "no expiry")
}

Method TestReasonWithNoLots()
{
    do $$$AssertEquals(##class(HolidayRush.Lots.Service).Reason({"within3Weeks": 0, "expired": 0, "noStock": 0, "noExpiry": 0}), "No stock on hand for this item.", "no lots at all")
}

/// Item ids are exact: the SQL match is case-insensitive, the lookup must not be.
Method TestItemIdIsCaseSensitive()
{
    do $$$AssertEquals(##class(HolidayRush.Data.Access).ItemExists("PART001"), 1, "PART001 exists")
    do $$$AssertEquals(##class(HolidayRush.Data.Access).ItemExists("part001"), 0, "part001 does not")
    do $$$AssertEquals(##class(HolidayRush.Data.Access).ItemExists("NO-SUCH-ITEM"), 0, "unknown id does not")
}

/// An exception inside a handler becomes a 500 with no detail; the status is OK because the response is complete.
Method TestUnexpectedErrorIs500()
{
    set %response = ##class(%CSP.Response).%New()
    set sc = ##class(HolidayRush.API.v1).Guard("NoSuchHandler")
    do $$$AssertStatusOK(sc, "Guard returns OK")
    do $$$AssertEquals(%response.Status, "500 Internal Server Error", "status 500")
}

}
