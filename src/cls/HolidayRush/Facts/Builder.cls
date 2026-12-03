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
        set rows = ##class(HolidayRush.Data.Access).PurchaseOrderLines(), it = rows.%GetIterator()
        while it.%GetNext(.k, .r) {
            set due = $select(r.expectedDate = "": pAsOf + 1, 1: $zdateh(r.expectedDate, 3))
            set done = $select(r.lastReceiptDate = "": "", 1: $zdateh(r.lastReceiptDate, 3))
            set status = ##class(HolidayRush.Timeliness).Classify(r.orderedQty, r.receivedQty, due, done, pAsOf)
            set o = ##class(HolidayRush.Facts.POLine).%New()
            set o.PoId = r.poId, o.LineId = r.lineId, o.SupplierId = r.supplierId, o.SupplierName = r.supplierName
            set o.ItemId = r.itemId, o.ExpectedDate = $select(r.expectedDate = "": "", 1: due), o.Status = status
            set o.DaysLate = ##class(HolidayRush.Timeliness).DaysLate(r.orderedQty, r.receivedQty, due, done, pAsOf)
            set o.IsOnTime = (status = "onTime"), o.IsCounted = (status '= "open")
            set sc = o.%Save()
            if $$$ISERR(sc) quit
        }
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

}
