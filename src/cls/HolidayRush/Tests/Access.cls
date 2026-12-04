/// The data access layer returns the documented shapes on the loaded CrunchCo dataset.
Class HolidayRush.Tests.Access Extends %UnitTest.TestCase
{

Method TestAllLots()
{
    set rows = ##class(HolidayRush.Data.Access).AllLots()
    do $$$AssertEquals(rows.%Size(), 120, "one lot per ProductInventory row")
    do ..CheckKeys(rows, "lotId,itemId,locationId,quantity,expiry,unitValue", "AllLots")
    set r = rows.%Get(0)
    do $$$AssertTrue($match(r.expiry, "^\d{4}-\d{2}-\d{2}$"), "expiry is an ODBC date: " _ r.expiry)
}

Method TestLotsForItem()
{
    set item = ##class(HolidayRush.Data.Access).AllLots().%Get(0).itemId
    set rows = ##class(HolidayRush.Data.Access).LotsForItem(item)
    do $$$AssertTrue(rows.%Size() >= 1, "lots for " _ item)
    do ..CheckKeys(rows, "lotId,itemId,locationId,quantity,expiry", "LotsForItem")
    set it = rows.%GetIterator(), allSame = 1
    while it.%GetNext(.k, .v) { if v.itemId '= item set allSame = 0 }
    do $$$AssertTrue(allSame, "only lots of the requested item")
    do $$$AssertEquals(##class(HolidayRush.Data.Access).LotsForItem("NO-SUCH-ITEM").%Size(), 0, "unknown item has no lots")
}

Method TestItemExists()
{
    set item = ##class(HolidayRush.Data.Access).AllLots().%Get(0).itemId
    do $$$AssertTrue(##class(HolidayRush.Data.Access).ItemExists(item), "item from AllLots exists")
    do $$$AssertTrue('##class(HolidayRush.Data.Access).ItemExists("NO-SUCH-ITEM"), "NO-SUCH-ITEM does not")
}

Method TestEmptyItemId()
{
    do $$$AssertEquals(##class(HolidayRush.Data.Access).LotsForItem("").%Size(), 0, "empty item id has no lots")
    do $$$AssertTrue('##class(HolidayRush.Data.Access).ItemExists(""), "empty item id does not exist")
}

Method TestLotsIsPrivate()
{
    do $$$AssertTrue(##class(%Dictionary.MethodDefinition).%OpenId("HolidayRush.Data.Access||Lots").Private, "Lots is private")
}

Method TestPurchaseOrderLines()
{
    set rows = ##class(HolidayRush.Data.Access).PurchaseOrderLines()
    do $$$AssertEquals(rows.%Size(), 2974, "one row per PurchaseOrderLine")
    do ..CheckKeys(rows, "poId,lineId,supplierId,supplierName,itemId,orderedQty,receivedQty,expectedDate,lastReceiptDate", "PurchaseOrderLines")
    // receivedQty must equal an independent sum over arrived shipments
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT SUM(l.quantityShipped), COUNT(DISTINCT l.purchaseOrderLineId) FROM SC_Data.SupplyShipmentLine l JOIN SC_Data.SupplyShipment s ON s.uid = l.supplyShipmentId WHERE s.actualTimeOfArrival IS NOT NULL")
    do rs.%Next()
    set expTotal = rs.%GetData(1), expLines = rs.%GetData(2)
    set it = rows.%GetIterator(), total = 0, withReceipt = 0, named = 1, dated = 1
    while it.%GetNext(.k, .v) {
        set total = total + v.receivedQty
        if v.receivedQty > 0 set withReceipt = withReceipt + 1
        if v.supplierName = "" set named = 0
        if '$match(v.expectedDate, "^\d{4}-\d{2}-\d{2}$") set dated = 0
        if (v.receivedQty > 0) && (v.lastReceiptDate = "") set dated = 0
    }
    do $$$AssertEquals(total, expTotal, "sum of receivedQty")
    do $$$AssertTrue(withReceipt '> expLines, "lines with receipts")
    do $$$AssertTrue(named, "every line has a supplierName")
    do $$$AssertTrue(dated, "expectedDate always set, lastReceiptDate set when received")
}

Method TestSalesOrderLines()
{
    set rows = ##class(HolidayRush.Data.Access).SalesOrderLines()
    do $$$AssertEquals(rows.%Size(), 7161, "one row per SalesOrderLine")
    do ..CheckKeys(rows, "soId,lineId,customerId,itemId,productName,qty,amount,promisedDate,shippedDate,shippedQty,lineStatus", "SalesOrderLines")
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT SUM(l.quantityShipped) FROM SC_Data.SalesShipmentLine l JOIN SC_Data.SalesShipment s ON s.uid = l.salesShipmentId WHERE s.actualTimeOfArrival IS NOT NULL")
    do rs.%Next()
    set it = rows.%GetIterator(), total = 0, dated = 1
    while it.%GetNext(.k, .v) {
        set total = total + v.shippedQty
        if '$match(v.promisedDate, "^\d{4}-\d{2}-\d{2}$") set dated = 0
        if (v.shippedQty > 0) && (v.shippedDate = "") set dated = 0
    }
    do $$$AssertEquals(total, rs.%GetData(1), "sum of shippedQty")
    do $$$AssertTrue(dated, "promisedDate always set, shippedDate set when shipped")
}

/// With a past asOf, only arrivals on or before asOf count: a line delivered after it is open or openLate then.
Method TestPastAsOfCountsOnlyArrivalsUpToIt()
{
    // The sales line whose only arrival is the latest one, and a day before that arrival (%EXACT: GROUP BY would uppercase the uid).
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 %EXACT(l.salesOrderLineId), MAX(s.actualTimeOfArrival) FROM SC_Data.SalesShipmentLine l JOIN SC_Data.SalesShipment s ON s.uid = l.salesShipmentId WHERE s.actualTimeOfArrival IS NOT NULL GROUP BY %EXACT(l.salesOrderLineId) HAVING MIN(s.actualTimeOfArrival) = MAX(s.actualTimeOfArrival) ORDER BY 2 DESC, 1")
    do $$$AssertTrue(rs.%Next(), "a sales line with one arrival date")
    set soLine = rs.%GetData(1), asOf = $zdateh($extract(rs.%GetData(2), 1, 10), 3) - 1
    set all = ..ByLine(##class(HolidayRush.Data.Access).SalesOrderLines(), soLine)
    set past = ..ByLine(##class(HolidayRush.Data.Access).SalesOrderLines(asOf), soLine)
    do $$$AssertTrue(all.shippedQty > 0, soLine _ " has shipped by default: " _ all.shippedQty)
    do $$$AssertEquals(past.shippedQty, 0, soLine _ " has not shipped as of " _ $zdate(asOf, 3))
    do $$$AssertEquals(past.shippedDate, "", soLine _ " has no shipped date as of " _ $zdate(asOf, 3))
    set status = ##class(HolidayRush.Timeliness).ClassifyLine(past.qty, past.shippedQty, past.promisedDate, past.shippedDate, asOf).status
    do $$$AssertTrue((status = "open") || (status = "openLate"), soLine _ " is open or openLate as of " _ $zdate(asOf, 3) _ ": " _ status)

    // The same for a purchase order line.
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 %EXACT(l.purchaseOrderLineId), MAX(s.actualTimeOfArrival) FROM SC_Data.SupplyShipmentLine l JOIN SC_Data.SupplyShipment s ON s.uid = l.supplyShipmentId WHERE s.actualTimeOfArrival IS NOT NULL GROUP BY %EXACT(l.purchaseOrderLineId) HAVING MIN(s.actualTimeOfArrival) = MAX(s.actualTimeOfArrival) ORDER BY 2 DESC, 1")
    do $$$AssertTrue(rs.%Next(), "a PO line with one arrival date")
    set poLine = rs.%GetData(1), poAsOf = $zdateh($extract(rs.%GetData(2), 1, 10), 3) - 1
    set all = ..ByLine(##class(HolidayRush.Data.Access).PurchaseOrderLines(), poLine)
    set past = ..ByLine(##class(HolidayRush.Data.Access).PurchaseOrderLines(poAsOf), poLine)
    do $$$AssertTrue(all.receivedQty > 0, poLine _ " is received by default")
    do $$$AssertEquals(past.receivedQty, 0, poLine _ " is not received as of " _ $zdate(poAsOf, 3))
    do $$$AssertEquals(past.lastReceiptDate, "", poLine _ " has no receipt date as of " _ $zdate(poAsOf, 3))
    set status = ##class(HolidayRush.Timeliness).ClassifyLine(past.orderedQty, past.receivedQty, past.expectedDate, past.lastReceiptDate, poAsOf).status
    do $$$AssertTrue((status = "open") || (status = "openLate"), poLine _ " is open or openLate: " _ status)

    // Totals equal an independent sum over arrivals before the day after asOf; no date is after asOf.
    set cut = $zdate(asOf + 1, 3) _ " 00:00:00"
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT SUM(l.quantityShipped) FROM SC_Data.SalesShipmentLine l JOIN SC_Data.SalesShipment s ON s.uid = l.salesShipmentId WHERE s.actualTimeOfArrival < ?", cut)
    do rs.%Next()
    set it = ##class(HolidayRush.Data.Access).SalesOrderLines(asOf).%GetIterator(), total = 0, after = 0
    while it.%GetNext(, .v) {
        set total = total + v.shippedQty
        if (v.shippedDate '= "") && ($zdateh(v.shippedDate, 3) > asOf) set after = after + 1
    }
    do $$$AssertEquals(total, +rs.%GetData(1), "sum of shippedQty as of " _ $zdate(asOf, 3))
    do $$$AssertEquals(after, 0, "no shippedDate after asOf")
    do $$$AssertTrue(total < ..SumShipped(##class(HolidayRush.Data.Access).SalesOrderLines()), "fewer units shipped as of the past date")

    // The default (all arrivals) equals asOf = the business date in this dataset.
    set bd = ##class(HolidayRush.Config).BusinessDate()
    do $$$AssertEquals(..SumShipped(##class(HolidayRush.Data.Access).SalesOrderLines(bd)), ..SumShipped(##class(HolidayRush.Data.Access).SalesOrderLines()), "business date sees every arrival")
}

ClassMethod ByLine(pRows As %DynamicArray, pLineId As %String) As %DynamicObject
{
    set it = pRows.%GetIterator(), found = ""
    while it.%GetNext(, .v) { if v.lineId = pLineId set found = v quit }
    quit found
}

ClassMethod SumShipped(pRows As %DynamicArray) As %Numeric
{
    set it = pRows.%GetIterator(), total = 0
    while it.%GetNext(, .v) { set total = total + v.shippedQty }
    quit total
}

Method TestWarehouses()
{
    set rows = ##class(HolidayRush.Data.Access).Warehouses()
    do $$$AssertEquals(rows.%Size(), 1, "exactly one warehouse")
    do ..CheckKeys(rows, "warehouseId,name,latitude,longitude", "Warehouses")
    set w = rows.%Get(0)
    do $$$AssertEquals(w.warehouseId, "LOC-WARE-001", "warehouseId")
    do $$$AssertEquals(+w.latitude, 40.26407, "latitude")
    do $$$AssertEquals(+w.longitude, -76.79541, "longitude")
}

/// Every row has exactly the documented keys.
Method CheckKeys(rows As %DynamicArray, keys As %String, what As %String)
{
    do $$$AssertTrue(rows.%Size() >= 1, what _ " returns rows")
    set n = $length(keys, ","), it = rows.%GetIterator(), bad = 0
    while it.%GetNext(.i, .row) {
        set count = 0, fi = row.%GetIterator(), ok = 1
        while fi.%GetNext(.key) {
            set count = count + 1
            if (","_keys_",") '[ (","_key_",") set ok = 0
        }
        if 'ok || (count '= n) set bad = bad + 1
    }
    do $$$AssertEquals(bad, 0, what _ ": rows with keys other than " _ keys)
}

}
