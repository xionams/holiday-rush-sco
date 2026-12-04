/// The only place that names SCO tables. Every list method returns a %DynamicArray of
/// %DynamicObject rows with the documented keys; the table and column rules are in
/// docs/data-model.md. Dates leave here as ODBC dates (YYYY-MM-DD) or "".
Class HolidayRush.Data.Access
{

/// Lots of one item, one per ProductInventory row.
ClassMethod LotsForItem(pItemId As %String) As %DynamicArray
{
    if pItemId = "" quit []
    quit ..Lots(" WHERE productId = ?", 0, pItemId)
}

ClassMethod ItemExists(pItemId As %String) As %Boolean
{
    if pItemId = "" quit 0
    // SQL compares uid case-insensitively (SQLUPPER collation); item ids are exact, case-sensitive uids.
    set rs = ..Query("SELECT uid FROM SC_Data.Product WHERE uid = ?", pItemId)
    set found = 0
    while 'found && rs.%Next() { set found = (rs.%GetData(1) = pItemId) }
    quit found
}

/// Same rows as LotsForItem for every item, plus unitValue (inventoryValue / quantity, "" when unknown).
ClassMethod AllLots() As %DynamicArray
{
    quit ..Lots("", 1)
}

/// pAsOf ($HOROLOG day, optional): only shipments that arrived on or before that day count towards
/// receivedQty and lastReceiptDate. Default: every arrival.
ClassMethod PurchaseOrderLines(pAsOf As %Date = "") As %DynamicArray
{
    set sql = "SELECT l.uid, l.purchaseOrderId, p.supplierId, s.name, l.productId, l.quantity, " _
        "p.requestedDeliveryDate, r.qty, r.lastDate " _
        "FROM SC_Data.PurchaseOrderLine l " _
        "JOIN SC_Data.PurchaseOrder p ON p.uid = l.purchaseOrderId " _
        "LEFT JOIN SC_Data.Supplier s ON s.uid = p.supplierId " _
        "LEFT JOIN (SELECT sl.purchaseOrderLineId lid, SUM(sl.quantityShipped) qty, MAX(sh.actualTimeOfArrival) lastDate " _
        "FROM SC_Data.SupplyShipmentLine sl JOIN SC_Data.SupplyShipment sh ON sh.uid = sl.supplyShipmentId " _
        "WHERE sh.actualTimeOfArrival IS NOT NULL" _ ..ArrivedBy(pAsOf, .args) _ " GROUP BY sl.purchaseOrderLineId) r ON r.lid = l.uid " _
        "ORDER BY l.purchaseOrderId, l.uid"
    set rs = ..Query(sql, args...), out = []
    while rs.%Next() {
        do out.%Push({
            "poId": (rs.%GetData(2)), "lineId": (rs.%GetData(1)), "supplierId": (rs.%GetData(3)),
            "supplierName": (rs.%GetData(4)), "itemId": (rs.%GetData(5)),
            "orderedQty": (..Num(rs.%GetData(6))), "receivedQty": (..Num(rs.%GetData(8))),
            "expectedDate": (..Day(rs.%GetData(7))), "lastReceiptDate": (..Day(rs.%GetData(9)))
        })
    }
    quit out
}

/// promisedDate is the order's committed delivery date, else its requested one.
/// shippedQty/shippedDate cover only sales shipments that have arrived, and with pAsOf ($HOROLOG day, optional)
/// only those that arrived on or before that day. lineStatus is the line's own status
/// (ACTIVE for all lines in this dataset; a CANCELLED line earns no revenue).
ClassMethod SalesOrderLines(pAsOf As %Date = "") As %DynamicArray
{
    set sql = "SELECT l.uid, l.salesOrderId, o.customerId, l.productId, pr.name, l.quantity, l.""value"", " _
        "COALESCE(o.committedDeliveryDate, o.requestedDeliveryDate), r.qty, r.lastDate, l.status " _
        "FROM SC_Data.SalesOrderLine l " _
        "JOIN SC_Data.SalesOrder o ON o.uid = l.salesOrderId " _
        "LEFT JOIN SC_Data.Product pr ON pr.uid = l.productId " _
        "LEFT JOIN (SELECT sl.salesOrderLineId lid, SUM(sl.quantityShipped) qty, MAX(sh.actualTimeOfArrival) lastDate " _
        "FROM SC_Data.SalesShipmentLine sl JOIN SC_Data.SalesShipment sh ON sh.uid = sl.salesShipmentId " _
        "WHERE sh.actualTimeOfArrival IS NOT NULL" _ ..ArrivedBy(pAsOf, .args) _ " GROUP BY sl.salesOrderLineId) r ON r.lid = l.uid " _
        "ORDER BY l.salesOrderId, l.uid"
    set rs = ..Query(sql, args...), out = []
    while rs.%Next() {
        do out.%Push({
            "soId": (rs.%GetData(2)), "lineId": (rs.%GetData(1)), "customerId": (rs.%GetData(3)),
            "itemId": (rs.%GetData(4)), "productName": (rs.%GetData(5)),
            "qty": (..Num(rs.%GetData(6))), "amount": (..Num(rs.%GetData(7))),
            "promisedDate": (..Day(rs.%GetData(8))), "shippedDate": (..Day(rs.%GetData(10))),
            "shippedQty": (..Num(rs.%GetData(9))), "lineStatus": (rs.%GetData(11))
        })
    }
    quit out
}

/// Locations of type Warehouse; latitude/longitude are "" when absent.
ClassMethod Warehouses() As %DynamicArray
{
    set rs = ..Query("SELECT uid, name, latitude, longitude FROM SC_Data.Location WHERE type = 'Warehouse' ORDER BY uid"), out = []
    while rs.%Next() {
        do out.%Push({
            "warehouseId": (rs.%GetData(1)), "name": (rs.%GetData(2)),
            "latitude": (rs.%GetData(3)), "longitude": (rs.%GetData(4))
        })
    }
    quit out
}

/// Product names by uid, as an object {itemId: name}.
ClassMethod ItemNames() As %DynamicObject
{
    set rs = ..Query("SELECT uid, name FROM SC_Data.Product"), out = {}
    while rs.%Next() { do out.%Set(rs.%GetData(1), rs.%GetData(2)) }
    quit out
}

/// Open SCO issues (status open, any source). createdAt is an ODBC UTC timestamp ("YYYY-MM-DD HH:MM:SS"),
/// isDemo (boolean) is true for the demo source. Unordered.
ClassMethod OpenIssues() As %DynamicArray
{
    set rs = ..Query("SELECT uid, description, severity, recordCreatedTime, source FROM SC_Data.Issue WHERE status = 'open'"), out = []
    while rs.%Next() { do out.%Push(..IssueRow(rs)) }
    quit out
}

/// One issue of any status by its exact uid (same keys as OpenIssues, plus status), or "" if there is none.
ClassMethod Issue(pIssueId As %String) As %DynamicObject
{
    if pIssueId = "" quit ""
    set rs = ..Query("SELECT uid, description, severity, recordCreatedTime, source, status FROM SC_Data.Issue WHERE uid = ?", pIssueId)
    set row = ""
    while rs.%Next() {
        if rs.%GetData(1) = pIssueId {
            set row = ..IssueRow(rs)
            do row.%Set("status", rs.%GetData(6))
            quit
        }
    }
    quit row
}

ClassMethod IssueRow(pRs As %SQL.StatementResult) As %DynamicObject [ Private ]
{
    set row = {
        "issueId": (pRs.%GetData(1)), "title": (pRs.%GetData(2)), "severity": (+pRs.%GetData(3)),
        "createdAt": ($extract(pRs.%GetData(4), 1, 19))
    }
    do row.%Set("isDemo", pRs.%GetData(5) = "demo", "boolean")
    quit row
}

ClassMethod Lots(pWhere As %String, pWithValue As %Boolean = 0, pArgs...) As %DynamicArray [ Private ]
{
    set rs = ..Query("SELECT uid, productId, siteLocationId, quantity, expirationDate, inventoryValue " _
        "FROM SC_Data.ProductInventory" _ pWhere _ " ORDER BY productId, uid", pArgs...), out = []
    while rs.%Next() {
        set row = {
            "lotId": (rs.%GetData(1)), "itemId": (rs.%GetData(2)), "locationId": (rs.%GetData(3)),
            "quantity": (..Num(rs.%GetData(4))), "expiry": (..Day(rs.%GetData(5)))
        }
        if pWithValue {
            set qty = +rs.%GetData(4), val = rs.%GetData(6)
            do row.%Set("unitValue", $select((val = "") || (qty = 0): "", 1: val / qty))
        }
        do out.%Push(row)
    }
    quit out
}

/// The arrival filter for pAsOf: "" (no filter) when pAsOf is "", else a condition on sh.actualTimeOfArrival
/// (before the start of the next day) whose one argument is returned in pArgs (pArgs = count, pArgs(1) = value).
ClassMethod ArrivedBy(pAsOf As %Date, Output pArgs) As %String [ Private ]
{
    set pArgs = 0
    if pAsOf = "" quit ""
    set pArgs = 1, pArgs(1) = $zdate(pAsOf + 1, 3) _ " 00:00:00"
    quit " AND sh.actualTimeOfArrival < ?"
}

/// Runs a SELECT; a SQL error is thrown, never swallowed into an empty list.
ClassMethod Query(pSql As %String, pArgs...) As %SQL.StatementResult [ Private ]
{
    set rs = ##class(%SQL.Statement).%ExecDirect(, pSql, pArgs...)
    if rs.%SQLCODE < 0 throw ##class(%Exception.General).%New("HolidayRush.Data.Access", rs.%SQLCODE, , rs.%Message)
    quit rs
}

/// "2026-12-11 08:30:00" -> "2026-12-11"; null -> "".
ClassMethod Day(pTimestamp As %String) As %String [ Private ]
{
    quit $extract(pTimestamp, 1, 10)
}

/// SQL null -> 0 for quantities and amounts.
ClassMethod Num(pValue As %String) As %Numeric [ Private ]
{
    quit +pValue
}

}
