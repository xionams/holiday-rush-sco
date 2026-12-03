/// Pure delivery-timeliness rule shared by purchase order lines (suppliers) and sales order lines (customers).
/// A line is complete when doneQty >= qty. The due day itself counts as on time.
/// Dates are $HOROLOG day numbers; pDoneDate is the date of the last receipt/shipment arrival ("" if none).
Class HolidayRush.Timeliness
{

/// onTime | late (complete, after due) | openLate (not complete, asOf after due) | open (not complete, not yet due)
ClassMethod Classify(pQty As %Numeric, pDoneQty As %Numeric, pDueDate As %Date, pDoneDate As %Date, pAsOf As %Date) As %String
{
    if pDoneQty >= pQty quit $select(pDoneDate '> pDueDate: "onTime", 1: "late")
    quit $select(pAsOf > pDueDate: "openLate", 1: "open")
}

/// 0 unless late or openLate; openLate counts the days up to asOf.
ClassMethod DaysLate(pQty As %Numeric, pDoneQty As %Numeric, pDueDate As %Date, pDoneDate As %Date, pAsOf As %Date) As %Integer
{
    set status = ..Classify(pQty, pDoneQty, pDueDate, pDoneDate, pAsOf)
    quit $case(status, "late": pDoneDate - pDueDate, "openLate": pAsOf - pDueDate, : 0)
}

/// On-time % at or above this is green (supplier status).
Parameter GREENFROM = 90;

/// On-time % at or above this (and below GREENFROM) is amber; below it, red.
Parameter AMBERFROM = 75;

/// Supplier status from the UNROUNDED on-time percentage: green | amber | red; "unknown" when there is none ("").
ClassMethod Status(pOnTimePct As %Numeric) As %String
{
    if pOnTimePct = "" quit "unknown"
    quit $select(pOnTimePct '< ..#GREENFROM: "green", pOnTimePct '< ..#AMBERFROM: "amber", 1: "red")
}

/// A line's timeliness as of pAsOf, from the Data.Access row values: pDueOdbc and pDoneOdbc are ODBC dates or "".
/// A missing due date is never late (treated as due the day after asOf). Returns
/// {"status": onTime|late|openLate|open, "daysLate": n}. The one place both fact builders and the morning summary use.
ClassMethod ClassifyLine(pQty As %Numeric, pDoneQty As %Numeric, pDueOdbc As %String, pDoneOdbc As %String, pAsOf As %Date) As %DynamicObject
{
    set due = $select(pDueOdbc = "": pAsOf + 1, 1: $zdateh(pDueOdbc, 3))
    set done = $select(pDoneOdbc = "": "", 1: $zdateh(pDoneOdbc, 3))
    quit {
        "status": (..Classify(pQty, pDoneQty, due, done, pAsOf)),
        "daysLate": (..DaysLate(pQty, pDoneQty, due, done, pAsOf))
    }
}

}
