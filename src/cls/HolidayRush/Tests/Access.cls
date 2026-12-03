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
