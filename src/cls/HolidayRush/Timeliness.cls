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

}
