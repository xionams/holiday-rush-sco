/// Builds the fact tables from the SCO data (through HolidayRush.Data.Access only).
Class HolidayRush.Facts.Builder
{

/// Truncates and rebuilds HolidayRush.Facts.POLine as of pAsOf ($HOROLOG day). Idempotent.
ClassMethod BuildPOLines(pAsOf As %Date) As %Status
{
    set sc = $$$OK
    try {
        set sc = ##class(HolidayRush.Facts.POLine).%KillExtent()
        if $$$ISERR(sc) quit
        set rows = ##class(HolidayRush.Data.Access).PurchaseOrderLines(pAsOf), it = rows.%GetIterator()
        while it.%GetNext(.k, .r) {
            set line = ##class(HolidayRush.Timeliness).ClassifyLine(r.orderedQty, r.receivedQty, r.expectedDate, r.lastReceiptDate, pAsOf)
            set status = line.status
            set o = ##class(HolidayRush.Facts.POLine).%New()
            set o.PoId = r.poId, o.LineId = r.lineId, o.SupplierId = r.supplierId, o.SupplierName = r.supplierName
            set o.ItemId = r.itemId, o.ExpectedDate = $select(r.expectedDate = "": "", 1: $zdateh(r.expectedDate, 3)), o.Status = status
            set o.DaysLate = line.daysLate
            set o.IsOnTime = (status = "onTime"), o.IsCounted = (status '= "open")
            set sc = o.%Save()
            if $$$ISERR(sc) quit
        }
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

/// Truncates and rebuilds HolidayRush.Facts.LotSnapshot as of pAsOf ($HOROLOG day). Idempotent.
ClassMethod BuildLots(pAsOf As %Date) As %Status
{
    set sc = $$$OK
    try {
        set sc = ##class(HolidayRush.Facts.LotSnapshot).%KillExtent()
        if $$$ISERR(sc) quit
        set rows = ##class(HolidayRush.Data.Access).AllLots(), it = rows.%GetIterator()
        while it.%GetNext(.k, .r) {
            set expiry = $select(r.expiry = "": "", 1: $zdateh(r.expiry, 3))
            set days = $select(expiry = "": "", 1: expiry - pAsOf)
            set bucket = $select(days = "": "noExpiry", days '> 0: "expired", days '> ##class(HolidayRush.Lots.Rule).#WindowDays: "within3Weeks", 1: "ok")
            set o = ##class(HolidayRush.Facts.LotSnapshot).%New()
            set o.LotId = r.lotId, o.ItemId = r.itemId, o.LocationId = r.locationId, o.Quantity = r.quantity
            set o.Expiry = expiry, o.Bucket = bucket
            set o.Value = $select(r.unitValue = "": "", 1: r.quantity * r.unitValue)
            set o.StockQty = $select(r.quantity > 0: r.quantity, 1: 0)
            set o.ExpiringQty = $select(bucket = "within3Weeks": o.StockQty, 1: 0)
            set sc = o.%Save()
            if $$$ISERR(sc) quit
        }
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

/// Truncates and rebuilds HolidayRush.Facts.SOLine as of pAsOf ($HOROLOG day). Idempotent.
ClassMethod BuildSOLines(pAsOf As %Date) As %Status
{
    set sc = $$$OK
    try {
        set sc = ##class(HolidayRush.Facts.SOLine).%KillExtent()
        if $$$ISERR(sc) quit
        set rows = ##class(HolidayRush.Data.Access).SalesOrderLines(pAsOf), it = rows.%GetIterator()
        while it.%GetNext(.k, .r) {
            set line = ##class(HolidayRush.Timeliness).ClassifyLine(r.qty, r.shippedQty, r.promisedDate, r.shippedDate, pAsOf)
            set status = line.status
            set o = ##class(HolidayRush.Facts.SOLine).%New()
            set o.SoId = r.soId, o.LineId = r.lineId, o.ItemId = r.itemId, o.ProductName = r.productName
            set o.Amount = r.amount, o.RevenueAmount = $select($zconvert(r.lineStatus, "U") = "CANCELLED": 0, 1: r.amount)
            set o.PromisedDate = $select(r.promisedDate = "": "", 1: $zdateh(r.promisedDate, 3)), o.Status = status
            set o.DaysLate = line.daysLate
            set o.IsLate = ((status = "late") || (status = "openLate")), o.IsCounted = (status '= "open")
            set sc = o.%Save()
            if $$$ISERR(sc) quit
        }
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

}
