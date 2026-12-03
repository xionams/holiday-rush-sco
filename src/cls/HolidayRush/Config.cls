/// Settings in ^HolidayRush.Config(key) and the business date every date-dependent feature uses.
/// The contest dataset is a snapshot, so "today" is a setting, not the clock.
Class HolidayRush.Config
{

/// Used when the businessDate setting is missing or not a valid ODBC date.
Parameter DEFAULTBUSINESSDATE = "2026-12-11";

/// The business date as a $HOROLOG day number.
ClassMethod BusinessDate() As %Date
{
    if ..ParseOdbc(..Get("businessDate"), .d) quit d
    quit $zdateh(..#DEFAULTBUSINESSDATE, 3)
}

/// pDate is an ODBC date (YYYY-MM-DD); anything else is rejected and nothing is stored.
ClassMethod SetBusinessDate(pDate As %String) As %Status
{
    if '..ParseOdbc(pDate, .d) quit $$$ERROR($$$GeneralError, "Not a valid date (expected YYYY-MM-DD): " _ pDate)
    quit ..Set("businessDate", pDate)
}

/// An as-of query value: empty means the business date; otherwise a valid YYYY-MM-DD.
/// Returns 1 and pDate ($HOROLOG day) when usable, 0 when not.
ClassMethod ParseAsOf(pValue As %String, Output pDate As %Date) As %Boolean
{
    set pDate = ""
    if $get(pValue) = "" set pDate = ..BusinessDate() quit 1
    quit ..ParseOdbc(pValue, .pDate)
}

ClassMethod Get(pKey As %String, pDefault As %String = "") As %String
{
    quit $get(^HolidayRush.Config(pKey), pDefault)
}

ClassMethod Set(pKey As %String, pValue As %String) As %Status
{
    set ^HolidayRush.Config(pKey) = pValue
    quit $$$OK
}

/// Strict YYYY-MM-DD: the date must exist (2026-02-30 is rejected).
ClassMethod ParseOdbc(pValue As %String, Output pDate As %Date) As %Boolean [ Private ]
{
    set pDate = ""
    if '$match($get(pValue), "^\d{4}-\d{2}-\d{2}$") quit 0
    set h = $zdateh(pValue, 3, , , , , , , "")
    if h = "" quit 0
    set pDate = h
    quit 1
}

}
